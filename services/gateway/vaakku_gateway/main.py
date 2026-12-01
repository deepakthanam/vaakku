"""REST and WebSocket edge. Every call is authenticated; every object is authorised against memberships."""
import asyncio
import hashlib
import json
import logging
import secrets
import time
from contextlib import asynccontextmanager

from fastapi import Depends, FastAPI, Header, HTTPException, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field

from vaakku_core import store

from . import agents_client, infra
from .config import cfg
from .session import SESSIONS, DealSession

logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s %(message)s")
log = logging.getLogger("vaakku.main")
LANG = "^(ml|hi|ta|en)$"


@asynccontextmanager
async def lifespan(_):
    infra.setup_trace()
    await infra.connect_db()
    infra.firebase()
    await infra.warm()
    mon = asyncio.create_task(infra.lag_monitor())
    yield
    mon.cancel()
    for s in list(SESSIONS.values()):
        await s.close("shutdown")
    await infra.pool.close()


app = FastAPI(lifespan=lifespan, docs_url=None, redoc_url=None, openapi_url=None)
app.add_middleware(CORSMiddleware, allow_origins=[o for o in (cfg.hosting_url, *(["http://localhost:5000"] if cfg.dev else [])) if o],
                   allow_methods=["GET", "POST"], allow_headers=["authorization", "content-type", "x-firebase-appcheck"])


@app.exception_handler(HTTPException)
async def http_error(_, e: HTTPException):
    return JSONResponse({"error": str(e.detail), "message": str(e.detail)}, status_code=e.status_code)


# ---------------------------------------------------------------- auth
class Who(BaseModel):
    uid: str
    phone: str | None = None
    anonymous: bool = False


async def verify_token(token: str, app_check: str | None) -> Who:
    if cfg.dev and token.startswith("dev:"):
        return Who(uid=token, phone=token[4:] or None, anonymous=token == "dev:")
    from firebase_admin import app_check as ac
    from firebase_admin import auth
    infra.firebase()
    try:
        c = await asyncio.to_thread(auth.verify_id_token, token)
        if cfg.app_check:
            await asyncio.to_thread(ac.verify_token, app_check or "")
    except Exception as e:
        log.info("auth rejected: %s", type(e).__name__)
        raise HTTPException(401, "unauthenticated")
    return Who(uid=c["uid"], phone=c.get("phone_number"), anonymous=c.get("firebase", {}).get("sign_in_provider") == "anonymous")


async def who(authorization: str = Header(""), x_firebase_appcheck: str | None = Header(None)) -> Who:
    if not authorization.startswith("Bearer "):
        raise HTTPException(401, "unauthenticated")
    return await verify_token(authorization[7:], x_firebase_appcheck)


async def user(w: Who = Depends(who)) -> dict:
    """The signed-in person. First sign-in links the verified phone to a seeded or unclaimed record."""
    if w.anonymous or not w.phone:
        raise HTTPException(403, "phone_sign_in_required")
    async with infra.pool.acquire() as c, c.transaction():
        u = await c.fetchrow("""insert into users(firebase_uid,phone) values($1,$2)
                                on conflict(phone) do update set firebase_uid=$1 returning *""", w.uid, w.phone)
        # A business created for an unregistered buyer is claimed by verifying the same phone number.
        for b in await c.fetch("""select id from businesses b where not claimed and exists(
                                  select from parties p where p.counterparty_business_id=b.id and p.phone=$1) for update""", w.phone):
            await c.execute("update businesses set claimed=true,owner_user_id=$2 where id=$1", b["id"], u["id"])
            await c.execute("insert into memberships values($1,$2,'owner') on conflict do nothing", b["id"], u["id"])
            await c.execute("update parties set claimed=true where counterparty_business_id=$1", b["id"])
            await store.audit(c, f"user:{u['id']}", "business.claimed", str(b["id"]), {})
    return dict(u)


async def role_in(user_id, business_id) -> str:
    try:
        r = await infra.pool.fetchval("select role from memberships where business_id=$1 and user_id=$2", business_id, user_id)
    except Exception:
        r = None
    if not r:
        raise HTTPException(403, "not_a_member")
    return r


