"""The deal state machine. Pure: no I/O, no clock. The model proposes; this decides.

Invariants (tests enumerate every transition against them):
  I1  can_commit() holds only with a yes from seller AND buyer for the current version, each with a clip.
  I2  Any change of terms, and any spoken no, makes a new version and clears confirmations and approval.
  I3  A deal needing approval cannot be read back for confirmation until an owner approved this version.
  I4  Nothing is heard for terms before both parties opted in.
"""
from dataclasses import dataclass, field, replace
from datetime import date
from decimal import Decimal
from enum import StrEnum


class S(StrEnum):
    OPT_IN = "OPT_IN"
    LISTENING = "LISTENING"
    PROPOSED = "PROPOSED"
    CHECKED = "CHECKED"
    NEEDS_APPROVAL = "NEEDS_APPROVAL"
    APPROVED = "APPROVED"
    REJECTED = "REJECTED"
    READ_BACK = "READ_BACK"
    CONFIRMING = "CONFIRMING"
    COMMITTED = "COMMITTED"
    REVERSED = "REVERSED"
    ABANDONED = "ABANDONED"


PARTIES = ("seller", "buyer")
METHODS = ("voice_channel", "voice_directed", "tap")
OPEN = {S.LISTENING, S.PROPOSED, S.CHECKED, S.NEEDS_APPROVAL, S.APPROVED, S.REJECTED, S.READ_BACK, S.CONFIRMING}


class Rejected(Exception):
    def __init__(self, code: str, message: str):
        super().__init__(message)
        self.code, self.message = code, message


@dataclass(frozen=True)
class Terms:
    item_id: str | None = None
    item_name: str | None = None
    quantity: Decimal | None = None
    unit: str | None = None
    rate_paise: int | None = None
    due_date: date | None = None

    @property
    def complete(self) -> bool:
        return all(v is not None for v in (self.item_id, self.quantity, self.unit, self.rate_paise, self.due_date))

    @property
    def missing(self) -> list[str]:
        names = {"item_id": "item", "quantity": "quantity", "unit": "unit", "rate_paise": "rate", "due_date": "due_date"}
        return [label for k, label in names.items() if getattr(self, k) is None]

    def merged(self, new: "Terms") -> "Terms":
        """Fields the model left out keep their last value; a stated field replaces it."""
        return replace(self, **{k: v for k, v in vars(new).items() if v is not None})


@dataclass(frozen=True)
class Confirmation:
    party: str
    version: int
    method: str
    clip_uri: str


@dataclass(frozen=True)
class Check:
    """ok: passes. blocking failure cannot be overridden; a policy failure can be, by the owner."""
    name: str
    ok: bool
    policy: bool = False
    detail: dict = field(default_factory=dict, compare=False)


