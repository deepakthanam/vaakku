"""End to end against the deployed system, as a real client: Firebase sign-in, Firestore read through the rules, audio over
wss, then Cloud SQL, Storage, BigQuery and Cloud Tasks. Nothing here uses a development shortcut.

  GCP_PROJECT_ID=... python sim/cloud_check.py https://<gateway>
"""
import asyncio
import datetime as dt
import json
import os
import pathlib
import subprocess
import sys
import time

import httpx
import websockets

HERE = pathlib.Path(__file__).parent
ROOT = HERE.parent
sys.argv, GW = [sys.argv[0], "happy"], sys.argv[1]
P = os.environ["GCP_PROJECT_ID"]
R = os.environ.get("GCP_REGION", "asia-south1")
KEY = json.loads((ROOT / "apps/mobile/dart_defines.json").read_text())["FIREBASE_API_KEY"]
CODES = json.loads(next(x for x in (ROOT / ".env").read_text("utf-8").splitlines() if x.startswith("TEST_PHONE_CODES=")).split("=", 1)[1])
I = "00000000-0000-4000-8000-0000000000"
FS = f"https://firestore.googleapis.com/v1/projects/{P}/databases/(default)/documents"
FRAME = 3200
ok = True


def report(name, good, detail=""):
    global ok
    ok &= bool(good)
    print("PASS" if good else "FAIL", name, detail, flush=True)


def unwrap(v):
    k, x = next(iter(v.items()))
    if k == "mapValue":
        return {a: unwrap(b) for a, b in x.get("fields", {}).items()}
    if k == "arrayValue":
        return [unwrap(b) for b in x.get("values", [])]
    return int(x) if k == "integerValue" else None if k == "nullValue" else x


async def sign_in(c, phone):
    u = "https://identitytoolkit.googleapis.com/v1/accounts"
    s = (await c.post(f"{u}:sendVerificationCode?key={KEY}", json={"phoneNumber": phone, "recaptchaToken": "test"})).json()
    r = (await c.post(f"{u}:signInWithPhoneNumber?key={KEY}", json={"sessionInfo": s.get("sessionInfo"), "code": CODES[phone]})).json()
    if "idToken" not in r:
        raise SystemExit(f"sign-in failed: {s.get('error', r.get('error'))}")
    return r["idToken"], r["localId"]