async def share_business(business_id):
    """Publish who may read this business, for firestore.rules."""
    rows = await infra.pool.fetch("""select u.firebase_uid uid,m.role from memberships m join users u on u.id=m.user_id
                                     where m.business_id=$1 and u.firebase_uid is not null""", business_id)
    await infra.firestore().collection("businesses").document(str(business_id)).set(
        {"member_uids": [r["uid"] for r in rows], "owner_uids": [r["uid"] for r in rows if r["role"] == "owner"]}, merge=True)
    return [r["uid"] for r in rows]


async def _rate(key: str, limit: int, seconds: int, bucket={}):
    now = time.monotonic()
    hits = [t for t in bucket.get(key, []) if t > now - seconds]
    if len(hits) >= limit:
        raise HTTPException(429, "too_many_requests")
    if len(bucket) > 5000:
        bucket.clear()
    bucket[key] = hits + [now]


# ---------------------------------------------------------------- REST
@app.get("/healthz")
@app.get("/api/health")
async def health():
    return {"ok": await infra.pool.fetchval("select 1") == 1, "sessions": len(SESSIONS)}


WARMING: set = set()


@app.get("/api/me")
async def me(u=Depends(user)):
    rows = await infra.pool.fetch("select b.id,b.name,m.role from memberships m join businesses b on b.id=m.business_id where m.user_id=$1 order by b.name", u["id"])
    for r in rows:
        try:
            await share_business(r["id"])
        except Exception as e:
            log.warning("share failed: %s", e)
    if any(r["role"] == "owner" for r in rows):
        WARMING.add(t := asyncio.create_task(agents_client.keep_warm("ledger_agent")))
        t.add_done_callback(WARMING.discard)
    return {"user": {"id": u["id"], "display_name": u["display_name"], "language": u["language"]}, "businesses": [dict(r) for r in rows]}


class Fcm(BaseModel):
    token: str = Field(min_length=10, max_length=4096)


@app.post("/api/me/fcm")
async def me_fcm(b: Fcm, u=Depends(user)):
    await infra.pool.execute("update users set fcm_tokens=(array_append(array_remove(fcm_tokens,$2),$2))[greatest(1,cardinality(fcm_tokens)-3):] where id=$1", u["id"], b.token)
    return {"ok": True}


class Lang(BaseModel):
    language: str = Field(pattern=LANG)


@app.post("/api/me/language")
async def me_lang(b: Lang, u=Depends(user)):
    await infra.pool.execute("update users set language=$2 where id=$1", u["id"], b.language)
    return {"ok": True}


@app.get("/api/parties")
async def parties(business_id: str, u=Depends(user)):
    await role_in(u["id"], business_id)
    return [dict(r) for r in await infra.pool.fetch("select id,display_name,phone,language from parties where business_id=$1 order by 2", business_id)]


class NewSession(BaseModel):
    business_id: str
    mode: str = Field(pattern="^(counter|call)$")
    party_id: str | None = None
    buyer_name: str | None = Field(None, max_length=80)
    buyer_phone: str | None = Field(None, pattern=r"^\+\d{8,15}$")
    seller_language: str = Field(pattern=LANG)
    buyer_language: str = Field(pattern=LANG)


