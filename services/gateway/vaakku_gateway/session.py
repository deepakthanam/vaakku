"""One deal session: sockets, audio routing, the Live agent, the state machine and the tool executor.

The model proposes; this code decides. Every tool the model can call ends in DealMachine or store.commit_deal, and
neither believes the model.
"""
import asyncio
import datetime as dt
import inspect
import logging
import time
import uuid
from collections import deque
from decimal import Decimal, InvalidOperation

from vaakku_core import receipts, rules, spoken, store
from vaakku_core.dates import resolve_due, today_ist
from vaakku_core.money import AMBIGUOUS_UNITS, fmt_qty, norm_unit, rupees, to_base, to_paise, total_paise
from vaakku_core.state import OPEN, DealMachine, Rejected, S, Terms

from . import agents_client, audio, clip_judge, infra, instruction
from .config import cfg
from .live import LiveAgent, TranslateLeg
from .session_names import ITEM_NAMES

log = logging.getLogger("vaakku.session")
SESSIONS: dict[str, "DealSession"] = {}



class Turn:
    """One stretch of agent speech. ended is when playback finishes, which is later than when the bytes arrive."""
    def __init__(self, n, start):
        self.n, self.start, self.ended, self.used_by, self.text = n, start, start, None, ""


class DealSession:
    def __init__(self, row, seller, buyer, buyer_party_id, items):
        self.id, self.mode = str(row["id"]), row["mode"]
        self.seller, self.buyer = seller, buyer          # {id, name, language}
        self.buyer_party_id, self.items = str(buyer_party_id), items
        self.m = DealMachine()
        self.deal_id: str | None = None
        self.sockets: dict[str, object] = {}              # role -> WebSocket
        names = ("room",) if self.mode == "counter" else ("seller", "buyer")
        self.ch = {n: audio.Channel(n) for n in names}
        self.jitter = {n: deque(maxlen=6) for n in names}
        self.doc = infra.LiveDoc(self.id)
        self.live: LiveAgent | None = None
        self.legs: dict[str, TranslateLeg] = {}           # keyed by whose downlink it feeds
        self.lock = asyncio.Lock()
        self.turns: list[Turn] = []
        self.turn: Turn | None = None
        self.speaking = False
        self.transcript: deque = deque(maxlen=40)         # memory only, for the verifier; never persisted
        self.cap: dict[str, list] = {}
        self.voice: dict[str, bytes] = {}                 # each person's opt-in answer, in memory only, to compare voices
        self.judging: dict[str, asyncio.Task] = {}
        self.quoted: deque = deque(maxlen=20)             # memory only, like the transcript
        self.settled = False
        self.may_speak_until = 0.0                        # a reason to speak during the negotiation lasts this long
        self.muted = False
        self.nudged_for = None
        self.transcript_n = self.terms_mark = 0           # pieces heard so far; how many when the terms last changed
        self.asked_for = None
        self.version_at = 0.0                             # when the current version was made
        self.confirmed_at: dict[str, float] = {}
        self.confirm_failures = {"seller": 0, "buyer": 0}
        self.approval_future: asyncio.Future | None = None
        self.approval_ids: dict[str, int] = {}
        self.cancelled_calls: set[str] = set()
        self.usage = {"text_in": 0, "audio_in": 0, "text_out": 0, "audio_out": 0}
        self.latencies: list[int] = []
        self.exceptions: list[str] = []
        self.tap_used = False
        self.started = time.monotonic()
        self.last_activity = self.started
        self.closed_at_commit = None
        self.tasks: set[asyncio.Task] = set()
        self.closed = False
        self.started_live = asyncio.Lock()
        self.timeline: list = []                          # development only; memory only
        self.pending_text = ""
        self.frames_in = 0

    # ---------------------------------------------------------------- lifecycle
    @classmethod
    async def load(cls, session_id: str) -> "DealSession | None":
        if s := SESSIONS.get(session_id):
            return s
        p = infra.pool
        row = await p.fetchrow("select * from sessions where id=$1 and closed_at is null", session_id)
        if not row or not row["buyer_business_id"]:
            return None
        biz = {r["id"]: r for r in await p.fetch("select id,name from businesses where id=any($1::uuid[])",
                                                 [row["seller_business_id"], row["buyer_business_id"]])}
        sb, bb = biz[row["seller_business_id"]], biz[row["buyer_business_id"]]
        items = await store.items(p, row["seller_business_id"])
        if s := SESSIONS.get(session_id):
            return s
        s = cls(row, {"id": str(sb["id"]), "name": sb["name"], "language": row["seller_language"]},
                {"id": str(bb["id"]), "name": bb["name"], "language": row["buyer_language"]}, row["buyer_party_id"], items)
        SESSIONS[session_id] = s
        return s

    def spawn(self, coro):
        t = asyncio.create_task(coro)
        self.tasks.add(t)

        def done(t):
            self.tasks.discard(t)
            if not t.cancelled() and t.exception():
                log.error("task failed", exc_info=t.exception())
        t.add_done_callback(done)
        return t

    async def attach(self, role: str, ws):
        old = self.sockets.get(role)
        self.sockets[role] = ws
        if old:
            try:
                await old.close(4000)
            except Exception:
                pass
        need = {"counter": {"counter"}, "call": {"seller", "buyer"}, "reach": {"seller", "buyer"}}[self.mode]
        if need <= set(self.sockets):
            async with self.started_live:
                if self.live is None and not self.closed:
                    await self._begin()

    def detach(self, role, ws):
        if self.sockets.get(role) is ws:
            del self.sockets[role]
            self.last_activity = time.monotonic()

    async def _begin(self):
        self.spawn(agents_client.keep_warm("deal_verifier", "approver"))
        infra.publish("session.started", session_id=self.id, mode=self.mode,
                      languages=f"{self.seller['language']}-{self.buyer['language']}")
        self.doc.update(state=self.m.state.value, mode=self.mode, seller=self._pub(self.seller), buyer=self._pub(self.buyer),
                        opt_in={"seller": False, "buyer": False}, confirmed={"seller": False, "buyer": False}, agent_speaking=False)
        text = instruction.build(seller_name=self.seller["name"], seller_language=self.seller["language"],
                                 buyer_name=self.buyer["name"], buyer_language=self.buyer["language"], items=self.items, mode=self.mode)
        vocab = [w for i in self.items for w in (i["name"], *i["aliases"])] + [self.seller["name"], self.buyer["name"], "Vaakku"]
        self.live = LiveAgent(text, vocab, self)
        if self.mode != "counter":
            for hearer, talker in (("buyer", "seller"), ("seller", "buyer")):
                side = getattr(self, hearer)
                self.legs[hearer] = TranslateLeg(side["language"], lambda pcm, h=hearer: self._leg_audio(h, pcm),
                                                 lambda t, h=hearer, k=talker: self._leg_caption(h, k, t))
                await self.legs[hearer].start()
            self.spawn(self._mixer())
        await self.live.start()
        self.spawn(self._watchdog())

    @staticmethod
    def _pub(side):
        return {"name": side["name"], "language": side["language"]}

    async def _watchdog(self):
        while not self.closed:
            await asyncio.sleep(1)
            now = time.monotonic()
            quiet = now - max([self.last_activity] + [c.last_speech for c in self.ch.values()])
            spoke = max(c.last_speech for c in self.ch.values())
            if (self.m.state in (S.CHECKED, S.NEEDS_APPROVAL) and not self.settled and now - spoke > 2.5 and self.nudged_for != spoke
                    and not self.agent_audible):
                self.nudged_for = spoke
                self.spawn(self._judge())
            if (self.m.state == S.NEEDS_APPROVAL and self.settled and not self.approval_future and quiet > 3
                    and not self.agent_audible and self.asked_for != self.m.version):
                self.asked_for = self.m.version
                self.spawn(self._approval_by_server(self.m.version))
            if self.closed_at_commit and not self.speaking and quiet > cfg.post_commit_silence_s:
                return self.spawn(self.close("done"))
            if not self.sockets and quiet > cfg.idle_s:
                return self.spawn(self.close("everyone_left"))
            if self.m.state == S.ABANDONED and not self.speaking and quiet > 5:
                return self.spawn(self.close("opted_out"))
            if now - self.started > cfg.max_session_s:
                return self.spawn(self.close("time_limit"))

    async def close(self, reason: str):
        if self.closed:
            return
        self.closed = True
        SESSIONS.pop(self.id, None)
        for x in (self.live, *self.legs.values()):
            if x:
                await x.close()
        if self.m.state not in (S.COMMITTED, S.REVERSED, S.ABANDONED):
            self.m.abandon()
            infra.publish("deal.abandoned", session_id=self.id, reason=reason)
        cost = self.cost_micro_usd()
        await infra.pool.execute("update sessions set closed_at=now(),voice_cost_micro_usd=$2 where id=$1", self.id, cost)
        if self.deal_id:
            await infra.pool.execute("update deals set voice_cost_micro_usd=$2 where id=$1", self.deal_id, cost)
        infra.publish("session.closed", session_id=self.id, reason=reason, state=self.m.state.value, cost_micro_usd=cost,
                      usage=self.usage, deal_id=self.deal_id, exceptions=self.exceptions, no_typing=not self.tap_used,
                      languages=f"{self.seller['language']}-{self.buyer['language']}", seconds=int(time.monotonic() - self.started))
        self.doc.update(state=self.m.state.value, agent_speaking=False)
        await self._json({"type": "closed"})
        for ws in list(self.sockets.values()):
            try:
                await ws.close()
            except Exception:
                pass
        await self.doc.close()
        if self.approval_future and not self.approval_future.done():
            self.approval_future.cancel()
        me = asyncio.current_task()
        for t in [t for t in self.tasks if t is not me]:
            t.cancel()

    def cost_micro_usd(self) -> int:
        p = cfg.price
        usd = sum(self.usage[k] * p[k] for k in self.usage) / 1e6
        usd += sum(x.in_s / 60 * p["tr_in_min"] + x.out_s / 60 * p["tr_out_min"] for x in self.legs.values())
        return round(usd * 1e6)

    def note(self, kind, detail=""):
        if cfg.dev:
            self.timeline.append((round(time.monotonic() - self.started, 2), kind, detail))

    # ---------------------------------------------------------------- audio in
    def audio_in(self, role: str, pcm: bytes):
        now = time.monotonic()
        name = "room" if self.mode == "counter" else ("seller" if role == "seller" else "buyer")
        self.ch[name].push(pcm, now)
        if not self.live:
            return
        if self.mode == "counter":
            self.live.feed(pcm)
        else:
            self.jitter[name].append(pcm)
            self.legs["buyer" if name == "seller" else "seller"].feed(pcm)

    async def _mixer(self):
        """Both uplinks, time-aligned into one stream for the deal agent."""
        silence = b"\0" * audio.FRAME
        next_t = time.monotonic()
        while not self.closed:
            next_t += 0.1
            await asyncio.sleep(max(0, next_t - time.monotonic()))
            fr = [(q.popleft() if q else silence) for q in self.jitter.values()]
            fr = [(f + silence)[:audio.FRAME] for f in fr]
            self.live.feed(audio.mix(*fr))

    # ---------------------------------------------------------------- audio out
    async def _bytes(self, roles, pcm):
        for r in roles:
            if ws := self.sockets.get(r):
                try:
                    await ws.send_bytes(pcm)
                except Exception:
                    pass

    async def _json(self, obj, roles=None):
        for r in list(roles or self.sockets):
            if ws := self.sockets.get(r):
                try:
                    await ws.send_json(obj)
                except Exception:
                    pass

    async def _leg_audio(self, hearer, pcm):
        # While the agent talks, the interpreter is muted so nobody hears the agent translated over itself.
        if not self.agent_audible:
            await self._bytes([hearer], pcm)

    async def _leg_caption(self, hearer, talker, text):
        if not self.agent_audible:
            self._caption(talker, hearer, getattr(self, hearer)["language"], text)

    @property
    def agent_audible(self) -> bool:
        return self.speaking or (bool(self.turns) and time.monotonic() < self.turns[-1].ended)

    def _caption(self, speaker, for_, language, text):
        """Append to the open caption line for this speaker; a pause or a change of speaker starts a new one."""
        key, now = f"{speaker}>{for_}", time.monotonic()
        cur = self.cap.get(key)
        if not cur or now - cur[2] > 1.5:
            cur = self.cap[key] = [None, "", now]
        cur[1] += text
        cur[2] = now
        cur[0] = self.doc.caption(cur[0], speaker=speaker, language=language, text=cur[1].strip(), final=False, **{"for": for_})

    # ---------------------------------------------------------------- Live callbacks
    async def on_ready(self, resumed):
        if not resumed:
            self.spawn(self.live.say(instruction.opening(self.seller, self.buyer)))

    async def on_live_failed(self, reason):
        await self._json({"type": "error", "code": "live_failed", "message": "The voice service stopped. Nothing has been recorded."})
        self.spawn(self.close("live_failed"))

    def _may_speak(self) -> bool:
        """During the negotiation the agent is heard only for a reason the server can see (silence is the default)."""
        m = self.m
        if m.state not in (S.LISTENING, S.PROPOSED, S.CHECKED, S.NEEDS_APPROVAL):
            return True
        if self.settled or time.monotonic() < self.may_speak_until:
            return True
        return any(w in " ".join(list(self.transcript)[-3:]).lower() for w in ("vaakku", "vakku", "വാക്ക", "वाक्कु", "वाक्कू", "வாக்கு"))

    async def on_audio(self, pcm):
        now = time.monotonic()
        if self.turn is None and not self.muted and not self._may_speak():
            self.muted = True
            self.note("muted", self.m.state.value)
            infra.publish("agent.muted", session_id=self.id, state=self.m.state.value)
        if self.muted:
            return
        if self.turn is None:
            self.turn = Turn(len(self.turns) + 1, now)
            self.turns.append(self.turn)
            self.turn.text, self.pending_text = self.pending_text, ""
            self.note("audio_start", self.m.state.value)
            last = max(c.last_speech for c in self.ch.values())
            if 0 < now - last < 10 and (len(self.turns) < 2 or last > self.turns[-2].start):
                ms = int((now - last) * 1000)
                self.latencies.append(ms)
                self.doc.update(last_latency_ms=ms)
                infra.publish("turn.latency", session_id=self.id, ms=ms, mode=self.mode)
                await self._json({"type": "latency", "ms": ms})
                with infra.tracer().start_as_current_span("voice.turn", start_time=time.time_ns() - ms * 1_000_000) as sp:
                    sp.set_attribute("latency_ms", ms)
                    sp.set_attribute("session_id", self.id)
        if not self.speaking:
            self.speaking = True
            self.doc.update(agent_speaking=True)
            await self._json({"type": "agent_speaking", "value": True})
        if self.m.state in (S.CHECKED, S.APPROVED) and self.settled:
            self.m.begin_read_back(self.m.version)
            self.doc.update(state=self.m.state.value)
        self.turn.ended = max(self.turn.ended, now) + len(pcm) / (audio.OUT_RATE * 2)
        self.last_activity = now
        await self._bytes(list(self.sockets), pcm)

    async def on_interrupted(self):
        self.note("interrupted")
        await self._json({"type": "interrupted"})
        if self.turns:
            self.turns[-1].ended = min(self.turns[-1].ended, time.monotonic())
        await self._stop_speaking()

    async def on_turn_complete(self):
        self.note("turn_complete")
        await self._stop_speaking()

    async def _stop_speaking(self):
        self.turn, self.muted, self.pending_text = None, False, ""
        if self.speaking:
            self.speaking = False
            self.doc.update(agent_speaking=False)
            await self._json({"type": "agent_speaking", "value": False})

    async def on_transcript(self, kind, text):
        self.note(kind, text)
        if kind == "in":
            self.transcript.append(text)
            self.transcript_n += 1
            if self.mode == "counter":
                self._caption("room", "both", "", text)
        else:
            if self.turn:
                self.turn.text += text
            else:
                self.pending_text += text     # transcript can arrive before the first audio of its turn
            if not self.muted:
                self._caption("agent", "both", "", text)

    async def on_usage(self, u):
        def add(details, side):
            for d in details or []:
                k = "audio" if str(getattr(d.modality, "value", d.modality)) == "AUDIO" else "text"
                self.usage[f"{k}_{side}"] += d.token_count or 0
        add(u.prompt_tokens_details, "in")
        add(u.response_tokens_details, "out")
        self.usage["text_out"] += u.thoughts_token_count or 0

    async def on_tool_cancel(self, ids):
        self.cancelled_calls.update(ids)

    async def on_tool_calls(self, calls):
        for fc in calls:
            self.spawn(self._run_tool(fc.id, fc.name, dict(fc.args or {})))

    # ---------------------------------------------------------------- tools
    async def _run_tool(self, call_id, name, args):
        t0 = time.monotonic()
        self.note("call", f"{name} {args}")
        n = self.doc.action(tool=name, status="running", latency_ms=0, summary=self._summary(name, args), at=dt.datetime.now(dt.timezone.utc))
        scheduling = None
        try:
            fn = getattr(self, f"_t_{name}", None)
            try:
                inspect.signature(fn).bind(**args)
            except TypeError:
                raise Rejected("bad_call", "unknown tool or arguments")
            with infra.tracer().start_as_current_span(f"tool.{name}"):
                if name == "request_approval":
                    result, scheduling = await self._t_request_approval(**args)   # waits for a person; must not hold the lock
                else:
                    async with self.lock:
                        result, scheduling = await fn(**args)
            status = "refused" if result.get("refused") else "ok"
        except Rejected as e:
            result, scheduling, status = {"refused": True, "code": e.code, "message": e.message, "state": self.m.state.value,
                                          "deal_version": self.m.version}, "WHEN_IDLE", "refused"
        except asyncio.CancelledError:
            raise
        except Exception:
            log.exception("tool %s failed", name)
            result, scheduling, status = {"refused": True, "code": "server_error", "message": "that failed on our side; nothing was written"}, "WHEN_IDLE", "error"
        ms = int((time.monotonic() - t0) * 1000)
        if name in ("record_confirmation", "commit_deal", "undo_entry"):
            scheduling = None      # blocking tools take no scheduling
        self.doc.action(n, tool=name, status=status, latency_ms=ms, summary=self._summary(name, args, result))
        self.note("result", f"{name} {ms}ms {scheduling} {result}")
        self._sync()
        if call_id in self.cancelled_calls or not await self.live.respond(call_id, name, result, scheduling):
            if name == "request_approval" and not self.closed:    # a cancelled held response is delivered as a note instead
                await self.live.say(f"[The owner's decision on version {args.get('deal_version')}: {result.get('decision')}. {result.get('next_step', '')}]")
        # The words people said are not kept: source_utterance is dropped before logging.
        safe = {k: v for k, v in args.items() if k not in ("source_utterance", "due_text")}
        try:
            await store.log_tool(infra.pool, self.id, self.deal_id, self.m.version, name, safe, result, ms)
        except Exception as e:
            log.warning("tool log failed: %s", e)

    @staticmethod
    def _summary(name, args, result=None):
        if result and result.get("refused"):
            return str(result.get("message", ""))[:120]
        if name in ("record_opt_in", "record_confirmation"):
            return f"{args.get('party')}: {args.get('answer')}"
        if name == "propose_deal" and result:
            return f"v{result.get('deal_version')} {result.get('summary', '')}"
        if name == "request_approval" and result:
            return str(result.get("decision"))
        return ""

    def _sync(self):
        """Mirror the machine to the screens."""
        m, t = self.m, self.m.terms
        self.doc.update(
            state=m.state.value, opt_in={p: bool(m.opt_ins.get(p)) for p in ("seller", "buyer")},
            confirmed={p: p in m.confirmations for p in ("seller", "buyer")},
            checks={k: c.ok for k, c in m.checks.items()}, approval="pending" if m.state == S.NEEDS_APPROVAL and self.approval_future else m.approval,
            deal={"deal_id": self.deal_id, "version": m.version, "item": t.item_name, "quantity": float(t.quantity) if t.quantity else None,
                  "unit": t.unit, "rate_paise": t.rate_paise, "due_date": t.due_date.isoformat() if t.due_date else None,
                  "total_paise": self._total(), "low_confidence": sorted(m.low_confidence), "missing": t.missing})

    def _total(self):
        t = self.m.terms
        return total_paise(t.quantity, t.rate_paise) if t.quantity is not None and t.rate_paise is not None else None

    def _exception(self, kind, **kw):
        self.exceptions.append(kind)
        infra.publish("deal.exception", session_id=self.id, deal_id=self.deal_id, kind=kind, **kw)

    async def _t_record_opt_in(self, party, answer):
        if party in self.m.opt_ins and self.m.opt_ins[party] == (answer == "yes"):
            return {"opt_in": self.m.opt_ins, "already": True}, "SILENT"
        self._order(party, self.m.opt_ins)
        if self.m.state == S.OPT_IN:
            _, self.voice[party], q = self._attribute(party)
            q.used_by = party
        self.m.opt_in(party, answer == "yes")
        await store.audit(infra.pool, f"party:{party}", "opt_in", self.id, {"answer": answer})
        o = getattr(self, "buyer" if party == "seller" else "seller")
        nxt = {S.ABANDONED: "Say goodbye and stop.", S.LISTENING: "Both agreed. Stay silent and listen."}.get(
            self.m.state, f"Now say to {o['name']}, then stop and wait: \"{spoken.opening(o['language'], o['name'])}\"")
        return {"opt_in": dict(self.m.opt_ins), "state": self.m.state.value, "next_step": nxt}, ("WHEN_IDLE" if self.m.state != S.LISTENING else "SILENT")

    async def _t_propose_deal(self, source_utterance="", item=None, quantity=None, unit=None, rate_per_unit_inr=None, due_text=None,
                              low_confidence_fields=(), offered_by=None, accepted_by="nobody"):
        m, issues, low = self.m, [], set(low_confidence_fields or ())
        found = rules.match_item(item, self.items) if item else None
        if item and not found:
            issues.append(f"unknown item '{item}'; the seller sells {', '.join(i['name'] for i in self.items)}")
        try:
            qty = Decimal(str(quantity)) if quantity is not None else None
            rate = to_paise(rate_per_unit_inr) if rate_per_unit_inr is not None else None
        except (InvalidOperation, ValueError):
            raise Rejected("bad_number", "quantity and rate must be numbers")
        # Live input transcription drops whole utterances at times; what the model quotes is the other record of what was said.
        if source_utterance:
            self.quoted.append(source_utterance[:300])
        # In loud surroundings every number is suspect, however sure the model is.
        if (noise := max(c.floor for c in self.ch.values())) > cfg.noisy_rms:
            heard = {k for k, v in (("quantity", qty), ("rate", rate)) if v is not None}
            if heard - m.low_confidence - low:
                self._exception("unclear_amount", noise=int(noise))
            low |= heard
        u = norm_unit(unit) if unit else None
        if u in AMBIGUOUS_UNITS:
            low.add("unit")
        due = None
        if due_text:
            due = resolve_due(due_text, today_ist())
            if not due:
                issues.append(f"could not tell which day '{due_text}' is; ask for the day or date")
        item_row = found or next((i for i in self.items if i["id"] == m.terms.item_id), None)
        if qty is not None and not u and not m.terms.unit and item_row:
            u = item_row["unit"]
        eff_unit = u or m.terms.unit
        if eff_unit and item_row and to_base(1, eff_unit, item_row["unit"]) is None:
            issues.append(f"{item_row['name']} is not sold by the {eff_unit}; ask for the quantity in {item_row['unit']}")
            u = None
        new = Terms(item_id=found["id"] if found else None, item_name=found["name"] if found else None,
                    quantity=qty, unit=u, rate_paise=rate, due_date=due)
        changed_from = m.state
        fresh = m.propose(new, low)
        if fresh:
            self._new_version_clock()
            self.terms_mark = self.transcript_n
            self.confirm_failures = {"seller": 0, "buyer": 0}
            if changed_from in (S.READ_BACK, S.CONFIRMING):
                self._exception("correction")
            if self.approval_future and not self.approval_future.done():
                self.approval_future.set_result(("superseded", None))
            infra.publish("deal.proposed", session_id=self.id, version=m.version, complete=m.terms.complete)
        self.may_speak_until = time.monotonic() + 20 if issues else self.may_speak_until
        # After a first read-back, a correction goes straight to a new read-back; nobody should have to agree aloud twice before it.
        # An acceptance changes nothing: one that arrives with new terms is an offer or a counter-offer. This does not rest on the
        # model's idea of who is speaking, which one microphone makes unreliable.
        # And a word of acceptance must really have been heard; otherwise the verifier decides once they go quiet.
        self.settled = (accepted_by in ("seller", "buyer") and not fresh and self._acceptance_heard(source_utterance)) or (self.settled and changed_from in (S.READ_BACK, S.CONFIRMING))
        if m.terms.complete:
            await self._save_and_check(fresh)
            if fresh:
                self.spawn(self._verify(m.version))
        out = {"deal_version": m.version, "state": m.state.value, "total_paise": self._total(),
               "total_rupees": rupees(self._total()) if self._total() is not None else None,
               "due_date": m.terms.due_date.strftime("%A %d %B %Y") if m.terms.due_date else None,
               "low_confidence_fields": sorted(m.low_confidence), "missing": m.terms.missing, "issues": issues,
               "summary": self._terms_line(), "next_step": self._next_step()}
        speak = issues or (m.terms.complete and self.settled and (fresh or changed_from in (S.CHECKED, S.PROPOSED, S.NEEDS_APPROVAL, S.APPROVED)))
        return out, ("WHEN_IDLE" if speak else "SILENT")

    def _terms_line(self):
        t = self.m.terms
        return " ".join(x for x in (t.item_name or "", fmt_qty(t.quantity) if t.quantity else "", t.unit or "",
                                    f"@ Rs {rupees(t.rate_paise)}" if t.rate_paise else "",
                                    f"due {t.due_date:%a %d %b}" if t.due_date else "") if x)

    def _next_step(self):
        m = self.m
        if m.state == S.LISTENING:
            return ("Terms incomplete. Stay silent." if not self.settled else
                    f"They agreed but {', '.join(m.terms.missing)} was not said. Ask one short question.")
        if not self.settled and m.state != S.REJECTED:
            return ("Stay completely silent: the other person has not accepted yet. When they do, call propose_deal with accepted_by set.")
        if m.state == S.NEEDS_APPROVAL:
            why = "; ".join(self._failure(c) for c in m.checks.values() if not c.ok)
            return f"Needs the owner: {why}. When the two have settled, call request_approval with deal_version {m.version} and say only that the owner is being asked. Do not read the deal back yet."
        if m.state == S.PROPOSED:
            return "Cannot be recorded as it stands: " + "; ".join(self._failure(c) for c in m.checks.values() if not c.ok)
        if m.state in (S.CHECKED, S.APPROVED):
            return (f"All checks pass. Once the two have settled, read version {m.version} back, one person at a time, in that person's own "
                    f"language. First say to the seller, then stop and wait: \"{self._read_back('seller')}\" After the seller's yes is recorded "
                    f"you are given the words for the buyer.")
        if m.state == S.REJECTED:
            return "The owner refused these terms. Tell both; they may agree different terms."
        return ""

    def _read_back(self, party):
        t, side = self.m.terms, getattr(self, party)
        return spoken.read_back(side["language"], name=side["name"], item=t.item_name, item_names=ITEM_NAMES.get(t.item_name),
                                quantity=t.quantity, unit=t.unit, rate_paise=t.rate_paise, total_paise=self._total(), due=t.due_date,
                                low=self.m.low_confidence)

    def _heard_total(self, party, upto=None) -> bool:
        """Has the agent spoken this version's total since the terms were set and since the other person answered?
        With upto, only turns up to that one: an answer must come after the read-back, not before it."""
        since = max([self.version_at] + [at for p, at in self.confirmed_at.items() if p != party])
        return spoken.mentions_total(" ".join(t.text for t in self.turns if t.ended > since and (upto is None or t.n <= upto)), self._total())

    def _acceptance_heard(self, quoted="") -> bool:
        """In what was transcribed since the latest terms were set, or in the words the model quotes for this acceptance."""
        return spoken.sounds_like_acceptance(quoted) or spoken.sounds_like_acceptance("".join(list(self.transcript)[self.terms_mark - self.transcript_n:] if self.transcript_n > self.terms_mark else []))

    async def _judge(self):
        """They have gone quiet with complete terms: ask the verifier whether they agreed, in case the Live model missed it."""
        v, t = self.m.version, self.m.terms
        got = await agents_client.verify("\n".join(self.transcript) + "\nSecond transcript of the same talk:\n" + "\n".join(self.quoted), {
            "item": t.item_name, "quantity": float(t.quantity), "unit": t.unit, "rate_inr": t.rate_paise / 100,
            "due_date": t.due_date.isoformat(), "today": today_ist().isoformat()})
        self.doc.action(tool="deal_verifier", status="ok", latency_ms=got["ms"], summary="agreed" if got.get("agreed") else "not agreed yet",
                        at=dt.datetime.now(dt.timezone.utc))
        self.note("judge", str(got))
        if v == self.m.version and not self.settled and got.get("agreed") and self.m.state in (S.CHECKED, S.NEEDS_APPROVAL):
            self.settled = True
            await self.live.say(f"[Both have agreed. {self._next_step()}]")

    def _new_version_clock(self):
        self.version_at, self.confirmed_at = time.monotonic(), {}

    @staticmethod
    def _failure(c):
        d = c.detail
        return {"stock": lambda: f"only {fmt_qty(d['available_quantity'])} in stock",
                "credit": lambda: ("the due date is too far away" if d["too_long"] and not d["over_by_paise"] else
                                   f"the buyer would owe Rs {rupees(d['would_reach_paise'])} against a limit of Rs {rupees(d['limit_paise'])}"),
                "duplicate": lambda: "the same deal was recorded minutes ago", "due_date": lambda: "the due date is in the past"}[c.name]()

    async def _save_and_check(self, fresh):
        m, t = self.m, self.m.terms
        item = next(i for i in self.items if i["id"] == t.item_id)
        self.deal_id = self.deal_id or str(uuid.uuid4())
        base = to_base(t.quantity, t.unit, item["unit"])
        if fresh:
            async with infra.pool.acquire() as c:
                await store.upsert_deal(c, self.deal_id, session_id=self.id, seller_business_id=self.seller["id"], buyer_business_id=self.buyer["id"],
                                        item_id=t.item_id, quantity=t.quantity, unit=t.unit, base_quantity=base, rate_paise=t.rate_paise,
                                        total=self._total(), due_date=t.due_date, version=m.version, state=m.state.value, mode=self.mode,
                                        low_confidence=sorted(m.low_confidence))
        if m.state in (S.PROPOSED, S.CHECKED, S.NEEDS_APPROVAL):
            before = m.state
            m.record_checks(m.version, await self._checks())
            if before == S.PROPOSED and fresh:
                for c in m.checks.values():
                    if not c.ok:
                        self._exception({"credit": "over_limit", "stock": "no_stock", "duplicate": "duplicate", "due_date": "bad_date"}[c.name])

    async def _checks(self):
        t = self.m.terms
        item = next(i for i in self.items if i["id"] == t.item_id)
        async with infra.pool.acquire() as c:
            return await store.run_checks(c, seller_business_id=self.seller["id"], buyer_business_id=self.buyer["id"], buyer_party_id=self.buyer_party_id,
                                          item_id=t.item_id, base_quantity=to_base(t.quantity, t.unit, item["unit"]), total=self._total(),
                                          due_date=t.due_date, quantity=t.quantity, rate_paise=t.rate_paise, deal_id=self.deal_id)

    async def _check(self, name, version):
        if version != self.m.version:
            raise Rejected("stale_version", f"current version is {self.m.version}")
        if not self.m.terms.complete:
            raise Rejected("incomplete", "missing " + ", ".join(self.m.terms.missing))
        c = next(c for c in await self._checks() if c.name == name)
        return {"ok": c.ok, **c.detail, "next_step": self._next_step()}, ("SILENT" if c.ok else "WHEN_IDLE")

    async def _t_check_stock(self, deal_version):
        return await self._check("stock", int(deal_version))

    async def _t_check_credit_limit(self, deal_version):
        return await self._check("credit", int(deal_version))

    async def _t_find_duplicate(self, deal_version):
        return await self._check("duplicate", int(deal_version))

    async def _verify(self, version):
        """Second opinion on the numbers from the Flash model. Never blocks audio; only ever lowers confidence."""
        said = " ".join(self.transcript)
        if not said.strip():
            return
        t = self.m.terms
        got = await agents_client.verify(said, {"item": t.item_name, "quantity": float(t.quantity), "unit": t.unit, "rate_inr": t.rate_paise / 100,
                                                "due_date": t.due_date.isoformat(), "today": today_ist().isoformat()})
        fields = set(got.get("disagrees", []))
        self.doc.action(tool="deal_verifier", status="ok", latency_ms=got.get("ms", 0), summary="agrees" if not fields else "differs: " + ", ".join(sorted(fields)),
                        at=dt.datetime.now(dt.timezone.utc))
        new = fields - self.m.low_confidence
        if version != self.m.version or not new or self.m.state not in OPEN:
            return
        self.m.mark_low_confidence(version, new)
        self._exception("unclear_amount", fields=sorted(new))
        self._sync()
        # Context only. If the read-back has not happened it will be digit by digit; if it has, the next words should check.
        await self.live.say(f"[Another listener heard {', '.join(sorted(new))} differently for version {version}. "
                            "When you read that back, say it digit by digit and make sure both agree.]", complete=False)

    # -- approval
    async def _t_request_approval(self, deal_version, reason):
        v = int(deal_version)
        async with self.lock:
            self.m._current(v)
            if self.m.state in (S.APPROVED, S.REJECTED):
                return {"decision": self.m.approval, "next_step": self._next_step()}, "WHEN_IDLE"
            self.m._need(S.NEEDS_APPROVAL)
            if self.approval_future and not self.approval_future.done():
                return {"decision": "pending", "next_step": "Already asked. Wait for the owner."}, "SILENT"
            aid = await store.request_approval(infra.pool, self.deal_id, v, reason[:300])
            self.asked_for = v
            fut = self.approval_future = asyncio.get_running_loop().create_future()
            self._sync()
        await self._send_approval(aid, v, reason)
        try:
            decision, note = await asyncio.wait_for(asyncio.shield(fut), cfg.approval_timeout_s)
        except asyncio.TimeoutError:
            decision, note = "timeout", None
            fut.cancel()
            await infra.pool.execute("update approvals set decision='timeout',decided_at=now() where id=$1 and decision is null", aid)
        self.approval_future = None
        infra.publish("approval.decided", session_id=self.id, deal_id=self.deal_id, decision=decision)
        self._approval_doc(aid, status=decision)
        nxt = {"timeout": "The owner did not answer. Tell both; nothing is recorded. They may ask again or change the terms.",
               "superseded": "The terms changed; that request no longer applies. Stay silent and follow the latest propose_deal result."}.get(decision) or self._next_step()
        self._sync()
        return {"decision": decision, "note": note, "deal_version": v, "next_step": nxt}, ("SILENT" if decision == "superseded" else "WHEN_IDLE")

    async def _approval_by_server(self, v):
        """The model should have called request_approval and did not; the owner is asked anyway."""
        n = self.doc.action(tool="request_approval", status="running", latency_ms=0, summary="asked by the gateway", at=dt.datetime.now(dt.timezone.utc))
        t0 = time.monotonic()
        self.spawn(self.live.say("[The owner is being asked to approve this deal. Tell both, one short sentence each in their own language, then wait.]"))
        try:
            r, _ = await self._t_request_approval(v, "policy")
        except Rejected:
            return
        self.doc.action(n, status="ok", latency_ms=int((time.monotonic() - t0) * 1000), summary=r["decision"])
        if r["decision"] != "superseded":
            await self.live.say(f"[The owner's decision on version {v}: {r['decision']}. {r['next_step']}]")

    async def _send_approval(self, aid, v, reason):
        t, c = self.m.terms, self.m.checks.get("credit")
        d = c.detail if c else {}
        facts = {"party": self.buyer["name"], "item": t.item_name, "quantity": float(t.quantity), "unit": t.unit, "total_paise": self._total(),
                 "outstanding_paise": d.get("outstanding_paise"), "limit_paise": d.get("limit_paise"), "would_reach_paise": d.get("would_reach_paise"),
                 "problems": [self._failure(x) for x in self.m.checks.values() if not x.ok]}
        self._approval_doc(aid, id=aid, session_id=self.id, deal_id=self.deal_id, deal_version=v, reason="; ".join(facts["problems"]), summary="",
                           status="pending", at=dt.datetime.now(dt.timezone.utc), **{k: facts[k] for k in facts if k != "problems"})
        owners = [str(r["user_id"]) for r in await infra.pool.fetch("select user_id from memberships where business_id=$1 and role='owner'", self.seller["id"])]
        lang = await infra.pool.fetchval("select language from users where id=$1", owners[0]) if owners else "en"
        body = receipts.text("approval", lang, other=self.buyer["name"], reach=facts["would_reach_paise"] or 0, limit=facts["limit_paise"] or 0)
        self.spawn(infra.push(owners, "Vaakku", body, {"type": "approval", "approval_id": aid, "session_id": self.id}, urgent=True))
        infra.publish("approval.requested", session_id=self.id, deal_id=self.deal_id, approval_id=aid)

        async def compose():   # the approver agent adds history and a plain explanation; the request does not wait for it
            s = await agents_client.compose_approval({**facts, "business_id": self.seller["id"], "buyer_party_id": self.buyer_party_id, "language": lang})
            if s:
                await infra.pool.execute("update approvals set summary=$2 where id=$1", aid, s)
                self._approval_doc(aid, summary=s)
        self.spawn(compose())

    def _approval_doc(self, aid, **kw):
        async def go():
            await infra.firestore().collection("businesses").document(self.seller["id"]).collection("approvals").document(aid).set(kw, merge=True)
        self.spawn(go())

    async def approval_decided(self, version, approved, note):
        """Called by the REST endpoint after the owner's row is written."""
        async with self.lock:
            if version != self.m.version or self.m.state != S.NEEDS_APPROVAL:
                return False
            self.m.decide(version, approved)
            self._sync()
        f = self.approval_future
        if f and not f.done():
            f.set_result(("approved" if approved else "rejected", note))
        else:   # decided after the timeout
            await self.live.say(f"[The owner has now {'approved' if approved else 'rejected'} version {version}. {self._next_step()}]")
        return True

    # -- confirmation
    def _order(self, party, done):
        """One microphone: the seller is always asked first, so the first answer can only be the seller's, whatever the model called it."""
        if self.mode == "counter" and party == "buyer" and "seller" not in done:
            raise Rejected("seller_first", "the seller is asked first. If this was the seller's answer, record it as the seller's; otherwise ask the seller.")

    def _attribute(self, party):
        """R4. Returns (method, clip). Raises Rejected when this party cannot be shown to have answered the question."""
        now = time.monotonic()
        ch = self.ch["room" if self.mode == "counter" else party]
        segs = [s for s in ch.all_segments() if s[1] > now - 10]
        if not segs:
            raise Rejected("not_heard", f"no answer was heard from the {party}; ask again")
        start, end = segs[-1]
        # The question is the last agent turn that began before this answer. A reply already being generated is not it.
        asked = [t for t in self.turns if t.start < max(start, end - 6)]
        if not asked:
            raise Rejected("not_asked", f"ask the {party} first, then wait for the answer")
        q = asked[-1]
        if self.mode == "counter" and q.used_by not in (None, party):
            raise Rejected("one_answer_each", f"that answer was the {q.used_by}'s; ask the {party} by name and wait for their own answer")
        since = max(min(q.ended, start) - 0.3, now - 10)
        return ("voice_directed" if self.mode == "counter" else "voice_channel"), ch.cut(since, now), q

    async def _t_record_confirmation(self, party, deal_version, answer):
        v = int(deal_version)
        self.m._current(v)
        self.m._need(S.READ_BACK, S.CONFIRMING)
        if party in self.m.confirmations and answer == "yes":
            return self._conf_result(), None
        if answer == "yes":
            self._order(party, self.m.confirmations)
        if not self._heard_total(party):
            raise Rejected("not_read_back", f"the {party} has not heard version {v}. Say to them, then stop and wait: \"{self._read_back(party)}\"")
        try:
            method, clip, q = self._attribute(party)
            if not self._heard_total(party, q.n):
                raise Rejected("answer_before_read_back", f"the {party} has not answered since hearing the terms. Say, then stop and wait: "
                                                          f"\"{self._read_back(party)}\"")
        except Rejected:
            self.confirm_failures[party] += 1
            if self.confirm_failures[party] >= 2:
                self.doc.update(tap_fallback={party: True})
                await self._json({"type": "tap_fallback", "party": party})
            raise
        res = await self._confirm(party, v, answer == "yes", method, clip)
        q.used_by = party
        return res, None

    async def _confirm(self, party, v, yes, method, clip):
        uri = await infra.save_clip(self.id, party, v, audio.wav(clip))
        self.m.confirm(party, v, yes, method, uri)
        if yes and method != "tap":
            # The row that commit_deal needs is written only if an independent model hears this person agreeing in the clip.
            self.judging[party] = self.spawn(self._judge_clip(party, v, method, uri, clip))
        else:
            await store.add_confirmation(infra.pool, self.deal_id, v, party, "yes" if yes else "no", method, uri, getattr(self, party)["language"])
        if not yes:
            self._exception("one_side_no")
            self._new_version_clock()
            await self._save_and_check(True)
            return {"recorded": "no", "deal_version": self.m.version, "confirmations": [], "ready_to_commit": False,
                    "next_step": f"The {party} said no. Ask what should change. When they agree again, read version {self.m.version} "
                                 "or the new terms back and ask both again."}
        self.confirmed_at[party] = time.monotonic()
        return self._conf_result()

    async def _judge_clip(self, party, v, method, uri, clip):
        side, other = getattr(self, party), self.buyer if party == "seller" else self.seller
        n = self.doc.action(tool="clip_judge", status="running", latency_ms=0, summary=party, at=dt.datetime.now(dt.timezone.utc))
        for _ in range(2):
            got = await clip_judge.judge(clip, self.voice.get("seller", b""), self.voice.get("buyer", b""), party, side["language"], other["language"])
            if got["reason"] != "unavailable":
                break
        self.doc.action(n, status="ok" if got["ok"] else "refused", latency_ms=got["ms"], summary=f"{party}: {got['reason']}")
        self.note("clip_judge", f"{party} {got}")
        if got["ok"]:
            if v == self.m.version and party in self.m.confirmations:
                await store.add_confirmation(infra.pool, self.deal_id, v, party, "yes", method, uri, side["language"])
            return True
        self._exception("yes_refused", party=party, reason=got["reason"])
        await store.audit(infra.pool, "clip_judge", "confirmation.refused", str(self.deal_id), {"party": party, "version": v, "reason": got["reason"], "clip": uri})
        if v == self.m.version and party in self.m.confirmations:
            self.m.withdraw(party, v)
            self.confirmed_at.pop(party, None)
            self.confirm_failures[party] += 1
            if self.confirm_failures[party] >= 2:
                self.doc.update(tap_fallback={party: True})
                await self._json({"type": "tap_fallback", "party": party})
            self._sync()
            await self.live.say(f"[That was not heard as the {party}'s own clear yes. Say to the {party}, in their language, then stop and wait: "
                                f"\"{self._read_back(party)}\"]")
        return False

    def _conf_result(self):
        ready = self.m.ready_to_commit
        left = [p for p in ("seller", "buyer") if p not in self.m.confirmations]
        return {"confirmations": sorted(self.m.confirmations), "ready_to_commit": ready, "deal_version": self.m.version,
                "next_step": f"Call commit_deal with deal_version {self.m.version}." if ready else f"Now say to the {left[0]}, then stop and wait: \"{self._read_back(left[0])}\""}

    async def tap_confirm(self, role, party, version, answer):
        """Screen fallback, offered only after voice failed twice for this party."""
        if self.mode != "counter" and party != ("buyer" if role == "guest" else role):
            return
        if self.confirm_failures.get(party, 0) < 2:
            return
        async with self.lock:
            try:
                self.m._current(int(version))
                ch = self.ch["room" if self.mode == "counter" else party]
                now = time.monotonic()
                res = await self._confirm(party, int(version), answer == "yes", "tap", ch.cut(now - 5, now) or b"\0" * audio.FRAME)
            except Rejected as e:
                await self._json({"type": "error", "code": e.code, "message": e.message}, [role])
                return
            self.tap_used = True
            self._sync()
        await self.live.say(f"[The {party} tapped {answer} on the screen for version {version}. {res['next_step']}]")

    async def tap_change(self, role):
        if self.m.state in OPEN and self.live:
            await self.live.say(f"[The {role if role != 'counter' else 'person at the counter'} pressed 'Change something'. "
                                "Stop and ask, in one short question, what should change.]")

    # -- commit, receipts, undo
    async def _t_commit_deal(self, deal_version):
        v = int(deal_version)
        if self.m.state == S.COMMITTED and v == self.m.version:
            return {"committed": True, "already": True, "deal_id": self.deal_id, "receipt": self._receipts()}, None
        self.m.ensure_can_commit(v)
        await asyncio.gather(*(t for t in self.judging.values() if not t.done()), return_exceptions=True)
        self.m.ensure_can_commit(v)     # a yes may just have been withdrawn
        try:
            r = await store.commit_deal(infra.pool, self.deal_id, v)
        except store.CommitRefused as e:
            if e.checks:
                self.m.commit_refused(v, e.checks)
                self._new_version_clock()
                await self._save_and_check(True)
            self._exception("commit_refused", reason=e.reason)
            return {"refused": True, "committed": False, "code": e.reason,
                    "message": "; ".join(self._failure(c) for c in e.checks if not c.ok) or e.reason,
                    "deal_version": self.m.version, "next_step": self._next_step()}, None
        self.m.committed(v)
        self.closed_at_commit = time.monotonic()
        rec = self._receipts()
        self.doc.update(receipts=rec)
        await self._publish_committed()
        return {**r, "receipt": rec, "next_step": "Say both, in this order: " + " ".join(
            f"To the {p}: \"{spoken.recorded(getattr(self, p)['language'], total_paise=self._total(), due=self.m.terms.due_date)}\""
            for p in ("seller", "buyer"))}, None

    async def _publish_committed(self):
        infra.publish("deal.committed", session_id=self.id, deal_id=self.deal_id, version=self.m.version, total_paise=self._total(), mode=self.mode,
                      due_date=self.m.terms.due_date.isoformat(), seller_business_id=self.seller["id"], buyer_business_id=self.buyer["id"],
                      no_typing=not self.tap_used, languages=f"{self.seller['language']}-{self.buyer['language']}",
                      cost_micro_usd=self.cost_micro_usd(), approved=self.m.approval == "approved")

    def _receipts(self):
        t = self.m.terms
        kw = dict(total_paise=self._total(), item=t.item_name, item_names=ITEM_NAMES.get(t.item_name), quantity=t.quantity, unit=t.unit,
                  rate_paise=t.rate_paise, due=t.due_date)
        return {"seller": receipts.text("receipt", self.seller["language"], other=self.buyer["name"], **kw),
                "buyer": receipts.text("receipt", self.buyer["language"], other=self.seller["name"], **kw)}

    async def _t_send_receipts(self, deal_id):
        if self.m.state != S.COMMITTED:
            raise Rejected("wrong_state", "nothing is recorded yet")
        return {"seller": "queued", "buyer": "queued"}, "SILENT"   # the worker sends them from deal.committed, exactly once

    async def _t_undo_entry(self, deal_id="", reason=""):
        self.m._need(S.COMMITTED)
        if not any(c.speech_between(time.monotonic() - 12, time.monotonic()) for c in self.ch.values()):
            raise Rejected("not_heard", "nobody asked for that")
        r = await store.undo(infra.pool, self.deal_id, f"voice:{self.id}", reason[:200])
        self.mark_reversed()
        return {**r, "next_step": "Tell both people it was reversed."}, None

    def mark_reversed(self):
        if self.m.state == S.COMMITTED:
            self.m.reversed()
        self._exception("undo")
        infra.publish("deal.reversed", session_id=self.id, deal_id=self.deal_id, total_paise=self._total(),
                      seller_business_id=self.seller["id"], buyer_business_id=self.buyer["id"])
        self._sync()

    # -- development only
    async def inject(self, party, text):
        if not cfg.dev:
            raise RuntimeError("dev only")
        self.ch["room" if self.mode == "counter" else party].note_synthetic_speech(time.monotonic())
        self.transcript.append(text)
        await self.live.say(text)
