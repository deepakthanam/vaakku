"""Pure double-entry posting rules. store.py writes what these return."""
from dataclasses import dataclass, replace

ACCOUNTS = [("1100", "Accounts Receivable", "asset"), ("1200", "Inventory", "asset"),
            ("2100", "Accounts Payable", "liability"), ("4000", "Sales", "income"), ("5000", "Purchases", "expense")]


@dataclass(frozen=True)
class Line:
    account: str
    debit: int = 0
    credit: int = 0
    party_id: str | None = None


@dataclass(frozen=True)
class Entry:
    business_id: str
    kind: str
    lines: tuple[Line, ...]

    @property
    def balanced(self) -> bool:
        d, c = sum(x.debit for x in self.lines), sum(x.credit for x in self.lines)
        return d == c and d > 0


def deal_entries(seller_id, buyer_id, buyer_party_id, seller_party_id, total: int) -> tuple[Entry, Entry]:
    """Seller: Dr AR / Cr Sales. Buyer: Dr Purchases / Cr AP."""
    if total <= 0:
        raise ValueError("total must be positive")
    return (Entry(seller_id, "sale", (Line("1100", debit=total, party_id=buyer_party_id), Line("4000", credit=total))),
            Entry(buyer_id, "purchase", (Line("5000", debit=total), Line("2100", credit=total, party_id=seller_party_id))))


def reversal(entry: Entry) -> Entry:
    return replace(entry, kind="reversal",
                   lines=tuple(replace(x, debit=x.credit, credit=x.debit) for x in entry.lines))