@app.post("/api/sessions")
async def new_session(b: NewSession, u=Depends(user)):
    await role_in(u["id"], b.business_id)
    await _rate(f"new:{u['id']}", 20, 3600)
    code = guest = None
    async with infra.pool.acquire() as c, c.transaction():
        if b.party_id:
            p = await c.fetchrow("select * from parties where id=$1 and business_id=$2", b.party_id, b.business_id)
        elif b.buyer_name and b.buyer_phone:
            p = await c.fetchrow("select * from parties where business_id=$1 and phone=$2", b.business_id, b.buyer_phone)
            if not p:   # the buyer's own books exist from the first deal, marked unclaimed
                biz = await c.fetchval("""select b.id from businesses b join users u on u.id=b.owner_user_id where u.phone=$1
                                          union select counterparty_business_id from parties where phone=$1 and counterparty_business_id is not null limit 1""", b.buyer_phone)
                claimed = bool(biz)
                biz = biz or await c.fetchval("insert into businesses(name,default_language,claimed) values($1,$2,false) returning id", b.buyer_name, b.buyer_language)
                p = await c.fetchrow("""insert into parties(business_id,counterparty_business_id,display_name,phone,language,claimed)
                                        values($1,$2,$3,$4,$5,$6) returning *""", b.business_id, biz, b.buyer_name, b.buyer_phone, b.buyer_language, claimed)
        else:
            raise HTTPException(400, "buyer_required")
        if not p or not p["counterparty_business_id"]:
            raise HTTPException(404, "no_such_buyer")
        if str(p["counterparty_business_id"]) == b.business_id:
            raise HTTPException(400, "cannot_trade_with_yourself")
        if b.mode == "call":
            code, guest = f"{secrets.randbelow(900000) + 100000}", secrets.token_urlsafe(24)
            await c.execute("update sessions set join_code=null where join_code=$1", code)
        sid = await c.fetchval("""insert into sessions(mode,seller_business_id,buyer_business_id,buyer_party_id,created_by,join_code,guest_token_hash,
                                  seller_language,buyer_language) values($1,$2,$3,$4,$5,$6,$7,$8,$9) returning id""",
                               b.mode, b.business_id, p["counterparty_business_id"], p["id"], u["id"], code,
                               hashlib.sha256(guest.encode()).hexdigest() if guest else None, b.seller_language, b.buyer_language)
    uids = set(await share_business(b.business_id)) | {u["firebase_uid"]}
    await infra.firestore().collection("sessions").document(str(sid)).set({
        "mode": b.mode, "state": "OPT_IN", "seller_uid": u["firebase_uid"], "reader_uids": sorted(uids),
        "business_ids": [b.business_id, str(p["counterparty_business_id"])], "join_code": code,
        "seller": {"language": b.seller_language}, "buyer": {"name": p["display_name"], "language": b.buyer_language}}, merge=True)
    return {"session_id": str(sid), "join_code": code, "guest_link": f"{cfg.hosting_url}/#/guest/{guest}" if guest else None}


class Join(BaseModel):
    join_code: str | None = None
    guest_token: str | None = None


# Who may speak as the buyer in a session. In memory with the session; see ARCHITECTURE.md for the shared-store version.
BUYER_UID: dict[str, str] = {}


@app.post("/api/sessions/join")
async def join(b: Join, w: Who = Depends(who)):
    await _rate(f"join:{w.uid}", 8, 300)
    if b.guest_token:
        r = await infra.pool.fetchrow("select id from sessions where guest_token_hash=$1 and closed_at is null and created_at>now()-interval '2 hours'",
                                      hashlib.sha256(b.guest_token.encode()).hexdigest())
        role = "guest"
    else:
        if w.anonymous:
            raise HTTPException(403, "phone_sign_in_required")
        r = await infra.pool.fetchrow("select id from sessions where join_code=$1 and closed_at is null and created_at>now()-interval '2 hours'", b.join_code or "")
        role = "buyer"
    if not r:
        raise HTTPException(404, "no_such_session")
    sid = str(r["id"])
    if BUYER_UID.setdefault(sid, w.uid) != w.uid:
        raise HTTPException(409, "already_joined")
    from google.cloud.firestore import ArrayUnion
    await infra.firestore().collection("sessions").document(sid).set({"buyer_uid": w.uid, "reader_uids": ArrayUnion([w.uid])}, merge=True)
    if role == "guest":
        await infra.pool.execute("update sessions set mode='reach' where id=$1 and mode='call'", sid)
        if s := SESSIONS.get(sid):
            s.mode = "reach" if s.live is None else s.mode
    return {"session_id": sid, "role": role}


