"""Calls the three ADK agents: on Agent Runtime when a resource name is configured, in-process otherwise (development).

Every call is bounded by a timeout and fails soft: the agents advise, the state machine decides.
"""
import asyncio
import json
import logging
import time

from .config import cfg

log = logging.getLogger("vaakku.agents")
_remote, _local = {}, {}


def _get_remote(name):
    if name not in _remote:
        import agentplatform
        _remote[name] = agentplatform.Client(project=cfg.project, location=cfg.region).runtimes.get(name=name)
    return _remote[name]


def _get_local(kind):
    if kind not in _local:
        from google.adk.runners import InMemoryRunner
        from vaakku_agents import agents
        _local[kind] = InMemoryRunner(agent=getattr(agents, kind)(), app_name=kind)
    return _local[kind]


def warm():
    for kind, res in (("deal_verifier", cfg.verifier_agent), ("approver", cfg.approver_agent), ("ledger_agent", cfg.ledger_agent)):
        _get_remote(res) if res else _get_local(kind)


async def _ask(kind: str, resource: str, message: str, user: str, state: dict, timeout: float) -> str:
    async def go():
        text = ""
        if resource:
            app = await asyncio.to_thread(_get_remote, resource)
            s = await app.async_create_session(user_id=user, state=state)
            async for ev in app.async_stream_query(user_id=user, session_id=s["id"], message=message):
                for p in (ev.get("content") or {}).get("parts", []):
                    text = p.get("text") or text
        else:
            from google.genai import types as t
            r = _get_local(kind)
            s = await r.session_service.create_session(app_name=kind, user_id=user, state=state)
            async for ev in r.run_async(user_id=user, session_id=s.id, new_message=t.Content(role="user", parts=[t.Part(text=message)])):
                if ev.is_final_response() and ev.content:
                    text = "".join(p.text or "" for p in ev.content.parts or [])
        return text
    return await asyncio.wait_for(go(), timeout)


_warmed = {}


async def keep_warm(*kinds):
    """Agent Runtime scales to zero and a cold start takes 14 to 20 s, so wake it when a session or the owner view opens."""
    async def one(kind, res):
        if not res or time.monotonic() - _warmed.get(kind, -1e9) < 300:
            return
        _warmed[kind] = time.monotonic()
        try:
            app = await asyncio.to_thread(_get_remote, res)
            await app.async_create_session(user_id="warm")
        except Exception as e:
            log.warning("warming %s: %s", kind, str(e)[:120])
    res = {"deal_verifier": cfg.verifier_agent, "approver": cfg.approver_agent, "ledger_agent": cfg.ledger_agent}
    await asyncio.gather(*(one(k, res[k]) for k in kinds))


async def verify(transcript: str, proposed: dict) -> dict:
    """Independent extraction, then a plain comparison in code. The agent never sees the proposed numbers, so it cannot just agree."""
    t0 = time.monotonic()
    try:
        raw = await _ask("deal_verifier", cfg.verifier_agent, f"Today is {proposed['today']}.\nTranscript:\n{transcript}", "gateway", {}, 15)
        x = json.loads(raw)
    except Exception as e:
        log.warning("verifier unavailable: %s %s", type(e).__name__, str(e)[:200])
        return {"disagrees": [], "ms": int((time.monotonic() - t0) * 1000), "error": True}
    bad = []
    if x.get("quantity") is not None and abs(x["quantity"] - proposed["quantity"]) > 1e-6:
        bad.append("quantity")
    if x.get("rate_inr") is not None and abs(x["rate_inr"] - proposed["rate_inr"]) > 1e-6:
        bad.append("rate")
    if x.get("due_date") and x["due_date"] != proposed["due_date"]:
        bad.append("due_date")
    return {"agreed": bool(x.get("agreed")), "disagrees": bad, "ms": int((time.monotonic() - t0) * 1000)}


async def compose_approval(facts: dict) -> str:
    try:
        return (await _ask("approver", cfg.approver_agent, json.dumps(facts, default=str), "gateway",
                           {"business_id": facts["business_id"], "buyer_party_id": facts["buyer_party_id"]}, 20)).strip()
    except Exception as e:
        log.warning("approver unavailable: %s %s", type(e).__name__, str(e)[:200])
        return ""


async def ask_ledger(business_id: str, user_id: str, question: str, language: str) -> str:
    # business_id travels in session state, set here by the server: the model cannot choose whose books it reads.
    return await _ask("ledger_agent", cfg.ledger_agent, question, user_id, {"business_id": business_id, "language": language}, 100)
