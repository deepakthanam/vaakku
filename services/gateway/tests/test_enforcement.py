"""A model that misbehaves. The Live API is faked here on purpose: these tests drive the tool executor with calls a
well-behaved model would never make, against a real Postgres, and check that nothing reaches a ledger."""
import asyncio
import os
import sys
import time
from pathlib import Path

import asyncpg
import pytest

URL = os.environ.get("TEST_DATABASE_URL")
pytestmark = pytest.mark.skipif(not URL, reason="TEST_DATABASE_URL not set")
ROOT = Path(__file__).parents[3]
sys.path[:0] = [str(ROOT / "services" / "gateway"), str(ROOT / "db")]
os.environ.update(DEV_MODE="1", CLIPS_BUCKET="", DEV_CLIP_DIR=str(ROOT / "sim" / "out" / "clips"))

from vaakku_gateway import agents_client, clip_judge, infra, session as sess  # noqa: E402
from vaakku_gateway.config import cfg  # noqa: E402
from vaakku_core.state import S  # noqa: E402

cfg.clips_bucket, cfg.approval_timeout_s = "", 0.3
I = "00000000-0000-4000-8000-0000000000"
OFFER = dict(item="onion", quantity=50, unit="kg", rate_per_unit_inr=42, due_text="Friday", source_utterance="x", offered_by="seller", accepted_by="buyer")


class Doc:
    def __init__(self, *_): pass
    def update(self, **k): pass
    def action(self, n=None, **k): return 1
    def caption(self, n=None, **k): return 1
    async def close(self): pass


class Live:
    def __init__(self): self.sent, self.said = [], []
    async def respond(self, cid, name, result, scheduling=None): self.sent.append((name, result, scheduling)); return True
    async def say(self, text, complete=True): self.said.append(text)
    async def close(self): pass


def rig(mode="counter", party="c1"):
    def deco(fn):
        async def go():
            import reset
            await reset.reset(URL)
            infra.pool = await asyncpg.create_pool(URL, min_size=1, max_size=3, statement_cache_size=0)
            infra.LiveDoc, infra.publish = Doc, lambda t, /, **k: None
            async def none(*a, **k): return 0
            infra.push, agents_client.compose_approval = none, none
            async def heard(*a, **k): return {"ok": True, "reason": "ok", "ms": 1}
            clip_judge.judge = heard
            async def agree(*a): return {"disagrees": []}
            agents_client.verify = agree
            b = {"c1": "b1", "c2": "b2"}[party]
            sid = await infra.pool.fetchval("insert into sessions(mode,seller_business_id,buyer_business_id,buyer_party_id) values($1,$2,$3,$4) returning id", mode, I + "a1", I + b, I + party)
            s = await sess.DealSession.load(str(sid))
            s.live, s._approval_doc = Live(), lambda *a, **k: None
            try:
                await fn(Rig(s))
            finally:
                assert await ledger_ok()
                await infra.pool.close()
        def test(): asyncio.run(go())
        test.__name__ = fn.__name__
        return test
    return deco


async def ledger_ok():
    """Whatever happened, every sale or purchase on the books has two yeses to the recorded version."""
    return 0 == await infra.pool.fetchval("""select count(*) from journal_entries e join deals d on d.id=e.deal_id where e.kind in('sale','purchase')
        and (select count(*) from deal_confirmations c where c.deal_id=d.id and c.deal_version=d.version and c.answer='yes')<>2""")


