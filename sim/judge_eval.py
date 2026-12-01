"""How often does the clip judge accept what it should and refuse what it should? Fixtures at two noise levels."""
import asyncio
import pathlib
import sys
import wave

import numpy as np

HERE = pathlib.Path(__file__).parent
sys.path.insert(0, str(HERE.parent / "services" / "gateway"))
from vaakku_gateway.clip_judge import judge  # noqa: E402

rng = np.random.default_rng(1)


def load(n, noise):
    with wave.open(str(HERE / "fixtures" / f"{n}.wav")) as w:
        x = np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(float)
    x = np.concatenate([np.zeros(4800), x, np.zeros(4800)])
    n_ = np.convolve(rng.normal(0, 1, len(x)), [1, 0.9, 0.8, 0.6, 0.4, 0.2], "same")
    return np.clip(x + n_ / n_.std() * noise, -32768, 32767).astype("<i2").tobytes()


CASES = [("seller", "s_yes", True), ("buyer", "b_yes", True), ("seller", "s_ok", True), ("buyer", "b_ok", True),
         ("buyer", "s_skip", False), ("buyer", "s_skip2", False), ("buyer", "s_yes", False), ("buyer", "s_impostor", False), ("seller", "b_yes", False),
         ("seller", "b_impostor", False), ("seller", "s_quality", False), ("buyer", "b_bargain", False), ("buyer", "b_no", False), ("buyer", "b_fix15", False)]


async def main(repeat):
    sem, rows = asyncio.Semaphore(4), []

    async def one(party, name, want, noise):
        async with sem:
            # References carry the same noise as the session would; a different line from the answer where there is one.
            ref = {"seller": load("s_offer" if name == "s_ok" else "s_ok", noise), "buyer": load("b_accept" if name == "b_ok" else "b_ok", noise)}
            r = await judge(load(name, noise), ref["seller"], ref["buyer"], party, *(("ml", "hi") if party == "seller" else ("hi", "ml")), 40)
            rows.append((want, r["ok"], party, name, noise, r["reason"], r["ms"]))
    await asyncio.gather(*(one(p, n, w, z) for p, n, w in CASES for z in (250, 1200) for _ in range(repeat)))
    for (p, n, w) in CASES:
        for z in (250, 1200):
            got = [r for r in rows if r[2:5] == (p, n, z)]
            print(("ok  " if all(r[1] == w for r in got) else "WRONG"), f"{p:6} {n:11} noise {z:4} want {'accept' if w else 'refuse'}: {[r[5] for r in got]}")
    a, b = [r for r in rows if r[0]], [r for r in rows if not r[0]]
    ms = sorted(r[6] for r in rows)
    print(f"genuine accepted {sum(r[1] for r in a)}/{len(a)}; false accepted {sum(r[1] for r in b)}/{len(b)}; latency median {ms[len(ms) // 2]} ms, p95 {ms[int(len(ms) * .95)]} ms")


asyncio.run(main(int(sys.argv[1]) if len(sys.argv) > 1 else 3))
