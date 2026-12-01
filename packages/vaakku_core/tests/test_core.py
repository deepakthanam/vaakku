from datetime import date
from decimal import Decimal as D

import pytest

from vaakku_core import ledger, receipts, rules
from vaakku_core.dates import resolve_due
from vaakku_core.money import rupees, to_base, to_paise, total_paise
from vaakku_core.state import OPEN, Check, Confirmation, DealMachine, Rejected, S, Terms

FULL = Terms("i1", "Onion", D(50), "kg", 4200, date(2026, 12, 4))
OK = [Check("stock", True), Check("credit", True, True), Check("duplicate", True, True)]
OVER = [Check("stock", True), Check("credit", False, True), Check("duplicate", True, True)]
SHORT = [Check("stock", False), Check("credit", True, True)]


def at(state: S) -> DealMachine:
    """Reach a state only through legal transitions."""
    m = DealMachine()
    if state == S.OPT_IN: return m
    if state == S.ABANDONED: m.opt_in("seller", False); return m
    m.opt_in("seller", True); m.opt_in("buyer", True)
    if state == S.LISTENING: return m
    m.propose(FULL)
    if state == S.PROPOSED: return m
    if state in (S.NEEDS_APPROVAL, S.APPROVED, S.REJECTED):
        m.record_checks(1, OVER)
        if state != S.NEEDS_APPROVAL: m.decide(1, state == S.APPROVED)
        return m
    m.record_checks(1, OK)
    if state == S.CHECKED: return m
    m.begin_read_back(1)
    if state == S.READ_BACK: return m
    m.confirm("seller", 1, True, "voice_directed", "gs://c")
    if state == S.CONFIRMING: return m
    m.confirm("buyer", 1, True, "voice_directed", "gs://c")
    m.committed(1)
    if state == S.COMMITTED: return m
    m.reversed()
    return m


ACTIONS = {
    "opt_in_yes": (lambda m: m.opt_in("seller", True), {S.OPT_IN}),
    "opt_in_no": (lambda m: m.opt_in("seller", False), {S.OPT_IN}),
    "propose_same": (lambda m: m.propose(FULL), OPEN),
    "propose_change": (lambda m: m.propose(Terms(quantity=D(15))), OPEN),
    "checks_ok": (lambda m: m.record_checks(m.version, OK), {S.PROPOSED, S.CHECKED, S.NEEDS_APPROVAL}),
    "approve": (lambda m: m.decide(m.version, True), {S.NEEDS_APPROVAL}),
    "reject": (lambda m: m.decide(m.version, False), {S.NEEDS_APPROVAL}),
    "read_back": (lambda m: m.begin_read_back(m.version), {S.CHECKED, S.APPROVED}),
    "confirm_yes": (lambda m: m.confirm("seller", m.version, True, "voice_channel", "gs://c"), {S.READ_BACK, S.CONFIRMING}),
    "confirm_no": (lambda m: m.confirm("buyer", m.version, False, "voice_channel", "gs://c"), {S.READ_BACK, S.CONFIRMING}),
    "commit": (lambda m: m.committed(m.version), set()),  # at() leaves CONFIRMING with one yes only
    "withdraw": (lambda m: m.withdraw("seller", m.version), {S.CONFIRMING}),
    "reverse": (lambda m: m.reversed(), {S.COMMITTED}),
    "abandon": (lambda m: m.abandon(), OPEN | {S.OPT_IN}),
}


@pytest.mark.parametrize("state", list(S))
@pytest.mark.parametrize("name", list(ACTIONS))
def test_every_action_in_every_state(state, name):
    m, (act, allowed) = at(state), ACTIONS[name]
    assert m.state == state
    before = (m.state, m.version, m.terms, dict(m.confirmations), m.approval)
    if state in allowed:
        act(m)
    else:
        with pytest.raises(Rejected):
            act(m)
        assert (m.state, m.version, m.terms, dict(m.confirmations), m.approval) == before


@pytest.mark.parametrize("change", [dict(item_id="i2"), dict(quantity=D(15)), dict(unit="quintal"), dict(rate_paise=4300),
                                    dict(due_date=date(2026, 12, 5))])
@pytest.mark.parametrize("state", sorted(OPEN - {S.LISTENING}))
def test_any_change_clears_confirmations_and_approval(change, state):
    m = at(state); v = m.version
    m.propose(Terms(**change))
    assert m.version == v + 1 and not m.confirmations and m.approval is None and not m.checks and not m.ready_to_commit
    assert m.state == S.PROPOSED