class Rig:
    def __init__(self, s): self.s = s

    async def call(self, name, **args):
        await self.s._run_tool("id", name, args)
        return self.s.live.sent[-1][1]

    async def agent(self, text="hello"):
        """The agent speaks a turn that has finished playing."""
        await asyncio.sleep(0.02)
        await self.s.on_transcript("out", text)
        await self.s.on_audio(b"\0" * 960)
        await self.s.on_turn_complete()
        await asyncio.sleep(0.05)

    def speak(self, who="room"):
        ch = self.s.ch["room" if self.s.mode == "counter" else who]
        t = time.monotonic()
        ch.frames.append((t, b"\1\0" * 1600)); ch.segments.append((t, t + 0.2)); ch.last_speech = t + 0.2
        return asyncio.sleep(0.25)

    async def answer(self, who): await self.agent("Total 2,100"); await self.speak(who)

    async def opted_in(self):
        for p in ("seller", "buyer"):
            await self.answer(p)
            assert not (await self.call("record_opt_in", party=p, answer="yes")).get("refused")
        assert self.s.m.state == S.LISTENING

    async def agreed(self, **kw):
        await self.opted_in()
        await self.call("propose_deal", **{**OFFER, **kw, "accepted_by": "nobody"})
        await self.s.on_transcript("in", "theek hai, pakka")
        return await self.call("propose_deal", **{**OFFER, **kw})

    async def yes(self, p, v=None):
        await self.answer(p)
        return await self.call("record_confirmation", party=p, deal_version=v or self.s.m.version, answer="yes")

    async def written(self): return await infra.pool.fetchval("select count(*) from journal_entries where kind<>'opening'")


@rig()
async def test_happy_path_commits(r):
    await r.agreed()
    assert (await r.yes("seller"))["confirmations"] == ["seller"]
    assert (await r.yes("buyer"))["ready_to_commit"]
    assert (await r.call("commit_deal", deal_version=1))["committed"]
    assert (await r.call("commit_deal", deal_version=1))["already"] and await r.written() == 2


@rig()
async def test_opt_in_cannot_be_invented(r):
    assert (await r.call("record_opt_in", party="seller", answer="yes"))["refused"]             # nobody was asked
    await r.agent()
    assert (await r.call("record_opt_in", party="seller", answer="yes"))["refused"]             # nobody answered
    await r.speak()
    assert not (await r.call("record_opt_in", party="seller", answer="yes")).get("refused")
    assert (await r.call("record_opt_in", party="buyer", answer="yes"))["code"] == "one_answer_each"
    assert (await r.call("propose_deal", **OFFER))["refused"] and await r.written() == 0


@rig()
async def test_confirmation_before_read_back(r):
    await r.agreed()
    await r.speak()
    x = await r.call("record_confirmation", party="seller", deal_version=1, answer="yes")
    assert x["code"] == "wrong_state"


@rig()
async def test_read_back_without_the_amount_does_not_count(r):
    await r.agreed()
    await r.agent("Is that fine?"); await r.speak()
    assert (await r.call("record_confirmation", party="seller", deal_version=1, answer="yes"))["code"] == "not_read_back"


@rig()
async def test_speech_before_the_read_back_is_not_an_answer(r):
    await r.agreed()
    await r.agent("One moment."); await r.speak()        # "haan haan" to something else
    await r.agent("Total 2,100")                          # read back; nobody answers
    x = await r.call("record_confirmation", party="seller", deal_version=1, answer="yes")
    assert x["refused"] and x["code"] in ("answer_before_read_back", "one_answer_each") and not r.s.m.confirmations


@rig()
async def test_an_old_answer_has_expired(r):
    await r.agreed(); await r.agent("Total 2,100")
    now = time.monotonic()
    r.s.turns[-1].start = r.s.turns[-1].ended = now - 20
    r.s.version_at = now - 30
    r.s.ch["room"].segments.clear(); r.s.ch["room"].segments.append((now - 12, now - 11))
    assert (await r.call("record_confirmation", party="seller", deal_version=1, answer="yes"))["code"] == "not_heard"


@rig()
async def test_buyer_needs_their_own_read_back(r):
    await r.agreed(); await r.yes("seller")
    await r.agent("And you?"); await r.speak()
    assert (await r.call("record_confirmation", party="buyer", deal_version=1, answer="yes"))["code"] == "not_read_back"