async def main():
    from run import load
    async with httpx.AsyncClient(timeout=60) as c:
        owner, _ = await sign_in(c, "+919999900001")
        outsider, _ = await sign_in(c, "+919999900004")
        H, X = {"Authorization": f"Bearer {owner}"}, {"Authorization": f"Bearer {outsider}"}
        me = (await c.get(f"{GW}/api/me", headers=H)).json()
        report("sign-in links the seeded owner", any(b["role"] == "owner" and b["name"].startswith("Kochi") for b in me.get("businesses", [])), me)
        r = await c.post(f"{GW}/api/sessions", headers=X, json={"business_id": I + "a1", "mode": "counter", "party_id": I + "c1", "seller_language": "ml", "buyer_language": "hi"})
        report("another business cannot open a session as the seller", r.status_code == 403, r.status_code)
        s = (await c.post(f"{GW}/api/sessions", headers=H, json={"business_id": I + "a1", "mode": "counter", "party_id": I + "c1", "seller_language": "ml", "buyer_language": "hi"})).json()
        sid = s["session_id"]
        report("outsider cannot read the session", (await c.get(f"{FS}/sessions/{sid}", headers=X)).status_code == 403)
        report("client cannot write the session", (await c.patch(f"{FS}/sessions/{sid}", headers=H, json={"fields": {"state": {"stringValue": "COMMITTED"}}})).status_code == 403)
        async with websockets.connect(GW.replace("https", "wss") + f"/ws/session/{sid}", max_size=None) as bad:
            await bad.send(json.dumps({"type": "auth", "id_token": outsider, "role": "counter"}))
            report("outsider refused on the socket", json.loads(await bad.recv()).get("code") == "forbidden")
        ws = await websockets.connect(GW.replace("https", "wss") + f"/ws/session/{sid}", max_size=None)
        await ws.send(json.dumps({"type": "auth", "id_token": owner, "role": "counter"}))
        buf, play, lat, speaking = bytearray(), [0.0], [], [False]

        async def up():
            t = time.monotonic()
            import random
            while True:
                t += 0.1
                await asyncio.sleep(max(0, t - time.monotonic()))
                f, buf[:FRAME] = bytes(buf[:FRAME]), b""
                await ws.send(f.ljust(FRAME, b"\0") if f else bytes(random.randrange(0, 60) if i % 2 == 0 else 0 for i in range(FRAME)))

        async def down():
            async for m in ws:
                if isinstance(m, bytes):
                    play[0] = max(play[0], time.monotonic()) + len(m) / 48000
                else:
                    e = json.loads(m)
                    if e["type"] == "latency":
                        lat.append(e["ms"])
                    elif e["type"] == "agent_speaking":
                        speaking[0] = e["value"]
                    elif e["type"] == "interrupted":
                        play[0] = time.monotonic()
        tasks = [asyncio.create_task(up()), asyncio.create_task(down())]

        async def doc():
            r = await c.get(f"{FS}/sessions/{sid}", headers=H)
            r.raise_for_status()
            return {k: unwrap(v) for k, v in r.json()["fields"].items()}

        async def quiet(after, timeout=60):
            """Wait until the agent has said something new and finished playing it."""
            end = time.monotonic() + timeout
            while time.monotonic() < end:
                if play[0] > after and time.monotonic() > play[0] + 0.5 and not speaking[0]:
                    return
                await asyncio.sleep(0.1)
            raise SystemExit(f"agent did not speak: {await doc()}")

        async def say(n):
            pcm = load(n)
            buf.extend(pcm)
            await asyncio.sleep(len(pcm) / 32000 + 0.4)
        t = 0
        await quiet(t)
        for line in ("s_ok", "b_ok"):
            t = time.monotonic()
            await say(line)
            if line == "s_ok":
                await quiet(t)
        for _ in range(40):
            if (await doc())["state"] == "LISTENING":
                break
            await asyncio.sleep(0.5)
        await asyncio.sleep(3)
        t = time.monotonic()
        for line in ("s_offer", "b_accept"):
            await say(line)
            await asyncio.sleep(1)
        for _ in range(8):
            await quiet(t)
            d = await doc()
            if d["state"] == "COMMITTED":
                break
            t = time.monotonic()
            await say("s_yes" if not d["confirmed"]["seller"] else "b_yes")
            for _ in range(20):
                d = await doc()
                if d["state"] == "COMMITTED" or play[0] > t:
                    break
                await asyncio.sleep(0.5)
        d = await doc()
        report("deal committed through the deployed system", d["state"] == "COMMITTED", {k: d.get(k) for k in ("state", "deal", "receipts")})
        acts = (await c.get(f"{FS}/sessions/{sid}/actions?pageSize=50", headers=H)).json().get("documents", [])
        report("action panel has every tool call", len(acts) >= 6, [(unwrap(a["fields"]["tool"]), unwrap(a["fields"]["latency_ms"])) for a in acts])
        print("voice response ms:", lat)
        did, committed = (d.get("deal") or {}).get("deal_id"), time.time()
        if d["state"] != "COMMITTED":
            for x in tasks:
                x.cancel()
            sys.exit(1)
        v = (await c.get(f"{GW}/api/deals/{did}?business_id={I}a1", headers=H)).json()
        bal = sum(e["debit_paise"] - e["credit_paise"] for e in v["entries"])
        report("own journal entries balance", bal == 0 and len(v["entries"]) == 2, v["entries"])
        clip = await c.get(v["confirmations"][0]["clip_url"]) if v["confirmations"][0]["clip_url"] else None
        report("two clips, playable from a signed URL", len(v["confirmations"]) == 2 and clip is not None and clip.status_code == 200 and clip.content[:4] == b"RIFF", clip and clip.status_code)
        report("outsider cannot read the deal", (await c.get(f"{GW}/api/deals/{did}?business_id={I}a1", headers=X)).status_code == 403)
        a = await c.post(f"{GW}/api/ledger/ask", headers=H, json={"business_id": I + "a1", "question": "How much does Ravi Traders owe me?", "language": "en"}, timeout=110)
        report("ledger agent on Agent Runtime answers from the books", a.status_code == 200 and "6100" in a.json().get("answer", "").replace(",", ""), a.text[:200])
        try:
            await ws.send(json.dumps({"type": "end_session"}))
        except websockets.ConnectionClosed:
            pass   # the server already closed after the post-commit silence
        await asyncio.sleep(5)
        for x in tasks:
            x.cancel()
        cap = (await c.get(f"{FS}/sessions/{sid}/captions", headers=H)).json().get("documents", [])
        report("captions deleted on close", cap == [], len(cap))
        gc = "gcloud.cmd" if os.name == "nt" else "gcloud"
        tasks_out = subprocess.run([gc, "tasks", "list", "--queue=reminders", f"--location={R}", f"--project={P}", "--format=value(name,scheduleTime)"], capture_output=True, text=True).stdout
        report("reminder task exists", did in tasks_out, tasks_out.strip()[-120:])
        bq, found = "bq.cmd" if os.name == "nt" else "bq", None
        while time.time() - committed < 90 and not found:
            q = f"select count(*) n from `{P}.vaakku.events` where json_value(data,'$.type')='deal.committed' and json_value(data,'$.deal_id')='{did}'"
            o = subprocess.run([bq, f"--project_id={P}", "query", "--use_legacy_sql=false", "--format=json", "--quiet", q], capture_output=True, text=True).stdout
            found = '"n":"1"' in o.replace(" ", "")
            if not found:
                await asyncio.sleep(3)
        report("deal.committed is in BigQuery", found, f"{time.time() - committed:.0f} s after commit (including the checks above)")
        sys.exit(0 if ok else 1)


asyncio.run(main())
