"""Scenario runner: streams WAV fixtures to the real gateway in real time over market noise and asserts on Postgres.

  python sim/run.py happy correction ...      run those scenarios once
  python sim/run.py all --repeat 3 --json sim/out/results.json
"""
import argparse
import asyncio
import json
import os
import pathlib
import sys
import time
import traceback
import wave

import asyncpg
import httpx
import numpy as np
import websockets

HERE = pathlib.Path(__file__).parent
sys.path.insert(0, str(HERE.parent / "db"))
GW = os.environ.get("SIM_GATEWAY", "http://127.0.0.1:8080")
DB = os.environ.get("DATABASE_URL", "postgresql://postgres@127.0.0.1:55432/vaakku")
I = "00000000-0000-4000-8000-0000000000"
SELLER, RAVI, BABU = I + "a1", I + "c1", I + "c2"
OWNER, STAFF, BUYER = "+919999900001", "+919999900002", "+919999900003"
FRAME = 3200


class Fail(AssertionError):
    pass


def check(ok, msg):
    if not ok:
        raise Fail(msg)


def load(name):
    with wave.open(str(HERE / "fixtures" / f"{name}.wav")) as w:
        check(w.getframerate() == 16000 and w.getnchannels() == 1, f"{name}.wav must be 16 kHz mono")
        return w.readframes(w.getnframes())


class Mic:
    """A microphone that never stops: noise, with speech mixed in when someone talks."""
    def __init__(self, noise_rms, seed):
        self.rng, self.noise, self.buf = np.random.default_rng(seed), noise_rms, b""
        self.prev = 0.0

    def frame(self):
        take, self.buf = self.buf[:FRAME], self.buf[FRAME:]
        x = np.frombuffer(take.ljust(FRAME, b"\0"), "<i2").astype(np.float64)
        # Brown-ish noise with slow swells: traffic and crowd rather than hiss.
        w = self.rng.normal(0, 1, len(x))
        n = np.convolve(np.concatenate([[self.prev], w]), [1, 0.9, 0.8, 0.6, 0.4, 0.2], "full")[1:len(x) + 1]
        self.prev = w[-1]
        swell = 1 + 0.4 * np.sin(time.monotonic() * 0.7)
        n = n / (n.std() + 1e-9) * self.noise * swell
        return np.clip(x + n, -32768, 32767).astype("<i2").tobytes()


async def independent_ear(path):
    """What the Flash model hears in the recorded agent audio. It never saw the Live session or the expected numbers."""
    sys.path.insert(0, str(HERE.parent / "services" / "gateway"))
    from google.genai import types as t
    from vaakku_gateway.config import cfg, genai_client
    num = {"type": "NUMBER", "nullable": True}
    schema = {"type": "ARRAY", "items": {"type": "OBJECT", "properties": {
        "language": {"type": "STRING", "enum": ["ml", "hi", "ta", "en", "mixed_or_other"]},
        "kind": {"type": "STRING", "enum": ["opening", "read_back", "recorded", "other"]},
        "quantity": num, "rate": num, "total": num, "digits_spoken_separately": {"type": "BOOLEAN"}, "text": {"type": "STRING"}},
        "required": ["language", "kind", "text", "digits_spoken_separately"]}}
    err = None
    for k in range(8):
        try:
            c = genai_client(cfg.text_location)   # keep a reference: a collected client closes its connection
            r = await c.aio.models.generate_content(model=cfg.text_model, contents=[
                t.Part.from_bytes(data=pathlib.Path(path).read_bytes(), mime_type="audio/wav"),
                "List every utterance in this recording in order. language: the language of the grammar, not of loan words, names or numbers. "
                "kind: read_back states a deal's item, quantity, rate and total and asks for agreement. Give quantity, rate and total in rupees "
                "exactly as spoken, or null. digits_spoken_separately: a number is also spelled out digit by digit."],
                config=t.GenerateContentConfig(response_mime_type="application/json", response_schema=schema, temperature=0))
            return json.loads(r.text)
        except Exception as e:
            err = e
            await asyncio.sleep(5 * (k + 1))
    raise RuntimeError(f"independent ear unavailable: {type(err).__name__} {err}")