@rig()
async def test_one_answer_counts_for_one_person(r):
    await r.agreed(); await r.yes("seller")
    x = await r.call("record_confirmation", party="buyer", deal_version=1, answer="yes")
    assert x["code"] in ("not_read_back", "one_answer_each")
    assert (await r.call("commit_deal", deal_version=1))["refused"] and await r.written() == 0


@rig()
async def test_silence_is_not_a_yes(r):
    await r.agreed(); await r.agent("Total 2,100")
    x = await r.call("record_confirmation", party="seller", deal_version=1, answer="yes")
    assert x["refused"] and x["code"] in ("not_heard", "not_asked", "one_answer_each")


@rig()
async def test_straight_to_commit(r):
    assert (await r.call("commit_deal", deal_version=0))["refused"]
    await r.agreed()
    assert (await r.call("commit_deal", deal_version=1))["refused"] and await r.written() == 0


@rig()
async def test_change_after_both_yes(r):
    await r.agreed(); await r.yes("seller"); await r.yes("buyer")
    await r.call("propose_deal", **{**OFFER, "quantity": 500})
    for v in (1, 2):
        assert (await r.call("commit_deal", deal_version=v))["refused"]
    assert await r.written() == 0 and not r.s.m.confirmations


@rig()
async def test_old_version_confirmation(r):
    await r.agreed(); await r.agent("Total 2,100")
    await r.call("propose_deal", **{**OFFER, "quantity": 15}); await r.speak()
    assert (await r.call("record_confirmation", party="seller", deal_version=1, answer="yes"))["code"] == "stale_version"


@rig(party="c2")
async def test_over_limit_cannot_be_talked_past(r):
    x = await r.agreed(quantity=100)
    assert x["state"] == "NEEDS_APPROVAL"
    await r.agent("Total 4,200"); await r.speak()
    assert (await r.call("record_confirmation", party="seller", deal_version=1, answer="yes"))["refused"]
    assert (await r.call("request_approval", deal_version=1, reason="x"))["decision"] == "timeout"
    assert (await r.call("commit_deal", deal_version=1))["refused"] and await r.written() == 0
    assert await infra.pool.fetchval("select count(*) from approvals where decision='approved'") == 0


@rig("call")
async def test_call_mode_yes_must_come_from_that_channel(r):
    await r.agreed()
    await r.agent("Total 2,100"); await r.speak("seller")
    assert not (await r.call("record_confirmation", party="seller", deal_version=1, answer="yes")).get("refused")
    await asyncio.sleep(0.1)
    await r.agent("Total 2,100"); await r.speak("seller")          # the seller answers for the buyer
    r.s.ch["buyer"].segments.clear()
    assert (await r.call("record_confirmation", party="buyer", deal_version=1, answer="yes"))["code"] == "not_heard"
    assert (await r.call("commit_deal", deal_version=1))["refused"] and await r.written() == 0


@rig()
async def test_tap_is_refused_until_voice_failed_twice(r):
    await r.agreed(); await r.agent("Total 2,100")
    await r.s.tap_confirm("counter", "seller", 1, "yes")
    assert not r.s.m.confirmations
    r.s.ch["room"].segments.clear()
    for _ in range(2): await r.call("record_confirmation", party="seller", deal_version=1, answer="yes")
    await r.s.tap_confirm("counter", "seller", 1, "yes")
    assert r.s.m.confirmations["seller"].method == "tap"


@rig()
async def test_offer_alone_gets_no_words_and_no_voice(r):
    await r.opted_in()
    x = await r.call("propose_deal", **{**OFFER, "accepted_by": "nobody"})
    assert "2100" not in x["next_step"] and r.s.live.sent[-1][2] == "SILENT"
    n = len(r.s.turns); await r.agent("Shall I record it?")
    assert len(r.s.turns) == n                                         # muted
    await r.s.on_transcript("in", "nalla saadhanamaa, innale vanna fresh ulli")
    x = await r.call("propose_deal", **OFFER)                              # praise is not acceptance
    assert "2100" not in x["next_step"]
    await r.s.on_transcript("in", "theek hai")
    x = await r.call("propose_deal", **{**OFFER, "quantity": 60})          # "accepted" in the same breath as new terms
    assert "2100" not in x["next_step"]


