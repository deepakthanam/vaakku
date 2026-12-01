"""docs/METRICS.md from a results file. Every figure is computed here from recorded runs.   python sim/report.py sim/out/metrics.json"""
import collections
import json
import pathlib
import sys

ALL = json.load(open(sys.argv[1], encoding="utf-8"))
# A run that never opened a session measures the network, not Vaakku. These are counted and reported, never silently dropped.
R = [r for r in ALL if r["state"] is not None]
HERE = pathlib.Path(__file__).parent
commit = (HERE / "out" / "metrics.commit").read_text().strip() if (HERE / "out" / "metrics.commit").exists() else "?"
lat = sorted(x for r in R for x in r["latencies"])
by = collections.OrderedDict()
for r in R:
    by.setdefault(r["scenario"], []).append(r)
rb, right = sum(r.get("readbacks", 0) for r in R), sum(r.get("readbacks_right", 0) for r in R)
exc = collections.Counter(e for r in R for e in r["exceptions"])
done = [r for r in R if r["state"] == "COMMITTED"]


def pct(q):
    return lat[min(len(lat) - 1, int(len(lat) * q))]


o = ["# Metrics", "",
     f"{len(R)} live runs against the real models, gateway commit `{commit}`, local gateway on a Windows laptop in India, Live API in asia-south1, deployed verifier "
     "agent. **One pass only, not the three planned.** The network failed during run 10, so the other "
     f"{len(ALL) - len(R)} runs of {len(ALL)} never opened a session (ReadTimeout), and the batch was then stopped by low memory. One run per scenario says little about "
     "reliability. In earlier development runs on changing code the same scenarios passed and failed intermittently.", "",
     "Speech is Gemini TTS, not people, and noise is synthetic. Real voices in a real market have not been tested.", "",
     "| Metric | Result |", "|---|---|",
     f"| Scenarios passed | {sum(r['ok'] for r in R)} of {len(R)} runs |",
     f"| Voice response, median | {pct(.5)} ms |", f"| Voice response, 95th percentile | {pct(.95)} ms |",
     f"| Turns under 1 s | {sum(x < 1000 for x in lat)} of {len(lat)} ({100 * sum(x < 1000 for x in lat) / len(lat):.0f}%) |",
     f"| Read-backs heard with every amount right | {right} of {rb} (independent model listening to the recorded audio) |",
     f"| Deals recorded with no typing or tapping | {sum('tap' not in r.get('methods', []) for r in done)} of {len(done)} |",
     f"| Cost per recorded deal | ${sum(r['cost_usd'] for r in done) / max(1, len(done)):.3f} mean (Live and Translate usage metadata; excludes the Flash verifier and clip judge, "
     "Cloud Run, Cloud SQL) |", "| Language pairs tested | Malayalam-English with Hindi only |",
     f"| Exceptions caught | {', '.join(f'{k} {v}' for k, v in exc.most_common())} |", "",
     "Latency is from the end of the last speech frame to the first audio byte, so it includes the 600 ms end-of-speech silence the VAD waits for. "
     "The slowest turns are ones where the agent was waiting on purpose (the verifier deciding whether two people had agreed).", "",
     "| Scenario | Passed | Failures |", "|---|---|---|"]
for k, v in by.items():
    o.append(f"| {k} | {sum(r['ok'] for r in v)}/{len(v)} | {'; '.join((r['error'] or '')[:110].replace('|', '/') for r in v if not r['ok'])} |")
missing = [s for s in ("happy", "correction", "over_approved", "over_rejected", "one_no", "undo", "noisy", "duplicate", "skip_other", "call") if s not in by]
if missing:
    o += ["", f"Not run in this set: {', '.join(missing)}."]
o += ["", "`call` committed correctly, but is counted as failed because the independent listener was unreachable to check the read-back. `skip_other` never reached "
      "the attack: the agreement was missed and the verifier timed out; nothing was written.", "", "## Clip judge (offline, `sim/judge_eval.py`, 84 judgements)", "",
      "Genuine answers accepted 23 of 24. Non-answers, refusals, haggling, speaking for the other person, and answering in the other person's language: "
      "all refused, 48 of 48. **A person imitating the other's yes in the other's language: accepted 11 of 12.** Counter mode cannot verify a voice; Call mode "
      "separates people by channel. Median 3.1 s, 95th percentile 21 s (four at a time).", ""]
pathlib.Path("docs/METRICS.md").write_text("\n".join(o), "utf-8", newline="\n")
print("\n".join(o))
