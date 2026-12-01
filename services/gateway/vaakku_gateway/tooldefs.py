"""Function declarations for the Live session. `behavior` is always explicit because the docs disagree on the default."""
from google.genai import types as t

S, NB, BL = t.Schema, t.Behavior.NON_BLOCKING, t.Behavior.BLOCKING
STR, NUM, INT = t.Type.STRING, t.Type.NUMBER, t.Type.INTEGER
_party = S(type=STR, enum=["seller", "buyer"])
_yesno = S(type=STR, enum=["yes", "no"])
_ver = S(type=INT, description="The deal_version returned by the latest propose_deal.")


def _f(name, desc, behavior, props, required):
    return t.FunctionDeclaration(name=name, description=desc, behavior=behavior,
                                 parameters=S(type=t.Type.OBJECT, properties=props, required=required))


DECLARATIONS = [
    _f("record_opt_in", "Record one person's answer to whether it is okay that you listen and record the deal.", NB,
       {"party": _party, "answer": _yesno}, ["party", "answer"]),
    _f("propose_deal", "Update the deal card with everything known so far. Call silently whenever a term is stated or changed. "
       "Leave out fields nobody has stated. The server computes the total and the date and runs every check.", NB,
       {"item": S(type=STR, description="The goods, as a plain English name or the word they used."),
        "quantity": S(type=NUM, description="As a number: dedh=1.5, dhai=2.5, sava=1.25."),
        "unit": S(type=STR, description="kg, quintal, mann, dozen, box, sack, piece or tonne"),
        "rate_per_unit_inr": S(type=NUM, description="Rupees per unit"),
        "due_text": S(type=STR, description="The payment day exactly as spoken, e.g. Friday, kal, 10 days."),
        "low_confidence_fields": S(type=t.Type.ARRAY, items=S(type=STR, enum=["item", "quantity", "unit", "rate", "due_date"])),
        "offered_by": S(type=STR, enum=["seller", "buyer"], description="Who stated the terms now on the table."),
        "accepted_by": S(type=STR, enum=["nobody", "seller", "buyer"],
                         description="The other person, and only once they have said yes to those terms. One person naming a price, quantity and day "
                         "is an offer: nobody has accepted it, even if they said it firmly. Call again when the other accepts, even if no term changed; "
                         "that is what gives you the words to read back."),
        "source_utterance": S(type=STR, description="The words this came from, as you heard them.")}, ["source_utterance", "offered_by", "accepted_by"]),
    _f("check_stock", "Check the seller has enough stock.", NB, {"deal_version": _ver}, ["deal_version"]),
    _f("check_credit_limit", "Check the buyer stays within the seller's credit limit.", NB, {"deal_version": _ver}, ["deal_version"]),
    _f("find_duplicate", "Check for the same deal recorded minutes ago.", NB, {"deal_version": _ver}, ["deal_version"]),
    _f("request_approval", "Ask the owner to approve a deal that a check says needs approval. The answer comes back when the owner decides.", NB,
       {"deal_version": _ver, "reason": S(type=STR)}, ["deal_version", "reason"]),
    _f("record_confirmation", "Record one person's clear spoken answer to your question whether they agree to the deal just read back.", BL,
       {"party": _party, "deal_version": _ver, "answer": _yesno}, ["party", "deal_version", "answer"]),
    _f("commit_deal", "Write the deal to both ledgers. Only after both people said yes to this version.", BL, {"deal_version": _ver}, ["deal_version"]),
    _f("send_receipts", "Send each person their receipt, in their language.", NB, {"deal_id": S(type=STR)}, ["deal_id"]),
    _f("undo_entry", "Reverse a recorded deal, when one of the two asks for it.", BL,
       {"deal_id": S(type=STR), "reason": S(type=STR)}, ["deal_id", "reason"]),
]