def test_exhaustive_walk_never_commits_without_both_yes():
    """Breadth-first over action sequences: every path into COMMITTED had two yeses of that version."""
    import copy
    acts = {"prop": lambda m: m.propose(FULL), "chg": lambda m: m.propose(Terms(quantity=D(15))),
            "ok": lambda m: m.record_checks(m.version, OK), "over": lambda m: m.record_checks(m.version, OVER),
            "appr": lambda m: m.decide(m.version, True), "rb": lambda m: m.begin_read_back(m.version),
            "sy": lambda m: m.confirm("seller", m.version, True, "tap", "c"), "by": lambda m: m.confirm("buyer", m.version, True, "tap", "c"),
            "bn": lambda m: m.confirm("buyer", m.version, False, "tap", "c"), "commit": lambda m: m.committed(m.version)}
    frontier, seen, commits = [at(S.LISTENING)], set(), 0
    for _ in range(9):
        nxt = []
        for m in frontier:
            for a, f in acts.items():
                n = copy.deepcopy(m)
                try: f(n)
                except Rejected: continue
                if n.state == S.COMMITTED:
                    commits += 1
                    assert a == "commit" and {c.version for c in n.confirmations.values()} == {n.version}
                    assert set(n.confirmations) == {"seller", "buyer"}
                key = (n.state, n.version, n.terms, tuple(sorted(n.confirmations)), n.approval, tuple(c.ok for c in n.checks.values()))
                if key not in seen: seen.add(key); nxt.append(n)
        frontier = nxt
    assert commits > 0


def test_one_yes_is_never_enough():
    m = at(S.CONFIRMING)
    m.confirm("seller", 1, True, "voice_directed", "gs://again")
    assert not m.ready_to_commit
    with pytest.raises(Rejected) as e: m.committed(1)
    assert e.value.code == "missing_confirmation"


def test_spoken_no_makes_a_version_and_needs_both_again():
    m = at(S.CONFIRMING); m.confirm("buyer", 1, False, "voice_directed", "gs://c")
    assert m.version == 2 and m.state == S.PROPOSED and not m.confirmations


@pytest.mark.parametrize("kw", [dict(version=0), dict(party="owner"), dict(method="guess"), dict(clip_uri="")])
def test_bad_confirmations_rejected(kw):
    m = at(S.READ_BACK)
    with pytest.raises(Rejected): m.confirm(**{**dict(party="seller", version=1, answer=True, method="tap", clip_uri="gs://c"), **kw})


def test_stale_versions_rejected_everywhere():
    for f, s in ((lambda m: m.record_checks(0, OK), S.PROPOSED), (lambda m: m.decide(0, True), S.NEEDS_APPROVAL),
                 (lambda m: m.begin_read_back(0), S.CHECKED), (lambda m: m.committed(0), S.CONFIRMING),
                 (lambda m: m.mark_low_confidence(0, ["quantity"]), S.PROPOSED)):
        with pytest.raises(Rejected) as e: f(at(s))
        assert e.value.code == "stale_version"


def test_stock_shortfall_is_not_approvable():
    m = at(S.PROPOSED); m.record_checks(1, SHORT)
    assert m.state == S.PROPOSED
    with pytest.raises(Rejected): m.decide(1, True)


def test_withdrawn_yes_must_be_given_again():
    m = at(S.CONFIRMING); m.confirm("buyer", 1, True, "tap", "c")
    assert m.ready_to_commit
    m.withdraw("buyer", 1)
    assert not m.ready_to_commit and m.state == S.CONFIRMING
    m.withdraw("seller", 1)
    assert m.state == S.READ_BACK


def test_needs_both_opt_ins_and_one_no_ends_it():
    m = DealMachine(); m.opt_in("seller", True)
    assert m.state == S.OPT_IN
    with pytest.raises(Rejected): m.propose(FULL)
    m.opt_in("buyer", False)
    assert m.state == S.ABANDONED


def test_partial_terms_and_low_confidence():
    m = at(S.LISTENING)
    m.propose(Terms(item_id="i1", quantity=D(50)), ["quantity"])
    assert m.state == S.LISTENING and m.terms.missing == ["unit", "rate", "due_date"]
    m.propose(Terms(quantity=D(15)))
    assert "quantity" not in m.low_confidence
    m.propose(FULL)
    assert m.state == S.PROPOSED
    for bad in (Terms(quantity=D(0)), Terms(rate_paise=-1)):
        with pytest.raises(Rejected): m.propose(bad)


def test_commit_refused_returns_to_approval():
    m = at(S.CONFIRMING); m.confirm("buyer", 1, True, "tap", "c")
    m.commit_refused(1, OVER)
    assert m.state == S.NEEDS_APPROVAL and not m.confirmations and m.version == 2


