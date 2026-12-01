"""Money is integer paise; arithmetic is Decimal. The model never computes a total."""
from decimal import Decimal, ROUND_HALF_UP


def to_paise(inr) -> int:
    return int((Decimal(str(inr)) * 100).quantize(Decimal(1), ROUND_HALF_UP))


def total_paise(quantity, rate_paise: int) -> int:
    return int((Decimal(str(quantity)) * rate_paise).quantize(Decimal(1), ROUND_HALF_UP))


def _group(n: int) -> str:
    s = str(n)
    if len(s) <= 3:
        return s
    head, tail, parts = s[:-3], s[-3:], []
    while len(head) > 2:
        parts.insert(0, head[-2:])
        head = head[:-2]
    return ",".join(([head] if head else []) + parts + [tail])


def rupees(paise: int) -> str:
    """Indian grouping, no currency sign: 210000 -> '2,100'."""
    r, p = divmod(abs(paise), 100)
    return ("-" if paise < 0 else "") + _group(r) + (f".{p:02d}" if p else "")


def fmt_qty(q) -> str:
    s = format(Decimal(str(q)), "f")
    return s.rstrip("0").rstrip(".") if "." in s else s


# Units convert to a base unit for stock. `mann` varies by region, so it is always low confidence.
_SYNONYMS = {"kilo": "kg", "kilos": "kg", "kgs": "kg", "kilogram": "kg", "kilograms": "kg", "grams": "gram",
             "quintals": "quintal", "maund": "mann", "pieces": "piece", "pc": "piece", "dozens": "dozen",
             "boxes": "box", "sacks": "sack", "bag": "sack", "bags": "sack", "ton": "tonne", "tons": "tonne"}
_UNITS = {"kg": ("kg", "1"), "gram": ("kg", "0.001"), "quintal": ("kg", "100"), "tonne": ("kg", "1000"),
          "mann": ("kg", "40"), "piece": ("piece", "1"), "dozen": ("piece", "12"), "box": ("box", "1"),
          "sack": ("sack", "1")}
AMBIGUOUS_UNITS = {"mann"}


def norm_unit(unit: str) -> str:
    u = unit.strip().lower().rstrip(".")
    return _SYNONYMS.get(u, u)


def to_base(quantity, unit: str, item_unit: str):
    """Quantity in the item's stock unit, or None when there is no known conversion."""
    a, b = _UNITS.get(norm_unit(unit)), _UNITS.get(norm_unit(item_unit))
    if not a or not b or a[0] != b[0]:
        return None
    return Decimal(str(quantity)) * Decimal(a[1]) / Decimal(b[1])