@app.get("/api/deals")
async def deals(business_id: str, u=Depends(user)):
    r = await role_in(u["id"], business_id)
    rows = await infra.pool.fetch("""select d.id,i.name item,d.quantity,d.unit,d.rate_paise,d.total_paise,d.due_date,d.state,d.committed_at,
        sb.name seller_name,bb.name buyer_name from deals d join items i on i.id=d.item_id join businesses sb on sb.id=d.seller_business_id
        join businesses bb on bb.id=d.buyer_business_id where $1::uuid in(d.seller_business_id,d.buyer_business_id)
        and d.state in('COMMITTED','REVERSED') order by d.committed_at desc limit 30""", business_id)
    return [{**dict(x), "quantity": float(x["quantity"]), "can_undo": r == "owner" and x["state"] == "COMMITTED"} for x in rows]


@app.get("/api/deals/{deal_id}")
async def deal(deal_id: str, business_id: str, u=Depends(user)):
    r = await role_in(u["id"], business_id)
    v = await store.deal_view(infra.pool, deal_id, business_id)
    if not v:
        raise HTTPException(404, "no_such_deal")
    d = v["deal"]
    for c in v["confirmations"]:
        c["clip_url"] = await infra.signed_url(c.pop("clip_gcs_uri"))
    return {"deal": {**d, "quantity": float(d["quantity"]), "base_quantity": float(d["base_quantity"])}, "confirmations": v["confirmations"],
            "entries": v["entries"], "can_undo": r == "owner" and d["state"] == "COMMITTED"}


class Undo(BaseModel):
    business_id: str
    reason: str = Field("", max_length=200)


@app.post("/api/deals/{deal_id}/undo")
async def undo(deal_id: str, b: Undo, u=Depends(user)):
    if await role_in(u["id"], b.business_id) != "owner":
        raise HTTPException(403, "owner_only")
    d = await infra.pool.fetchrow("select * from deals where id=$1 and $2::uuid in(seller_business_id,buyer_business_id)", deal_id, b.business_id)
    if not d:
        raise HTTPException(404, "no_such_deal")
    r = await store.undo(infra.pool, deal_id, f"user:{u['id']}", b.reason)
    if r["reversed"]:
        s = SESSIONS.get(str(d["session_id"]))
        if s:
            s.mark_reversed()
        elif d["state"] == "COMMITTED":
            infra.publish("deal.reversed", session_id=d["session_id"], deal_id=deal_id, total_paise=d["total_paise"],
                          seller_business_id=d["seller_business_id"], buyer_business_id=d["buyer_business_id"])
    return r


class Decide(BaseModel):
    decision: str = Field(pattern="^(approved|rejected)$")
    note: str | None = Field(None, max_length=300)


@app.post("/api/approvals/{approval_id}/decide")
async def decide(approval_id: str, b: Decide, u=Depends(user)):
    r = await store.decide_approval(infra.pool, approval_id, u["id"], b.decision, b.note)
    if not r:
        raise HTTPException(403, "not_allowed_or_already_decided")
    await store.audit(infra.pool, f"user:{u['id']}", f"approval.{b.decision}", approval_id, {"deal_version": r["deal_version"]})
    await infra.firestore().collection("businesses").document(str(r["seller_business_id"])).collection("approvals").document(approval_id).set(
        {"status": b.decision}, merge=True)
    s = SESSIONS.get(str(r["session_id"]))
    live = bool(s) and await s.approval_decided(r["deal_version"], b.decision == "approved", b.note)
    return {"ok": True, "session_live": live}


class Ask(BaseModel):
    business_id: str
    question: str = Field(min_length=2, max_length=500)
    language: str = Field("en", pattern=LANG)


@app.post("/api/ledger/ask")
async def ask(b: Ask, u=Depends(user)):
    if await role_in(u["id"], b.business_id) != "owner":
        raise HTTPException(403, "owner_only")
    await _rate(f"ask:{u['id']}", 20, 600)
    try:
        return {"answer": await agents_client.ask_ledger(b.business_id, str(u["id"]), b.question, b.language)}
    except Exception as e:
        log.warning("ledger agent: %s %s", type(e).__name__, str(e)[:200])
        raise HTTPException(503, "ledger_agent_unavailable")


