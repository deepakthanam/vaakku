"""Resolve a spoken due day to a date in Asia/Kolkata. Returns None when unsure; never guesses."""
import calendar
import re
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

IST = ZoneInfo("Asia/Kolkata")


def today_ist(now: datetime | None = None) -> date:
    return (now or datetime.now(IST)).astimezone(IST).date()


_DAYS = [
    "monday mon somvar somwar somvaar somwaar सोमवार thinkal thingal tinkal thinkalazhcha തിങ്കൾ திங்கள்",
    "tuesday tue mangalvar mangalwar mangalvaar mangalwaar मंगलवार chovva chowa chovvazhcha ചൊവ്വ sevvai செவ்வாய்",
    "wednesday wed budhvar budhwar budhvaar budhwaar बुधवार budhan budhanazhcha ബുധൻ ബുധനാഴ്ച pudhan புதன்",
    "thursday thu guruvar guruwar guruvaar guruwaar brihaspativar गुरुवार vyazham vyaazham vyazhazhcha വ്യാഴ viyazhan வியாழ",
    "friday fri shukravar shukrawar shukravaar shukrawaar shukrvar शुक्रवार velli vellliyazhcha velliyazhcha velliyaazhcha വെള്ളി வெள்ளி",
    "saturday sat shanivar shaniwar shanivaar shaniwaar शनिवार shani shaniyazhcha ശനി sani சனி",
    "sunday sun ravivar raviwar ravivaar raviwaar itwar itvaar रविवार इतवार njayar njayarazhcha ഞായ nyayiru ஞாயிறு",
]
_DAYS = [d.split() for d in _DAYS]
_REL = {0: ["today", "aaj", "आज", "innu", "ഇന്ന്", "indru", "inniku", "இன்று", "cash", "nakad", "नकद", "rokda", "abhi"],
        1: ["tomorrow", "kal", "कल", "naale", "nale", "നാളെ", "naalai", "naalaiku", "நாளை"],
        2: ["day after tomorrow", "parso", "parson", "परसों", "mattannal", "mattannaal", "മറ്റന്നാൾ",
            "naalanniku", "நாளன்னிக்கு", "நாளை மறுநாள்"]}
_MONTHS = {m.lower(): i for i, m in enumerate(calendar.month_name) if m}
_MONTHS |= {m.lower(): i for i, m in enumerate(calendar.month_abbr) if m}
_NUM = {w: n for n, ws in {
    1: "one ek oru onnu एक ഒരു", 2: "two do randu rendu दो രണ്ട്", 3: "three teen moonu तीन മൂന്ന്",
    4: "four char naalu nalu चार", 5: "five paanch panch anchu पांच पाँच അഞ്ച്", 6: "six chhe aaru छह",
    7: "seven saat ezhu सात ഏഴ്", 8: "eight aath ettu आठ", 9: "nine nau ompathu नौ", 10: "ten das pathu दस പത്ത്",
    15: "fifteen pandrah pathinanchu पंद्रह പതിനഞ്ച്", 20: "twenty bees irupathu बीस", 30: "thirty tees muppathu तीस",
}.items() for w in ws.split()}
_DAYWORD = r"(?:days?|din|divasam|divasathinullil|dinam|दिन|ദിവസം|நாள்)"
_NEXT = ["next", "agle", "agla", "adutha", "aduttha", "अगले", "അടുത്ത", "அடுத்த"]
_WEEK = ["one week", "a week", "next week", "ek hafta", "ek hafte", "agle hafte", "oru aazhcha", "adutha aazhcha",
         "एक हफ्ते", "अगले हफ्ते", "ഒരാഴ്ച", "அடுத்த வாரம்"]
_MONTH_END = ["month end", "end of the month", "end of month", "mahine ke end", "maasam avasanam"]


def _has(text: str, word: str) -> bool:
    if word.isascii():
        return re.search(rf"(?<![a-z]){re.escape(word)}(?![a-z])", text) is not None
    return word in text


def resolve_due(text: str | None, today: date) -> date | None:
    if not text or not text.strip():
        return None
    t = re.sub(r"\s+", " ", text.strip().lower())
    if m := re.search(r"(\d{4})-(\d{2})-(\d{2})", t):
        try:
            return date(*map(int, m.groups()))
        except ValueError:
            return None
    # Weekdays first, so "kal nahi, Friday" style phrases prefer the named day.
    hits = {i for i, names in enumerate(_DAYS) if any(_has(t, n) for n in names)}
    if len(hits) > 1:
        return None
    if hits:
        wd = hits.pop()
        if any(_has(t, w) for w in _NEXT):  # the named day of next calendar week (Monday start)
            return today + timedelta(days=7 - today.weekday() + wd)
        return today + timedelta(days=(wd - today.weekday()) % 7 or 7)
    for n in (2, 1, 0):
        if any(_has(t, w) for w in _REL[n]):
            return today + timedelta(days=n)
    if m := re.search(rf"(\d+)\s*{_DAYWORD}", t):
        return today + timedelta(days=int(m[1])) if int(m[1]) <= 365 else None
    for w, n in _NUM.items():
        if re.search(rf"(?<!\w){re.escape(w)}\s+{_DAYWORD}", t):
            return today + timedelta(days=n)
    for pat, di, mi in ((r"(\d{1,2})(?:st|nd|rd|th)?\s+([a-z]+)", 1, 2), (r"([a-z]+)\s+(\d{1,2})(?:st|nd|rd|th)?", 2, 1)):
        for m in re.finditer(pat, t):
            mon = _MONTHS.get(m[mi])
            if not mon:
                continue
            for y in (today.year, today.year + 1):
                try:
                    d = date(y, mon, int(m[di]))
                except ValueError:
                    return None
                if d >= today:
                    return d
    if any(p in t for p in _MONTH_END):
        return today.replace(day=calendar.monthrange(today.year, today.month)[1])
    if any(p in t for p in _WEEK):
        return today + timedelta(days=7)
    return None