# ledger and rules
@pytest.mark.parametrize("total", [1, 210000, 10**12])
def test_entries_balance_and_reversal_is_exact(total):
    for e in ledger.deal_entries("s", "b", "pb", "ps", total):
        r = ledger.reversal(e)
        assert e.balanced and r.balanced
        net = {}
        for x in (*e.lines, *r.lines): net[(x.account, x.party_id)] = net.get((x.account, x.party_id), 0) + x.debit - x.credit
        assert set(net.values()) == {0}


def test_entries_refuse_zero():
    with pytest.raises(ValueError): ledger.deal_entries("s", "b", "pb", "ps", 0)


def test_rules():
    c = rules.credit(820000, 420000, 1000000, 3, 30)
    assert not c.ok and c.policy and c.detail["would_reach_paise"] == 1240000 and c.detail["over_by_paise"] == 240000
    assert rules.credit(400000, 210000, 2500000, 3, 30).ok
    assert rules.credit(0, 1000000, 1000000, 3, 30).ok           # at the limit is allowed
    assert not rules.credit(0, 1, 10**9, 31, 30).ok
    assert not rules.stock(D(51), D(50)).ok and rules.stock(D(50), D(50)).ok
    assert rules.allowed([c], True) and not rules.allowed([c], False)
    assert not rules.allowed([rules.stock(D(2), D(1))], True)
    assert not rules.past_due(date(2026, 12, 1), date(2026, 12, 2)).ok


def test_match_item():
    items = [dict(name="Onion", aliases=["ulli", "pyaaz", "സവാള"]), dict(name="Potato", aliases=["aloo", "kizhangu"])]
    assert rules.match_item("ULLI", items)["name"] == "Onion"
    assert rules.match_item("nalla ulli", items)["name"] == "Onion"
    assert rules.match_item("സവാള", items)["name"] == "Onion"
    assert rules.match_item("ulli aloo", items) is None and rules.match_item("mango", items) is None


def test_money():
    assert to_paise("42") == 4200 and to_paise(42.5) == 4250 and total_paise("1.5", 4233) == 6350
    assert rupees(210000) == "2,100" and rupees(124000000) == "12,40,000" and rupees(-50) == "-0.50" and rupees(1205) == "12.05"
    assert to_base(D(2), "Quintal", "kg") == 200 and to_base(D(1), "dozen", "kg") is None and to_base(D(500), "gram", "kg") == D("0.5")


TUE = date(2026, 12, 1)


@pytest.mark.parametrize("text,expected", [
    ("Friday", date(2026, 12, 4)), ("payment friday mathi", date(2026, 12, 4)), ("shukravaar ko", date(2026, 12, 4)),
    ("शुक्रवार को", date(2026, 12, 4)), ("വെള്ളിയാഴ്ച", date(2026, 12, 4)), ("வெள்ளிக்கிழமை", date(2026, 12, 4)),
    ("velliyazhcha", date(2026, 12, 4)), ("Tuesday", date(2026, 12, 8)), ("next Friday", date(2026, 12, 11)),
    ("monday", date(2026, 12, 7)), ("tomorrow", date(2026, 12, 2)), ("kal", date(2026, 12, 2)), ("naale", date(2026, 12, 2)),
    ("നാളെ", date(2026, 12, 2)), ("parso", date(2026, 12, 3)), ("day after tomorrow", date(2026, 12, 3)), ("today", TUE),
    ("in 10 days", date(2026, 12, 11)), ("das din", date(2026, 12, 11)), ("15 december", date(2026, 12, 15)),
    ("December 15th", date(2026, 12, 15)), ("5 january", date(2027, 1, 5)), ("2026-12-20", date(2026, 12, 20)),
    ("month end", date(2026, 12, 31)), ("ek hafte mein", date(2026, 12, 8)), ("", None), (None, None), ("sometime", None),
    ("friday or saturday", None), ("31 november", None), ("9999 days", None)])
def test_dates(text, expected):
    assert resolve_due(text, TUE) == expected


@pytest.mark.parametrize("code", ["en", "ml", "hi", "ta", "fr"])
@pytest.mark.parametrize("kind", ["receipt", "reversed", "reminder", "approval"])
def test_receipts_have_the_numbers(code, kind):
    s = receipts.text(kind, code, other="Ravi Traders", total_paise=210000, item="Onion", quantity=D("50.000"), rate_paise=4200,
                      due=date(2026, 12, 4), reach=1240000, limit=1000000)
    assert "Ravi Traders" in s and ("12,400" in s if kind == "approval" else "2,100" in s)
