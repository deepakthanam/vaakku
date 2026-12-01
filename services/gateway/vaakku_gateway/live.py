"""Live API sessions: the deal agent and the translation legs. Owns reconnection and resumption."""
import asyncio
import logging

from google.genai import types as t

from .config import cfg, genai_client
from .tooldefs import DECLARATIONS

log = logging.getLogger("vaakku.live")
_clients = {}


def client(location):
    if location not in _clients:
        _clients[location] = genai_client(location)
    return _clients[location]


def _push(q: asyncio.Queue, pcm: bytes):
    """Drop the oldest frame rather than build up delay."""
    if q.full():
        q.get_nowait()
    q.put_nowait(pcm)


class LiveAgent:
    """Callbacks on the handler: on_ready(resumed) on_audio(pcm) on_interrupted() on_turn_complete() on_tool_calls(calls)
    on_tool_cancel(ids) on_transcript(kind, text) on_usage(usage) on_live_failed(reason)."""

    def __init__(self, instruction: str, vocabulary: list[str], handler):
        self.instruction, self.vocabulary, self.h = instruction, vocabulary, handler
        self.session, self.handle, self.closed = None, None, False
        self.ready = asyncio.Event()
        self.q: asyncio.Queue = asyncio.Queue(maxsize=100)
        self.tasks: list[asyncio.Task] = []

    def config(self):
        return t.LiveConnectConfig(
            response_modalities=["AUDIO"], system_instruction=self.instruction,
            tools=[t.Tool(function_declarations=DECLARATIONS)],
            speech_config=t.SpeechConfig(voice_config=t.VoiceConfig(prebuilt_voice_config=t.PrebuiltVoiceConfig(voice_name=cfg.voice))),
            input_audio_transcription=t.AudioTranscriptionConfig(custom_vocabulary=self.vocabulary[:100] or None),
            output_audio_transcription=t.AudioTranscriptionConfig(),
            context_window_compression=t.ContextWindowCompressionConfig(sliding_window=t.SlidingWindow()),
            session_resumption=t.SessionResumptionConfig(handle=self.handle),
            realtime_input_config=t.RealtimeInputConfig(automatic_activity_detection=t.AutomaticActivityDetection(
                start_of_speech_sensitivity=t.StartSensitivity[f"START_SENSITIVITY_{cfg.vad_start}"],
                end_of_speech_sensitivity=t.EndSensitivity[f"END_SENSITIVITY_{cfg.vad_end}"],
                prefix_padding_ms=cfg.vad_prefix_ms, silence_duration_ms=cfg.vad_silence_ms)))

    async def start(self):
        self.tasks = [asyncio.create_task(self._run()), asyncio.create_task(self._pump())]
        await asyncio.wait_for(self.ready.wait(), 40)

    async def _run(self):
        failures, resumed = 0, False
        while not self.closed:
            try:
                async with client(cfg.live_location).aio.live.connect(model=cfg.live_model, config=self.config()) as s:
                    self.session = s
                    self.ready.set()
                    await self.h.on_ready(resumed)
                    failures, resumed = 0, True
                    await self._receive(s)
            except asyncio.CancelledError:
                raise
            except Exception as e:
                failures += 1
                log.warning("live session ended: %s %s", type(e).__name__, str(e)[:300])
                if failures > 5:
                    await self.h.on_live_failed(str(e)[:200])
                    return
            self.session = None
            self.ready.clear()
            if not self.closed:
                await asyncio.sleep(min(0.2 * 2 ** failures, 3))

    async def _receive(self, s):
        while not self.closed:
            got = False
            async for m in s.receive():  # one pass per model turn
                got = True
                if (u := m.session_resumption_update) and u.resumable and u.new_handle:
                    self.handle = u.new_handle
                sc = m.server_content
                if sc and sc.interrupted:
                    await self.h.on_interrupted()
                if sc and sc.input_transcription and sc.input_transcription.text:
                    await self.h.on_transcript("in", sc.input_transcription.text)
                if sc and sc.output_transcription and sc.output_transcription.text:
                    await self.h.on_transcript("out", sc.output_transcription.text)
                if sc and sc.model_turn:
                    for p in sc.model_turn.parts or []:
                        if p.inline_data and p.inline_data.data:
                            await self.h.on_audio(p.inline_data.data)
                if m.tool_call:
                    await self.h.on_tool_calls(m.tool_call.function_calls or [])
                if m.tool_call_cancellation:
                    await self.h.on_tool_cancel(m.tool_call_cancellation.ids or [])
                if m.usage_metadata:
                    await self.h.on_usage(m.usage_metadata)
                if sc and sc.turn_complete:
                    await self.h.on_turn_complete()
                if m.go_away:
                    log.info("go_away %s; reconnecting with the resumption handle", m.go_away.time_left)
                    return
            if not got:
                return

    async def _pump(self):
        while not self.closed:
            pcm = await self.q.get()
            if self.session:
                try:
                    await self.session.send_realtime_input(audio=t.Blob(data=pcm, mime_type="audio/pcm;rate=16000"))
                except Exception as e:
                    log.debug("audio send failed: %s", e)

    def feed(self, pcm: bytes):
        _push(self.q, pcm)

    async def say(self, text: str, complete=True):
        """A note to the model as a user turn; complete=True interrupts whatever is being generated."""
        await asyncio.wait_for(self.ready.wait(), 10)
        await self.session.send_client_content(turns=t.Content(role="user", parts=[t.Part(text=text)]), turn_complete=complete)

    async def respond(self, call_id, name, result, scheduling=None) -> bool:
        if not self.session:
            return False
        r = t.FunctionResponse(id=call_id, name=name, response=result,
                               scheduling=t.FunctionResponseScheduling[scheduling] if scheduling else None)
        try:
            await self.session.send_tool_response(function_responses=[r])
            return True
        except Exception as e:
            log.warning("tool response %s failed: %s", name, e)
            return False

    async def close(self):
        self.closed = True
        for x in self.tasks:
            x.cancel()
        await asyncio.gather(*self.tasks, return_exceptions=True)
        self.session = None


