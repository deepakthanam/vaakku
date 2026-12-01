"""Rule checks as pure functions over facts. One implementation, used by the tools, the commit and the agents."""
from decimal import Decimal

from .state import Check

DUPLICATE_WINDOW_MIN = 30


def stock(need: Decimal, available: Decimal) -> Check:
    return Check("stock", need <= available, policy=False, detail={"available_quantity": float(available)})


def credit(outstanding: int, total: int, limit: int | None, days: int, max_days: int | None) -> Check:
    reach = outstanding + total
    over = limit is not None and reach > limit
    late = max_days is not None and days > max_days
    return Check("credit", not (over or late), policy=True, detail={
        "outstanding_paise": outstanding, "limit_paise": limit, "would_reach_paise": reach,
        "over_by_paise": max(0, reach - limit) if limit is not None else 0,
        "days": days, "max_days": max_days, "too_long": late})


def duplicate(similar: dict | None) -> Check:
    return Check("duplicate", similar is None, policy=True, detail={"similar_deal": similar})


def past_due(due, today) -> Check:
    return Check("due_date", due >= today, policy=False, detail={"due_date": due.isoformat()})


def allowed(checks: list[Check], approved: bool) -> bool:
    """The commit rule: no blocking failure, and policy failures only with an owner's approval."""
    return all(c.ok or (c.policy and approved) for c in checks)


def match_item(text: str, items: list[dict]) -> dict | None:
    """Exact name or alias, then a unique alias contained as a whole word. Never a fuzzy guess."""
    t = text.strip().lower()
    names = [(i, {i["name"].lower(), *(a.lower() for a in i["aliases"])}) for i in items]
    for i, n in names:
        if t in n:
            return i
    words = set(t.replace(",", " ").split())
    hits = [i for i, n in names if n & words]
    return hits[0] if len(hits) == 1 else None