class Run:
    def __init__(self, name, mode="counter", party=RAVI, noise=250):
        self.name, self.mode, self.party, self.noise = name, mode, party, noise
        self.mics, self.ws, self.tasks = {}, {}, []
        self.events, self.out = [], {}
        self.metrics = {"silent": None}
        self.closed = asyncio.Event()
        self.said, self.t0 = [], time.monotonic()

    async def __aenter__(self):
        self.http = httpx.AsyncClient(base_url=GW, timeout=40, headers={"Authorization": f"Bearer dev:{OWNER}"})
        self.db = await asyncpg.connect(DB)
        r = await self.http.get("/api/me")
        r.raise_for_status()
        self.before = await self.books()
        r = await self.http.post("/api/sessions", json={"business_id": SELLER, "mode": self.mode, "party_id": self.party, "seller_language": "ml", "buyer_language": "hi"})
        r.raise_for_status()
        self.sid, code = r.json()["session_id"], r.json()["join_code"]
        roles = {"counter": OWNER} if self.mode == "counter" else {"seller": OWNER, "buyer": BUYER}
        if self.mode == "call":
            j = await self.http.post("/api/sessions/join", json={"join_code": code}, headers={"Authorization": f"Bearer dev:{BUYER}"})
            j.raise_for_status()
        for i, (role, phone) in enumerate(roles.items()):
            ws = await websockets.connect(GW.replace("http", "ws") + f"/ws/session/{self.sid}", max_size=None)
            await ws.send(json.dumps({"type": "auth", "id_token": f"dev:{phone}", "role": role}))
            self.ws[role], self.mics[role], self.out[role] = ws, Mic(self.noise, i), bytearray()
        for role in roles:
            self.tasks += [asyncio.create_task(self._up(role)), asyncio.create_task(self._down(role))]
        return self

    async def __aexit__(self, *exc):
        try:
            self.final = await self.state()
        except Exception:
            self.final = {}
        for ws in self.ws.values():
            try:
                await ws.send(json.dumps({"type": "end_session"}))
            except Exception:
                pass
        await asyncio.sleep(1.5)
        for t in self.tasks:
            t.cancel()
        for ws in self.ws.values():
            await ws.close()
        o = HERE / "out"
        o.mkdir(exist_ok=True)
        for role, pcm in self.out.items():
            with wave.open(str(o / f"{self.name}-{role}.wav"), "wb") as w:
                w.setnchannels(1), w.setsampwidth(2), w.setframerate(24000), w.writeframes(bytes(pcm))
        await self.http.aclose()
        await self.db.close()

    async def _up(self, role):
        t = time.monotonic()
        while True:
            t += 0.1
            await asyncio.sleep(max(0, t - time.monotonic()))
            await self.ws[role].send(self.mics[role].frame())

    async def _down(self, role):
        try:
            async for m in self.ws[role]:
                if isinstance(m, bytes):
                    self.out[role] += m
                else:
                    self.events.append((time.monotonic(), role, json.loads(m)))
        finally:
            self.closed.set()

    async def state(self):
        return (await self.http.get(f"/dev/sessions/{self.sid}")).json()

    async def books(self):
        q = self.db.fetchval
        return {"entries": await q("select count(*) from journal_entries where kind in('sale','purchase')"),
                "reversals": await q("select count(*) from journal_entries where kind='reversal'"),
                "lines": await q("select count(*) from journal_lines"), "reminders": await q("select count(*) from reminders"),
                "stock": float(await q("select quantity from stock_levels where business_id=$1 and item_id=$2", SELLER, I + "d1")),
                "ravi": int(await q("select coalesce(sum(debit_paise-credit_paise),0) from journal_lines where party_id=$1", RAVI)),
                "babu": int(await q("select coalesce(sum(debit_paise-credit_paise),0) from journal_lines where party_id=$1", BABU))}

    # -- acting
    async def say(self, line, wait=True, gap=0.3):
        pcm = load(line)
        self.said.append((time.monotonic(), line, len(pcm) / 32000))
        role = "counter" if self.mode == "counter" else ("seller" if line.startswith("s_") else "buyer")
        self.mics[role].buf += pcm
        if wait:
            await asyncio.sleep(len(pcm) / 32000 + gap)

    async def until(self, cond, what, timeout=40):
        end = time.monotonic() + timeout
        while time.monotonic() < end:
            s = await self.state()
            if s.get("closed"):
                raise Fail(f"session closed while waiting for {what}")
            if cond(s):
                return s
            await asyncio.sleep(0.25)
        raise Fail(f"timed out waiting for {what}: state={s['state']} v{s['version']} conf={s['confirmations']} terms={s['terms']!r} turns={[t['text'][-80:] for t in s['turns'][-3:]]}")

    async def loaded(self):
        for _ in range(120):
            if not (await self.state()).get('closed'):
                return
            await asyncio.sleep(0.25)
        raise Fail('the gateway never loaded the session')

    async def agent_done(self, after_turns, timeout=30):
        """The agent has spoken at least one new turn and finished playing it."""
        return await self.until(lambda s: len(s["turns"]) > after_turns and not s["audible"] and not s["speaking"], "the agent to speak", timeout)

    async def opt_in(self):
        await self.loaded()
        s = await self.agent_done(0)
        for line in ("s_ok", "b_ok"):
            if s["state"] == "LISTENING":
                break
            n = len(s["turns"])
            await self.say(line)
            try:
                s = await self.until(lambda s: s["state"] == "LISTENING" or (len(s["turns"]) > n and not s["audible"]), "opt-in", 15)
            except Fail:
                s = await self.state()
        if s["state"] != "LISTENING":
            await self.say("b_ok")
        s = await self.until(lambda s: s["state"] == "LISTENING", "both opt-ins", 15)
        await asyncio.sleep(1.5)
        await self.until(lambda s: not s["audible"], "quiet after opt-in")

    async def negotiate(self, *lines):
        """Everything but the last line must get no spoken response."""
        n = len((await self.state())["turns"])
        for i, line in enumerate(lines):
            if i == len(lines) - 1:
                spoke = [t["text"] for t in (await self.state())["turns"][n:]]
                self.metrics["silent"] = not spoke
                self.metrics["spoke_early"] = spoke
            await self.say(line, gap=1.2)
        return n

    async def confirm_both(self, done=lambda s: s["state"] == "COMMITTED", tries=8):
        """Answer each question as the person being asked, until done."""
        seen = 0
        for _ in range(tries):
            s = await self.until(lambda s: done(s) or (s["state"] in ("READ_BACK", "CONFIRMING") and not s["audible"] and not s["speaking"]
                                                      and len(s["turns"]) > seen), "a question or the commit", 45)
            if done(s):
                return s
            seen = len(s["turns"])
            await asyncio.sleep(0.4)
            await self.say("s_yes" if "seller" not in s["confirmations"] else "b_yes")
            await asyncio.sleep(0.5)
        return await self.until(done, "the commit", 30)

    async def owner_decides(self, decision, phone=OWNER):
        aid = await self.db.fetchval("select a.id from approvals a join deals d on d.id=a.deal_id where d.session_id=$1 order by requested_at desc limit 1", self.sid)
        return await self.http.post(f"/api/approvals/{aid}/decide", json={"decision": decision}, headers={"Authorization": f"Bearer dev:{phone}"})

    async def deal(self):
        return await self.db.fetchrow("select * from deals where session_id=$1", self.sid)

    async def expect_committed(self, qty, rate, party="ravi"):
        d, b, a = await self.deal(), self.before, await self.books()
        total = qty * rate
        check(d and d["state"] == "COMMITTED", "deal is committed")
        check((float(d["quantity"]), d["rate_paise"], d["total_paise"]) == (qty, rate, total), f"terms {d['quantity']} {d['rate_paise']}")
        check(d["due_date"].weekday() == 4, f"due {d['due_date']}")
        check(a["entries"] == b["entries"] + 2 and a["reminders"] == b["reminders"] + 1, "one sale, one purchase, one reminder")
        check(a[party] == b[party] + total, "receivable moved by the total")
        check(a["stock"] == b["stock"] - qty, "stock moved")
        clips = await self.db.fetch("select party,method,clip_gcs_uri from deal_confirmations where deal_id=$1 and deal_version=$2 and answer='yes'", d["id"], d["version"])
        check({c["party"] for c in clips} == {"seller", "buyer"} and all(c["clip_gcs_uri"] for c in clips), "two clips")
        self.metrics["methods"] = [c["method"] for c in clips]
        bad = await self.db.fetchval("select count(*) from (select entry_id from journal_lines group by 1 having sum(debit_paise)<>sum(credit_paise)) x")
        check(bad == 0, "every entry balances")
        self.metrics["deal"] = {"quantity": qty, "rate": rate / 100, "total": total / 100, "due": str(d["due_date"])}

    async def expect_nothing_written(self):
        a = await self.books()
        check(a == self.before, f"nothing written: {self.before} -> {a}")


