from datetime import date

import pytest

from vaakku_core import spoken

KW = dict(name="Ravi", item="Onion", item_names={"ml": "സവാള"}, quantity=15, unit="kg", rate_paise=4200, total_paise=63000, due=date(2026, 12, 4))


@pytest.mark.parametrize("c", ["en", "ml", "hi", "ta"])
def test_read_back_has_every_number(c):
    s = spoken.read_back(c, **KW)
    assert all(x in s for x in ("15", "42", "630", "4 ", "Ravi")) and spoken.mentions_total(s, 63000)
    low = spoken.read_back(c, **KW, low=["quantity", "rate"])
    assert spoken.digits("15", c) in low and spoken.digits("42", c) in low
    assert "2100" in spoken.recorded(c, total_paise=210000, due=date(2026, 12, 4))
    assert "Ravi" in spoken.opening(c, "Ravi")


@pytest.mark.parametrize("t,ok", [("total 2,100 rupees", True), ("ആകെ ൨൧൦൦", True), ("कुल २,१०० रुपये", True), ("2100.", True), ("2 100", True),
                                  ("total 2,400", False), ("12,100", False), ("21000", False), ("2100.50", False), ("okay?", False)])
def test_mentions_total(t, ok):
    assert spoken.mentions_total(t, 210000) is ok