class TranslateLeg:
    """One direction of interpretation. No tools, no instruction: the model only translates."""

    def __init__(self, target: str, on_audio, on_caption):
        self.target, self.on_audio, self.on_caption = target, on_audio, on_caption
        self.q: asyncio.Queue = asyncio.Queue(maxsize=50)
        self.closed, self.session, self.tasks = False, None, []
        self.in_s = self.out_s = 0.0

    async def start(self):
        self.tasks = [asyncio.create_task(self._run()), asyncio.create_task(self._pump())]

    async def _run(self):
        c = t.LiveConnectConfig(response_modalities=["AUDIO"], output_audio_transcription=t.AudioTranscriptionConfig(),
                                translation_config=t.TranslationConfig(target_language_code=self.target, echo_target_language=True))
        fails = 0
        while not self.closed and fails < 8:
            try:
                async with client(cfg.translate_location).aio.live.connect(model=cfg.translate_model, config=c) as s:
                    self.session, fails = s, 0
                    while not self.closed:
                        got = away = False
                        async for m in s.receive():
                            got = True
                            sc = m.server_content
                            if sc and sc.model_turn:
                                for p in sc.model_turn.parts or []:
                                    if p.inline_data and p.inline_data.data:
                                        self.out_s += len(p.inline_data.data) / 48000
                                        await self.on_audio(p.inline_data.data)
                            if sc and sc.output_transcription and sc.output_transcription.text:
                                await self.on_caption(sc.output_transcription.text)
                            if m.go_away:
                                away = True
                                break
                        if away or not got:
                            break
            except asyncio.CancelledError:
                raise
            except Exception as e:
                fails += 1
                log.warning("translate leg %s: %s", self.target, str(e)[:200])
            self.session = None
            await asyncio.sleep(0.5 * max(1, fails))

    async def _pump(self):
        while not self.closed:
            pcm = await self.q.get()
            if self.session:
                try:
                    await self.session.send_realtime_input(audio=t.Blob(data=pcm, mime_type="audio/pcm;rate=16000"))
                    self.in_s += len(pcm) / 32000
                except Exception as e:
                    log.debug("translate send failed: %s", e)

    def feed(self, pcm):
        _push(self.q, pcm)

    async def close(self):
        self.closed = True
        for x in self.tasks:
            x.cancel()
        await asyncio.gather(*self.tasks, return_exceptions=True)