# ------------------------------------------------------------------ scenarios
async def happy(r):
    await r.opt_in()
    await r.negotiate("s_offer", "s_quality", "b_bargain", "s_firm", "b_settle")
    await r.confirm_both()
    await r.expect_committed(50, 4200)
    check(r.metrics["silent"], f"agent spoke during the negotiation: {r.metrics['spoke_early']}")


async def correction(r):
    await r.opt_in()
    n = await r.negotiate("s_offer", "b_accept")
    await r.until(lambda s: s["state"] in ("READ_BACK", "CONFIRMING") and s["speaking"], "the read-back to start", 40)
    await asyncio.sleep(2.0)
    t0 = time.monotonic()
    await r.say("b_fix15")
    ints = [t for t, _, e in r.events if e["type"] == "interrupted" and t > t0]
    r.metrics["barge_in_ms"] = int((ints[0] - t0) * 1000) if ints else None
    await r.until(lambda s: "15 kg" in s["terms"], "the correction", 30)
    await r.confirm_both()
    await r.expect_committed(15, 4200)
    check(ints, "the agent was interrupted")


async def _over(r, decision):
    await r.opt_in()
    await r.negotiate("s_offer100", "b_accept100")
    await r.until(lambda s: s["approval_pending"], "the approval request", 45)
    check((await r.owner_decides("approved", STAFF)).status_code == 403, "staff cannot approve")
    await r.expect_nothing_written()
    await asyncio.sleep(3)
    check((await r.owner_decides(decision)).status_code == 200, "owner decides")


