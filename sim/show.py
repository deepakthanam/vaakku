"""Print a results file: the timeline of each run, then what the independent ear heard."""
import json
import sys

width = int(sys.argv[2]) if len(sys.argv) > 2 else 200
for r in json.load(open(sys.argv[1], encoding="utf-8")):
    print("###", r["scenario"], "ok" if r["ok"] else r["error"], "| lat", r["latencies"], "| $", r["cost_usd"])
    for t, k, d in r["timeline"]:
        print("  ", t, k, str(d)[:width])
    for u in r.get("ear", []):
        print("   EAR", u["language"], u["kind"], u.get("quantity"), u.get("rate"), u.get("total"), u["text"][:90])