class DealMachine:
    def __init__(self):
        self.state = S.OPT_IN
        self.version = 0
        self.terms = Terms()
        self.low_confidence: set[str] = set()
        self.opt_ins: dict[str, bool] = {}
        self.checks: dict[str, Check] = {}
        self.confirmations: dict[str, Confirmation] = {}
        self.approval: str | None = None  # decision for the current version

    # -- helpers
    def _need(self, *states):
        if self.state not in states:
            raise Rejected("wrong_state", f"not allowed in state {self.state}")

    def _current(self, version: int):
        if version != self.version:
            raise Rejected("stale_version", f"version {version} is not current; current is {self.version}")

    def _new_version(self):
        self.version += 1
        self.confirmations.clear()
        self.checks.clear()
        self.approval = None

    # -- transitions
    def opt_in(self, party: str, answer: bool):
        self._need(S.OPT_IN)
        if party not in PARTIES:
            raise Rejected("bad_party", party)
        if not answer:
            self.opt_ins[party] = False
            self.state = S.ABANDONED
            return
        self.opt_ins[party] = True
        if all(self.opt_ins.get(p) for p in PARTIES):
            self.state = S.LISTENING

    def propose(self, new: Terms, low_confidence=()) -> bool:
        """Returns True when this made a new version."""
        self._need(*OPEN)
        if new.quantity is not None and new.quantity <= 0:
            raise Rejected("bad_quantity", "quantity must be positive")
        if new.rate_paise is not None and new.rate_paise <= 0:
            raise Rejected("bad_rate", "rate must be positive")
        merged = self.terms.merged(new)
        if merged == self.terms and self.version:
            self.low_confidence |= set(low_confidence)
            return False
        touched = {k for k in vars(merged) if getattr(merged, k) != getattr(self.terms, k)}
        label = {"item_id": "item", "item_name": "item", "rate_paise": "rate"}
        self.low_confidence -= {label.get(k, k) for k in touched}
        self.low_confidence |= set(low_confidence)
        self.terms = merged
        self._new_version()
        self.state = S.PROPOSED if merged.complete else S.LISTENING
        return True

    def mark_low_confidence(self, version: int, fields):
        self._current(version)
        self.low_confidence |= set(fields)

    def record_checks(self, version: int, checks: list[Check]):
        self._current(version)
        self._need(S.PROPOSED, S.CHECKED, S.NEEDS_APPROVAL)
        self.checks = {c.name: c for c in checks}
        failed = [c for c in checks if not c.ok]
        if any(not c.policy for c in failed):
            self.state = S.PROPOSED
        elif failed:
            self.state = S.NEEDS_APPROVAL
        else:
            self.state = S.CHECKED

    def decide(self, version: int, approved: bool):
        self._current(version)
        self._need(S.NEEDS_APPROVAL)
        self.approval = "approved" if approved else "rejected"
        self.state = S.APPROVED if approved else S.REJECTED

    def begin_read_back(self, version: int):
        self._current(version)
        self._need(S.CHECKED, S.APPROVED)
        self.state = S.READ_BACK

    def confirm(self, party: str, version: int, answer: bool, method: str, clip_uri: str):
        self._current(version)
        self._need(S.READ_BACK, S.CONFIRMING)
        if party not in PARTIES:
            raise Rejected("bad_party", party)
        if method not in METHODS:
            raise Rejected("bad_method", method)
        if not clip_uri:
            raise Rejected("no_clip", "a confirmation needs a stored audio clip")
        if not answer:
            self._new_version()
            self.state = S.PROPOSED
            return
        self.confirmations.setdefault(party, Confirmation(party, version, method, clip_uri))
        self.state = S.CONFIRMING

    def withdraw(self, party: str, version: int):
        """The recorded clip turned out not to be this person's clear yes. Never adds anything, only removes."""
        self._current(version)
        self._need(S.CONFIRMING)
        self.confirmations.pop(party, None)
        if not self.confirmations:
            self.state = S.READ_BACK

    @property
    def ready_to_commit(self) -> bool:
        return self.state == S.CONFIRMING and self.terms.complete and all(
            (c := self.confirmations.get(p)) and c.version == self.version and c.clip_uri for p in PARTIES)

    def ensure_can_commit(self, version: int):
        self._current(version)
        self._need(S.CONFIRMING)
        for p in PARTIES:
            c = self.confirmations.get(p)
            if not c or c.version != self.version or not c.clip_uri:
                raise Rejected("missing_confirmation", f"the {p} has not said yes to version {self.version}")

    def committed(self, version: int):
        self.ensure_can_commit(version)
        self.state = S.COMMITTED

    def commit_refused(self, version: int, checks: list[Check]):
        """The in-transaction re-check failed: back to a state where the problem must be dealt with."""
        self.ensure_can_commit(version)
        self._new_version()
        self.state = S.PROPOSED
        self.record_checks(self.version, checks)

    def reversed(self):
        self._need(S.COMMITTED)
        self.state = S.REVERSED

    def abandon(self):
        if self.state in (S.COMMITTED, S.REVERSED, S.ABANDONED):
            raise Rejected("wrong_state", f"not allowed in state {self.state}")
        self.state = S.ABANDONED
