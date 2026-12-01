"""What the agent says at the moments that matter, written by the server in each person's language.

The read-back is the moment a person agrees to, so its words and numbers come from the record, not from the model.
Native speakers should review these strings before real use.
"""
import re
from datetime import date

from .money import fmt_qty, rupees
from .receipts import _DAYS, _UNIT, lang

# Spoken forms: no digit grouping ("2,100" was heard as 21) and full month names.
_MONTHS = {"en": "January February March April May June July August September October November December".split(),
           "ml": "ജനുവരി ഫെബ്രുവരി മാർച്ച് ഏപ്രിൽ മേയ് ജൂൺ ജൂലൈ ഓഗസ്റ്റ് സെപ്റ്റംബർ ഒക്ടോബർ നവംബർ ഡിസംബർ".split(),
           "hi": "जनवरी फ़रवरी मार्च अप्रैल मई जून जुलाई अगस्त सितंबर अक्टूबर नवंबर दिसंबर".split(),
           "ta": "ஜனவரி பிப்ரவரி மார்ச் ஏப்ரல் மே ஜூன் ஜூலை ஆகஸ்ட் செப்டம்பர் அக்டோபர் நவம்பர் டிசம்பர்".split()}


def _n(paise: int) -> str:
    return rupees(paise).replace(",", "")


def _date(d: date, c: str) -> str:
    return f"{_DAYS[c][d.weekday()]}, {d.day} {_MONTHS[c][d.month - 1]}"

OPENING = {
    "en": "I am Vaakku, an AI. I will listen and record your deal. Is that okay, {name}?",
    "ml": "ഞാൻ വാക്ക്, ഒരു AI ആണ്. നിങ്ങളുടെ ഇടപാട് കേട്ട് രേഖപ്പെടുത്തും. {name}, അത് കുഴപ്പമില്ലല്ലോ?",
    "hi": "मैं वाक्कु हूँ, एक AI। मैं आपका सौदा सुनकर लिखूँगा। {name}, ठीक है?",
    "ta": "நான் வாக்கு, ஒரு AI. உங்கள் ஒப்பந்தத்தைக் கேட்டு பதிவு செய்வேன். {name}, சரியா?"}
_READ = {
    "en": "{name}: {item}, {qty} {unit}, {rate} rupees per {unit}. Total {total} rupees. Payment on {due}.{digits} Do you agree?",
    "ml": "{name}: {item}, {qty} {unit}, ഒരു {unit}-ന് {rate} രൂപ. ആകെ {total} രൂപ. പൈസ {due}-ന്.{digits} സമ്മതമാണോ?",
    "hi": "{name}: {item}, {qty} {unit}, {rate} रुपये {unit}। कुल {total} रुपये। पैसा {due} को।{digits} मंज़ूर है?",
    "ta": "{name}: {item}, {qty} {unit}, ஒரு {unit} {rate} ரூபாய். மொத்தம் {total} ரூபாய். பணம் {due} அன்று.{digits} சம்மதமா?"}
_DONE = {
    "en": "Recorded. Total {total} rupees, payment on {due}.", "ml": "രേഖപ്പെടുത്തി. ആകെ {total} രൂപ, പൈസ {due}-ന്.",
    "hi": "सौदा लिख लिया। कुल {total} रुपये, पैसा {due} को।", "ta": "பதிவானது. மொத்தம் {total} ரூபாய், பணம் {due} அன்று."}
_D = {"en": "zero one two three four five six seven eight nine".split(),
      "ml": "പൂജ്യം ഒന്ന് രണ്ട് മൂന്ന് നാല് അഞ്ച് ആറ് ഏഴ് എട്ട് ഒമ്പത്".split(),
      "hi": "शून्य एक दो तीन चार पाँच छह सात आठ नौ".split(),
      "ta": "பூஜ்யம் ஒன்று இரண்டு மூன்று நான்கு ஐந்து ஆறு ஏழு எட்டு ஒன்பது".split()}
_LABEL = {"quantity": {"en": "Quantity", "ml": "അളവ്", "hi": "मात्रा", "ta": "அளவு"},
          "rate": {"en": "Rate", "ml": "വില", "hi": "भाव", "ta": "விலை"}}


def digits(n: str, code: str) -> str:
    """'15' becomes 'one, five' in the language."""
    return ", ".join(_D[lang(code)][int(ch)] for ch in n if ch.isdigit())


def opening(code: str, name: str) -> str:
    return OPENING[lang(code)].format(name=name)


def read_back(code: str, *, name, item, item_names, quantity, unit, rate_paise, total_paise, due: date, low=()) -> str:
    c = lang(code)
    extra = ""
    if {"quantity", "unit"} & set(low):
        extra += f" {_LABEL['quantity'][c]}: {digits(fmt_qty(quantity), c)}."
    if "rate" in low:
        extra += f" {_LABEL['rate'][c]}: {digits(rupees(rate_paise), c)}."
    return _READ[c].format(name=name, item=(item_names or {}).get(c, item), qty=fmt_qty(quantity), unit=_UNIT.get(c, {}).get(unit, unit),
                           rate=_n(rate_paise), total=_n(total_paise), due=_date(due, c), digits=extra)


def recorded(code: str, *, total_paise, due: date) -> str:
    c = lang(code)
    return _DONE[c].format(total=_n(total_paise), due=_date(due, c))


_INDIC = {ord(ch): str(i) for s in ("०१२३४५६७८९", "൦൧൨൩൪൫൬൭൮൯", "௦௧௨௩௪௫௬௭௮௯") for i, ch in enumerate(s)}


def mentions_total(text: str, total_paise: int) -> bool:
    """Did this transcript of agent speech contain the total? Whole number only: 12,100 does not contain 2,100."""
    t = re.sub(r"(?<=\d)[,\s](?=\d)", "", text.translate(_INDIC))
    want = re.escape(rupees(total_paise).replace(",", ""))
    return re.search(rf"(?<![\d.]){want}(?!\.?\d)", t) is not None


_ACCEPT = re.compile("|".join([
    r"\b(?:ok|okay|okey|done|deal|agreed|fine|yes|final|th[ei]+k|thik|teek|pakka|chalo|haa?n|manzoor|manjoor|sahi|sammatham|sammatam|shari|seri|sheri|sari|aayikkotte|aakatte|sammadham)\b",
    "ठीक", "पक्का", "चलो", "हाँ", "हां", "मंज़ूर", "मंजूर", "सही", "ओके", "डन", "സമ്മത", "ശരി", "ആയിക്കോട്ടെ", "ആകട്ടെ", "ഓക്കെ", "ഓക്കേ", "അതെ", "സെറ്റ്",
    "சரி", "சம்மத", "ஓகே", "ஆமா", "ठिक", "ঠিক", "ఠీక్"]), re.I)
_REFUSE = re.compile(r"\b(?:nahi|nahin|no|illa|venda|vendam|illai)\b|नहीं|ഇല്ല|വേണ്ട|இல்லை|வேண்டாம்", re.I)


def sounds_like_acceptance(text: str) -> bool:
    """Was a word of acceptance heard, and is the last of these words not a refusal? Any script the transcriber may use."""
    a = [m.end() for m in _ACCEPT.finditer(text)]
    n = [m.end() for m in _REFUSE.finditer(text)]
    return bool(a) and (not n or max(a) > max(n))
