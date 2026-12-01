"""First-draft voices for every line in scenarios.json, via Gemini TTS. Existing files are kept, so real recordings
dropped in with the same names are used instead. Words only: the TTS model speaks style instructions aloud."""
import asyncio
import json
import pathlib
import sys

import numpy as np

HERE = pathlib.Path(__file__).parent
sys.path.insert(0, str(HERE.parent / "services" / "gateway"))
from google.genai import types as t  # noqa: E402
from vaakku_gateway.audio import wav  # noqa: E402
from vaakku_gateway.config import cfg, genai_client  # noqa: E402
import os  # noqa: E402

VOICE = {"seller": "Charon", "buyer": "Puck"}


def to16k(raw: bytes) -> bytes:
    x = np.frombuffer(raw, "<i2").astype(np.float64)
    n = np.arange(-48, 49)
    h = np.sinc(2 * 7200 / 24000 * n) * np.hamming(len(n))      # low-pass below 8 kHz before dropping samples
    y = np.convolve(x, h / h.sum(), "same")
    out = np.interp(np.arange(0, len(y), 1.5), np.arange(len(y)), y)
    return np.clip(out, -32768, 32767).astype("<i2").tobytes()


async def main():
    lines = json.loads((HERE / "lines.json").read_text("utf-8"))
    c = genai_client(cfg.text_location)
    sem = asyncio.Semaphore(3)

    async def one(name, d):
        p = HERE / "fixtures" / f"{name}.wav"
        if p.exists():
            return
        async with sem:
            for attempt in range(4):
                try:
                    r = await c.aio.models.generate_content(
                        model=os.environ.get("TTS_MODEL", "gemini-3.8-flash-tts"), contents=d["text"],
                        config=t.GenerateContentConfig(response_modalities=["AUDIO"], speech_config=t.SpeechConfig(
                            voice_config=t.VoiceConfig(prebuilt_voice_config=t.PrebuiltVoiceConfig(voice_name=VOICE[d["who"]])))))
                    raw = r.candidates[0].content.parts[0].inline_data.data
                    p.write_bytes(wav(to16k(raw[44:] if raw[:4] == b"RIFF" else raw)))
                    print("made", p.name, round(p.stat().st_size / 32000, 1), "s")
                    return
                except Exception as e:
                    print(name, "retry", type(e).__name__, str(e)[:120])
                    await asyncio.sleep(3 * (attempt + 1))
    await asyncio.gather(*(one(n, d) for n, d in lines.items()))
    missing = [n for n in lines if not (HERE / "fixtures" / f"{n}.wav").exists()]
    sys.exit(f"missing: {missing}" if missing else 0)


asyncio.run(main())
