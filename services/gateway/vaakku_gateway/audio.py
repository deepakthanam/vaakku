"""Frame-level audio: ring buffer, speech segments, mixing. Times are time.monotonic() seconds."""
import io
import wave
from collections import deque

import numpy as np

IN_RATE, OUT_RATE, FRAME = 16000, 24000, 3200


def rms(pcm: bytes) -> float:
    x = np.frombuffer(pcm, "<i2").astype(np.float32)
    return float(np.sqrt(np.mean(x * x))) if len(x) else 0.0


def mix(a: bytes, b: bytes) -> bytes:
    x = np.frombuffer(a, "<i2").astype(np.int32) + np.frombuffer(b, "<i2").astype(np.int32)
    return np.clip(x, -32768, 32767).astype("<i2").tobytes()


def wav(pcm: bytes, rate: int = IN_RATE) -> bytes:
    b = io.BytesIO()
    with wave.open(b, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(pcm)
    return b.getvalue()


class Channel:
    """One microphone: the last 60 s of audio and the speech segments found in it.

    Works on 20 ms windows against an adaptive noise floor, so steady market noise is not speech.
    """
    HANG, MIN, WIN, KEEP = 0.35, 0.12, 640, 60

    def __init__(self, name: str):
        self.name = name
        self.frames: deque = deque()
        self.segments: deque = deque(maxlen=200)
        self.floor, self.last_speech = 150.0, 0.0
        self._open, self._start, self._rest = False, 0.0, b""

    def push(self, pcm: bytes, t: float):
        """t is the time the frame ended."""
        self.frames.append((t, pcm))
        while self.frames and self.frames[0][0] < t - self.KEEP:
            self.frames.popleft()
        data = self._rest + pcm
        n = len(data) // self.WIN
        for i in range(n):
            self._window(rms(data[i * self.WIN:(i + 1) * self.WIN]), t - (n - 1 - i) * 0.02)
        self._rest = data[n * self.WIN:]

    def _window(self, level: float, t: float):
        loud = level > max(300.0, self.floor * 2.5)
        # Follow quiet quickly, rise slowly: speech must not drag the floor up.
        self.floor += (level - self.floor) * (0.1 if level < self.floor else 0.002 if loud else 0.02)
        if loud:
            if not self._open:
                self._open, self._start = True, t - 0.02
            self.last_speech = t
        elif self._open and t - self.last_speech > self.HANG:
            self._open = False
            if self.last_speech - self._start >= self.MIN:
                self.segments.append((self._start, self.last_speech))

    def all_segments(self):
        s = list(self.segments)
        if self._open and self.last_speech - self._start >= self.MIN:
            s.append((self._start, self.last_speech))
        return s

    def speech_between(self, since: float, until: float) -> float:
        return sum(max(0.0, min(b, until) - max(a, since)) for a, b in self.all_segments())

    def note_synthetic_speech(self, t: float):
        """Development text turns only: stands in for audio so attribution can be exercised."""
        self.segments.append((t - 0.5, t))
        self.last_speech = t
        self.frames.append((t, b"\0" * FRAME))

    def cut(self, since: float, until: float) -> bytes:
        return b"".join(p for t, p in self.frames if since <= t <= until + 0.1)
