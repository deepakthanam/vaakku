"""Do the enforcement tests have teeth? Break one gate at a time and require the suite to fail."""
import os
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).parents[3]
SESSION, STORE = "services/gateway/vaakku_gateway/session.py", "packages/vaakku_core/vaakku_core/store.py"
CORE = "packages/vaakku_core/vaakku_core/state.py"
MUTANTS = [
    ("opt-in attribution", SESSION, "            _, self.voice[party], q = self._attribute(party)\n            q.used_by = party\n", "            pass\n"),
    ("total must be heard", SESSION, "if not self._heard_total(party):", "if False:"),
    ("one answer per person", SESSION, 'q.used_by not in (None, party)', "False"),
    ("other's read-back does not count", SESSION, "+ [at for p, at in self.confirmed_at.items() if p != party]", ""),
    ("answer after read-back", SESSION, "if not self._heard_total(party, q.n):", "if False:"),
    ("answers expire", SESSION, "if s[1] > now - 10]", "]"),
    ("noise marks amounts", SESSION, "            low |= heard\n", ""),
    ("clip verdict ignored", SESSION, 'if got["ok"]:', "if True:"),
    ("commit waits for verdicts", SESSION, "        await asyncio.gather(*(t for t in self.judging.values() if not t.done()), return_exceptions=True)\n", ""),
    ("refused yes is withdrawn", SESSION, "            self.m.withdraw(party, v)\n", ""),
    ("seller first", SESSION, "and party == \"buyer\" and \"seller\" not in done:", "and False:"),
    ("enforced silence", SESSION, "and not self._may_speak():", "and False:"),
    # Removing "not fresh" alone is an equivalent mutant: new terms reset terms_mark, so no acceptance can have been heard since.
    ("acceptance must be heard", SESSION, "and not fresh and self._acceptance_heard(source_utterance)", "and not fresh"),
    ("tap only after failures", SESSION, "if self.confirm_failures.get(party, 0) < 2:", "if False:"),
    ("undo needs speech", SESSION, "        if not any(c.speech_between(", "        if False and any(c.speech_between("),
    ("stale version", CORE, "if version != self.version:", "if False:"),
    ("version clears yeses", CORE, "        self.confirmations.clear()\n", ""),
    ("commit needs both rows", STORE, '!= {"seller", "buyer"}:', "== {1}:"),
    ("commit re-checks", STORE, "if not rules.allowed(checks, approved):", "if False:"),
    ("commit checks version", STORE, 'if d["version"] != version:', "if False:"),
    ("owner only", STORE, "and m.role='owner')", ")"),
]
survived = []
for name, path, a, b in MUTANTS:
    p = ROOT / path
    src = p.read_text("utf-8")
    assert a in src, (name, "pattern not found")
    try:
        p.write_text(src.replace(a, b), "utf-8", newline="\n")
        r = subprocess.run([sys.executable, "-m", "pytest", "-q", "-x", "services/gateway/tests", "packages/vaakku_core"], cwd=ROOT,
                           capture_output=True, env=os.environ)
    finally:
        p.write_text(src, "utf-8", newline="\n")
    print("killed  " if r.returncode else "SURVIVED", name, flush=True)
    if not r.returncode:
        survived.append(name)
sys.exit(f"survived: {survived}" if survived else 0)