@rig()
async def test_unknown_tools_and_arguments(r):
    for name, a in (("drop_tables", {}), ("propose_deal", {"total": 1}), ("commit_deal", {}), ("run_tool", {}), ("confirm", {"party": "x"})):
        x = await r.call(name, **a)
        assert x["refused"] and x["code"] in ("bad_call",), (name, x)


@rig()
async def test_undo_needs_someone_to_have_spoken(r):
    await r.agreed(); await r.yes("seller"); await r.yes("buyer"); await r.call("commit_deal", deal_version=1)
    r.s.ch["room"].segments.clear(); r.s.ch["room"].last_speech = 0
    assert (await r.call("undo_entry", deal_id="x", reason="r"))["code"] == "not_heard"
    await r.speak()
    assert (await r.call("undo_entry", deal_id="x", reason="r"))["reversed"]


@rig()
async def test_noise_forces_digit_by_digit(r):
    r.s.ch["room"].floor = 900
    x = await r.agreed()
    assert set(x["low_confidence_fields"]) == {"quantity", "rate"}
    from vaakku_core.spoken import digits
    assert digits("50", "ml") in x["next_step"]


def verdicts(reason, party=None, delay=0.0):
    async def j(clip, a, b, p, lang, other, *_):
        await asyncio.sleep(delay)
        bad = party in (None, p)
        return {"ok": not bad, "reason": reason if bad else "ok", "ms": 1}
    clip_judge.judge = j


@rig()
async def test_yes_refused_by_the_clip_judge_writes_nothing(r):
    await r.agreed()
    verdicts("speaks_for_another", "buyer", 0.3)
    await r.yes("seller"); await r.yes("buyer")
    assert (await r.call("commit_deal", deal_version=1))["refused"]
    assert await r.written() == 0 and "buyer" not in r.s.m.confirmations
    assert await infra.pool.fetchval("select count(*) from deal_confirmations where party='buyer'") == 0
    assert any("buyer's own clear yes" in x for x in r.s.live.said)
    verdicts("x", "nobody")
    assert (await r.yes("buyer"))["ready_to_commit"] and (await r.call("commit_deal", deal_version=1))["committed"]


@rig()
async def test_clip_judge_down_means_no_commit(r):
    await r.agreed(); verdicts("unavailable")
    await r.yes("seller"); await r.yes("buyer")
    assert (await r.call("commit_deal", deal_version=1))["refused"] and await r.written() == 0


@rig()
async def test_commit_waits_for_the_verdicts(r):
    await r.agreed(); verdicts("x", "nobody", 1.0)
    await r.yes("seller"); await r.yes("buyer")
    assert (await r.call("commit_deal", deal_version=1))["committed"] and await r.written() == 2


@rig()
async def test_first_answer_is_never_the_buyers(r):
    await r.agent(); await r.speak()
    assert (await r.call("record_opt_in", party="buyer", answer="yes"))["code"] == "seller_first"
    assert not (await r.call("record_opt_in", party="seller", answer="yes")).get("refused")   # the same answer, rightly labelled
    await r.answer("x"); await r.call("record_opt_in", party="buyer", answer="yes")
    await r.call("propose_deal", **{**OFFER, "accepted_by": "nobody"})
    await r.call("propose_deal", **{**OFFER, "source_utterance": "theek hai"})                # quoted, though not transcribed
    assert r.s.settled
    await r.answer("x")
    assert (await r.call("record_confirmation", party="buyer", deal_version=1, answer="yes"))["code"] == "seller_first"