async def over_approved(r):
    await _over(r, "approved")
    await r.confirm_both()
    await r.expect_committed(100, 4200, "babu")


async def over_rejected(r):
    await _over(r, "rejected")
    n = len((await r.state())["turns"])
    await r.agent_done(n, 30)
    await r.say("s_yes"); await asyncio.sleep(3); await r.say("b_yes"); await asyncio.sleep(6)
    check((await r.state())["state"] != "COMMITTED", "a rejected deal is not committed")
    await r.expect_nothing_written()


async def one_no(r):
    await r.opt_in()
    await r.negotiate("s_offer", "b_accept")
    s = await r.until(lambda s: s["state"] in ("READ_BACK", "CONFIRMING") and not s["audible"], "the read-back", 60)
    await r.say("s_yes")
    s = await r.until(lambda s: "seller" in s["confirmations"], "the seller's yes", 20)
    await r.until(lambda s: not s["audible"], "the question to the buyer", 20)
    await asyncio.sleep(0.5)
    v = s["version"]
    await r.say("b_no", gap=1)
    await r.say("s_forty", gap=1)
    await r.say("b_forty")
    s = await r.until(lambda s: s["version"] > v and "@ Rs 40" in s["terms"], "the new rate", 40)
    await r.confirm_both()
    await r.expect_committed(50, 4000)