# ---------------------------------------------------------------- WebSocket
async def allowed(w: Who, session_id: str, role: str) -> bool:
    r = await infra.pool.fetchrow("select * from sessions where id=$1 and closed_at is null", session_id)
    if not r or role not in ("seller", "buyer", "counter", "guest"):
        return False
    if role in ("buyer", "guest"):
        return r["mode"] in ("call", "reach") and BUYER_UID.get(session_id) == w.uid
    if (role == "counter") != (r["mode"] == "counter") or w.anonymous:
        return False
    return bool(await infra.pool.fetchval("""select true from memberships m join users u on u.id=m.user_id
        where m.business_id=$1 and u.firebase_uid=$2""", r["seller_business_id"], w.uid))


@app.websocket("/ws/session/{session_id}")
async def ws_session(ws: WebSocket, session_id: str):
    await ws.accept()
    s = role = None
    try:
        first = json.loads(await asyncio.wait_for(ws.receive_text(), 10))
        w = await verify_token(first.get("id_token", ""), first.get("app_check_token"))
        role = first.get("role")
        if not await allowed(w, session_id, role):
            await ws.send_json({"type": "error", "code": "forbidden", "message": "not part of this session"})
            return await ws.close(4403)
        s = await DealSession.load(session_id)
        if not s:
            return await ws.close(4404)
        key = "buyer" if role == "guest" else role
        await ws.send_json({"type": "ready", "in_rate": 16000, "out_rate": 24000})
        attach = asyncio.create_task(s.attach(key, ws))
        while True:
            msg = await ws.receive()
            if msg["type"] == "websocket.disconnect":
                break
            if attach.done() and attach.exception():
                raise attach.exception()
            if (b := msg.get("bytes")) is not None:
                if len(b) <= 32000 and len(b) % 2 == 0:
                    s.audio_in(key, b)
                continue
            j = json.loads(msg.get("text") or "{}")
            k = j.get("type")
            if k == "tap_confirm" and j.get("party") in ("seller", "buyer") and j.get("answer") in ("yes", "no"):
                s.spawn(s.tap_confirm(role, j["party"], j.get("deal_version", 0), j["answer"]))
            elif k == "tap_change":
                s.spawn(s.tap_change(key))
            elif k == "end_session":
                s.spawn(s.close("ended_by_user"))
    except (WebSocketDisconnect, RuntimeError):
        pass
    except HTTPException:
        await ws.close(4401)
    except asyncio.TimeoutError:
        await ws.close(4408)
    except Exception:
        log.exception("socket failed")
        try:
            await ws.send_json({"type": "error", "code": "server_error", "message": "could not start the session"})
            await ws.close(1011)
        except Exception:
            pass
    finally:
        if s and role:
            s.detach("buyer" if role == "guest" else role, ws)


# ---------------------------------------------------------------- development only
if cfg.dev:
    class Inject(BaseModel):
        party: str
        text: str

    @app.post("/dev/sessions/{session_id}/inject")
    async def dev_inject(session_id: str, b: Inject):
        await SESSIONS[session_id].inject(b.party, b.text)
        return {"ok": True}

    @app.get("/dev/sessions/{session_id}")
    async def dev_state(session_id: str):
        s = SESSIONS.get(session_id)
        if not s:
            return {"closed": True}
        return {"state": s.m.state.value, "version": s.m.version, "confirmations": sorted(s.m.confirmations), "low": sorted(s.m.low_confidence),
                "approval_pending": bool(s.approval_future), "deal_id": s.deal_id, "terms": s._terms_line(), "total_paise": s._total(),
                "turns": [{"text": t.text, "start": t.start - s.started, "end": t.ended - s.started} for t in s.turns],
                "transcript": list(s.transcript), "timeline": s.timeline, "segments": {k: [(a - s.started, b - s.started) for a, b in c.all_segments()] for k, c in s.ch.items()}, "latencies": s.latencies, "exceptions": s.exceptions, "usage": s.usage,
                "cost_micro_usd": s.cost_micro_usd(), "audible": s.agent_audible, "speaking": s.speaking}
