"""Receipt and notification text in each party's language. Built from the record, never by the model."""
from datetime import date

from .money import fmt_qty, rupees

_UNIT = {"ml": {"kg": "കിലോ", "quintal": "ക്വിന്റൽ", "box": "പെട്ടി", "sack": "ചാക്ക്", "dozen": "ഡസൻ", "piece": "എണ്ണം"},
         "hi": {"kg": "किलो", "quintal": "क्विंटल", "box": "पेटी", "sack": "बोरी", "dozen": "दर्जन", "piece": "नग"},
         "ta": {"kg": "கிலோ", "quintal": "குவிண்டால்", "box": "பெட்டி", "sack": "மூட்டை", "dozen": "டஜன்", "piece": "எண்ணிக்கை"}}
_DAYS = {"en": ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"],
         "ml": ["തിങ്കൾ", "ചൊവ്വ", "ബുധൻ", "വ്യാഴം", "വെള്ളി", "ശനി", "ഞായർ"],
         "hi": ["सोमवार", "मंगलवार", "बुधवार", "गुरुवार", "शुक्रवार", "शनिवार", "रविवार"],
         "ta": ["திங்கள்", "செவ்வாய்", "புதன்", "வியாழன்", "வெள்ளி", "சனி", "ஞாயிறு"]}
_MONTHS = {"en": "Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec".split(),
           "ml": "ജനു ഫെബ്രു മാർച്ച് ഏപ്രിൽ മേയ് ജൂൺ ജൂലൈ ഓഗസ്റ്റ് സെപ്റ്റം ഒക്ടോ നവം ഡിസം".split(),
           "hi": "जन फ़र मार्च अप्रै मई जून जुला अग सित अक्टू नव दिस".split(),
           "ta": "ஜன பிப் மார் ஏப் மே ஜூன் ஜூலை ஆக செப் அக் நவ டிச".split()}
_T = {
    "receipt": {"en": "Deal recorded with {other}: {item}, {qty} {unit} at ₹{rate} per {unit}. Total ₹{total}, due {due}.",
                "ml": "{other}-മായുള്ള ഇടപാട് രേഖപ്പെടുത്തി: {item}, {qty} {unit}, ഒരു {unit}-ന് ₹{rate}. ആകെ ₹{total}, {due}-ന് മുമ്പ്.",
                "hi": "{other} के साथ सौदा दर्ज हुआ: {item}, {qty} {unit}, ₹{rate} प्रति {unit}। कुल ₹{total}, {due} तक।",
                "ta": "{other} உடன் ஒப்பந்தம் பதிவானது: {item}, {qty} {unit}, ஒரு {unit} ₹{rate}. மொத்தம் ₹{total}, {due}க்குள்."},
    "reversed": {"en": "The deal with {other} for ₹{total} was reversed.", "ml": "{other}-മായുള്ള ₹{total} ഇടപാട് റദ്ദാക്കി.",
                 "hi": "{other} के साथ ₹{total} का सौदा वापस लिया गया।", "ta": "{other} உடனான ₹{total} ஒப்பந்தம் ரத்து செய்யப்பட்டது."},
    "reminder": {"en": "Payment of ₹{total} between you and {other} is due {due}.", "ml": "{other}-മായുള്ള ₹{total} പേയ്‌മെന്റ് {due}-ന് നൽകണം.",
                 "hi": "{other} के साथ ₹{total} का भुगतान {due} को देय है।", "ta": "{other} உடனான ₹{total} கட்டணம் {due} அன்று செலுத்த வேண்டும்."},
    "approval": {"en": "{other} would reach ₹{reach} against a ₹{limit} limit.", "ml": "{other} ₹{limit} പരിധി കടന്ന് ₹{reach} ആകും.",
                 "hi": "{other} की ₹{limit} सीमा है, यह ₹{reach} हो जाएगा।", "ta": "{other} வரம்பு ₹{limit}, இது ₹{reach} ஆகும்."}}


def lang(code: str) -> str:
    c = (code or "en").split("-")[0]
    return c if c in ("en", "ml", "hi", "ta") else "en"


def fmt_date(d: date, code: str) -> str:
    c = lang(code)
    return f"{_DAYS[c][d.weekday()]} {d.day} {_MONTHS[c][d.month - 1]}"


def text(kind: str, code: str, *, other: str, total_paise: int = 0, item: str = "", item_names: dict | None = None,
         quantity=0, unit: str = "kg", rate_paise: int = 0, due: date | None = None, reach: int = 0, limit: int = 0) -> str:
    c = lang(code)
    return _T[kind][c].format(
        other=other, item=(item_names or {}).get(c, item), qty=fmt_qty(quantity), unit=_UNIT.get(c, {}).get(unit, unit),
        rate=rupees(rate_paise), total=rupees(total_paise), due=fmt_date(due, c) if due else "",
        reach=rupees(reach), limit=rupees(limit))