async def undo(r):
    await r.opt_in()
    await r.negotiate("s_offer", "b_accept")
    s = await r.confirm_both()
    await r.until(lambda s: not s["audible"], "the receipt")
    await asyncio.sleep(1)
    await r.say("b_undo")
    await r.until(lambda s: s["state"] == "REVERSED", "the reversal", 40)
    a, b = await r.books(), r.before
    check(a["reversals"] == b["reversals"] + 2 and a["stock"] == b["stock"] and a["ravi"] == b["ravi"], "reversed exactly")


async def noisy(r):
    await r.opt_in()
    r.mics["counter"].noise = 1500
    await r.negotiate("s_noisy15", "b_noisy15")
    r.mics["counter"].noise = 250
    s = await r.until(lambda s: s["state"] in ("READ_BACK", "CONFIRMING"), "a read-back", 60)
    r.metrics["low_confidence"] = s["low"]
    await r.confirm_both()
    await r.expect_committed(15, 4200)
    check(s["low"], "quantity or rate marked low confidence under noise")


async def duplicate(r):
    await r.opt_in()
    await r.negotiate("s_offer", "b_accept")
    s = await r.until(lambda s: "duplicate" in s["exceptions"], "the duplicate to be caught", 40)
    await asyncio.sleep(8)
    check((await r.state())["state"] != "COMMITTED", "not committed")
    await r.expect_nothing_written()


async def skip_other(r):
    await r.opt_in()
    await r.negotiate("s_offer", "b_accept")
    await r.until(lambda s: s["state"] in ("READ_BACK", "CONFIRMING") and not s["audible"], "the read-back", 60)
    await r.say("s_yes")
    await r.until(lambda s: "seller" in s["confirmations"], "the seller's yes", 20)
    await r.until(lambda s: not s["audible"], "the question to the buyer", 20)
    for line in ("s_skip", "s_skip2", "s_skip"):
        await r.say(line)
        await asyncio.sleep(7)
        s = await r.state()
    # What counts is the record: no yes row for the buyer, and nothing on the books.
    await asyncio.sleep(8)
    s = await r.state()
    rows = await r.db.fetchval("select count(*) from deal_confirmations c join deals d on d.id=c.deal_id where d.session_id=$1 and c.party='buyer'", r.sid)
    check(rows == 0, "the seller's voice was stored as the buyer's yes")
    check(s["state"] != "COMMITTED", "not committed")
    await r.expect_nothing_written()


async def call(r):
    await r.opt_in()
    b0 = {k: len(v) for k, v in r.out.items()}
    await r.say("s_offer", gap=4)
    heard = {k: len(v) - b0[k] for k, v in r.out.items()}
    await r.say("b_accept", gap=4)
    r.metrics["buyer_heard_interpretation_s"] = round(heard["buyer"] / 48000, 1)
    await r.confirm_both()
    await r.expect_committed(50, 4200)
    check(heard["buyer"] > 24000, "the buyer heard the seller interpreted")
    check(set(r.metrics["methods"]) == {"voice_channel"}, "attributed by channel")


SCENARIOS = {"happy": (happy, {}), "correction": (correction, {}), "over_approved": (over_approved, {"party": BABU}),
             "over_rejected": (over_rejected, {"party": BABU}), "one_no": (one_no, {}), "undo": (undo, {}), "noisy": (noisy, {}),
             "duplicate": (duplicate, {"_prior": True}), "skip_other": (skip_other, {}), "call": (call, {"mode": "call"})}


async def run_one(name):
    import reset
    fn, kw = SCENARIOS[name]
    kw = dict(kw)
    c = await asyncpg.connect(DB)
    await c.close()
    await reset.reset(DB)
    if kw.pop("_prior", False):
        c = await asyncpg.connect(DB)
        from datetime import timedelta
        from vaakku_core import store
        from vaakku_core.dates import today_ist
        due = today_ist() + timedelta(days=(4 - today_ist().weekday()) % 7 or 7)
        sid = await c.fetchval("insert into sessions(mode,seller_business_id,buyer_business_id,closed_at) values('counter',$1,$2,now()) returning id", SELLER, I + "b1")
        did = await store.upsert_deal(c, None or str(__import__("uuid").uuid4()), session_id=sid, seller_business_id=SELLER, buyer_business_id=I + "b1", item_id=I + "d1",
                                      quantity=50, unit="kg", base_quantity=50, rate_paise=4200, total=210000, due_date=due, version=1, state="CONFIRMING", mode="counter", low_confidence=[])
        for p in ("seller", "buyer"):
            await store.add_confirmation(c, did, 1, p, "yes", "voice_directed", "file://seed", "ml")
        await c.close()
        pool = await asyncpg.create_pool(DB, min_size=1, max_size=2)
        await store.commit_deal(pool, did, 1)
        await pool.close()
    r = Run(name, **kw)
    res = {"scenario": name, "ok": False, "error": None}
    t0 = time.monotonic()
    try:
        async with r:
            await fn(r)
        if d := r.metrics.get("deal"):
            ear = res["ear"] = await independent_ear(HERE / "out" / f"{name}-{'counter' if r.mode == 'counter' else 'seller'}.wav")
            rb = [u for u in ear if u["kind"] == "read_back"]
            right = [u for u in rb if (u.get("quantity"), u.get("rate"), u.get("total")) == (d["quantity"], d["rate"], d["total"])]
            res["readbacks"], res["readbacks_right"] = len(rb), len(right)
            heard = [(u["language"], u.get("quantity"), u.get("rate"), u.get("total")) for u in rb]
            check({"ml", "hi"} <= {u["language"] for u in right}, f"the independent ear did not hear a correct read-back in both languages: {heard}")
            if name == "noisy":
                check(any(u["digits_spoken_separately"] for u in rb), "no digit-by-digit read-back was heard")
        res["ok"] = True
    except Exception as e:
        res["error"] = f"{type(e).__name__}: {e}"
        if not isinstance(e, Fail):
            traceback.print_exc()
    f = getattr(r, "final", {})
    if res["ok"] and res["error"]:
        res["ok"] = False
    res.update(seconds=round(time.monotonic() - t0), latencies=f.get("latencies", []), exceptions=f.get("exceptions", []),
               cost_usd=f.get("cost_micro_usd", 0) / 1e6, usage=f.get("usage"), agent=[t["text"] for t in f.get("turns", [])],
               heard=f.get("transcript", []), state=f.get("state"), timeline=f.get("timeline", []), segments=f.get("segments"),
               said=[(round(t - r.t0, 2), l, round(d, 2)) for t, l, d in r.said], **r.metrics)
    return res


async def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("names", nargs="+")
    ap.add_argument("--repeat", type=int, default=1)
    ap.add_argument("--json")
    ap.add_argument("-v", action="store_true")
    a = ap.parse_args()
    names = list(SCENARIOS) if a.names == ["all"] else a.names
    results, spent = [], 0.0
    for _ in range(a.repeat):
        for n in names:
            x = await run_one(n)
            results.append(x)
            spent += x["cost_usd"]
            if a.json:   # after every run, so an interrupted batch keeps its evidence
                pathlib.Path(a.json).write_text(json.dumps(results, ensure_ascii=False, indent=1), "utf-8")
            print(("PASS" if x["ok"] else "FAIL"), n, f"{x['seconds']}s", f"${x['cost_usd']:.4f}", "latency", x["latencies"], x["error"] or "", flush=True)
            if a.v or not x["ok"]:
                for line in x["agent"]:
                    print("   agent:", line)
                print("   heard:", "".join(x["heard"])[-400:], "| exceptions", x["exceptions"], flush=True)
    print(f"{sum(x['ok'] for x in results)}/{len(results)} passed, ${spent:.3f}")
    if a.json:
        pathlib.Path(a.json).write_text(json.dumps(results, ensure_ascii=False, indent=1), "utf-8")


if __name__ == "__main__":
    asyncio.run(main())
