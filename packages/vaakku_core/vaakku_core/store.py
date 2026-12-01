"""SQL over an asyncpg connection or pool. The only module in vaakku_core that does I/O.

Every rule decision goes through rules.py, so tools, commit and agents share one implementation.
"""
import json
from datetime import date, timedelta
from decimal import Decimal

from . import ledger, rules
from .dates import today_ist
from .state import Check


class CommitRefused(Exception):
    def __init__(self, reason: str, checks: list[Check] | None = None):
        super().__init__(reason)
        self.reason, self.checks = reason, checks or []


async def items(c, business_id):
    return [dict(r, id=str(r["id"])) for r in await c.fetch(
        "select id,name,aliases,unit from items where business_id=$1", business_id)]


async def outstanding(c, business_id, party_id) -> int:
    """What a customer owes: AR sub-ledger balance."""
    return int(await c.fetchval(
        """select coalesce(sum(l.debit_paise-l.credit_paise),0) from journal_lines l
           join accounts a on a.id=l.account_id where a.business_id=$1 and a.code='1100' and l.party_id=$2""",
        business_id, party_id))


async def run_checks(c, *, seller_business_id, buyer_business_id, buyer_party_id, item_id, base_quantity, total, due_date,
                     quantity, rate_paise, deal_id=None, today: date | None = None, lock=False) -> list[Check]:
    today = today or today_ist()
    available = await c.fetchval("select quantity from stock_levels where business_id=$1 and item_id=$2" +
                                 (" for update" if lock else ""), seller_business_id, item_id)
    policy = await c.fetchrow("select limit_paise,max_days from credit_policies where business_id=$1 and party_id=$2" +
                              (" for update" if lock else ""), seller_business_id, buyer_party_id)
    owed = await outstanding(c, seller_business_id, buyer_party_id)
    dup = await c.fetchrow(
        """select id,committed_at,total_paise from deals where seller_business_id=$1 and buyer_business_id=$2 and item_id=$3
           and quantity=$4 and rate_paise=$5 and state='COMMITTED' and committed_at>now()-$6::interval
           and ($7::uuid is null or id<>$7::uuid) order by committed_at desc limit 1""",
        seller_business_id, buyer_business_id, item_id, quantity, rate_paise,
        timedelta(minutes=rules.DUPLICATE_WINDOW_MIN), deal_id)
    similar = {"deal_id": str(dup["id"]), "total_paise": dup["total_paise"],
               "committed_at": dup["committed_at"].isoformat()} if dup else None
    return [rules.stock(Decimal(base_quantity), available if available is not None else Decimal(0)),
            rules.credit(owed, total, policy["limit_paise"] if policy else None, (due_date - today).days,
                         policy["max_days"] if policy else None),
            rules.duplicate(similar), rules.past_due(due_date, today)]


async def upsert_deal(c, deal_id, *, session_id, seller_business_id, buyer_business_id, item_id, quantity, unit, base_quantity,
                      rate_paise, total, due_date, version, state, mode, low_confidence):
    return str(await c.fetchval(
        """insert into deals(id,session_id,seller_business_id,buyer_business_id,item_id,quantity,unit,base_quantity,rate_paise,
             total_paise,due_date,version,state,mode,low_confidence) values($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15)
           on conflict(id) do update set item_id=$5,quantity=$6,unit=$7,base_quantity=$8,rate_paise=$9,total_paise=$10,
             due_date=$11,version=$12,state=$13,low_confidence=$15 returning id""",
        deal_id, session_id, seller_business_id, buyer_business_id, item_id, quantity, unit, base_quantity, rate_paise,
        total, due_date, version, state, mode, low_confidence))


async def add_confirmation(c, deal_id, version, party, answer, method, clip_uri, language):
    await c.execute(
        """insert into deal_confirmations(deal_id,deal_version,party,answer,method,clip_gcs_uri,language)
           values($1,$2,$3,$4,$5,$6,$7) on conflict(deal_id,deal_version,party) do nothing""",
        deal_id, version, party, answer, method, clip_uri, language)


async def request_approval(c, deal_id, version, reason, summary=None):
    return str(await c.fetchval(
        """insert into approvals(deal_id,deal_version,reason,summary) values($1,$2,$3,$4)
           on conflict(deal_id,deal_version) do update set reason=excluded.reason returning id""",
        deal_id, version, reason, summary))


async def decide_approval(c, approval_id, user_id, decision, note=None):
    """Only an owner of the selling business may decide. Returns the row, or None if not permitted or already decided."""
    return await c.fetchrow(
        """update approvals a set decision=$3,decided_at=now(),decided_by_user_id=$2,note=$4 from deals d
           where a.id=$1 and d.id=a.deal_id and (a.decision is null or a.decision='timeout')
             and d.version=a.deal_version and $3 in('approved','rejected')
             and exists(select from memberships m where m.business_id=d.seller_business_id and m.user_id=$2 and m.role='owner')
           returning a.id,a.deal_id,a.deal_version,a.decision,a.note,d.session_id,d.seller_business_id""",
        approval_id, user_id, decision, note)


async def _accounts(c, business_id):
    await c.executemany("insert into accounts(business_id,code,name,type) values($1,$2,$3,$4) on conflict do nothing",
                        [(business_id, *a) for a in ledger.ACCOUNTS])
    return {r["code"]: r["id"] for r in await c.fetch("select code,id from accounts where business_id=$1", business_id)}


async def post(c, entry: ledger.Entry, deal_id, memo, reverses=None) -> str:
    acc = await _accounts(c, entry.business_id)
    eid = await c.fetchval("insert into journal_entries(business_id,deal_id,kind,memo,reverses_entry_id) values($1,$2,$3,$4,$5) returning id",
                           entry.business_id, deal_id, entry.kind, memo, reverses)
    await c.executemany("insert into journal_lines(entry_id,account_id,party_id,debit_paise,credit_paise) values($1,$2,$3,$4,$5)",
                        [(eid, acc[x.account], x.party_id, x.debit, x.credit) for x in entry.lines])
    return str(eid)


async def _party(c, business_id, counterparty_id):
    """business_id's view of the counterparty, created if this is their first deal."""
    pid = await c.fetchval("select id from parties where business_id=$1 and counterparty_business_id=$2", business_id, counterparty_id)
    return pid or await c.fetchval(
        """insert into parties(business_id,counterparty_business_id,display_name,language,claimed)
           select $1,id,name,default_language,claimed from businesses where id=$2 returning id""", business_id, counterparty_id)


async def _move(c, business_id, item_id, delta, deal_id, reverses=None):
    await c.execute("insert into stock_movements(business_id,item_id,delta,deal_id,reverses_movement_id) values($1,$2,$3,$4,$5)",
                    business_id, item_id, delta, deal_id, reverses)
    await c.execute("""insert into stock_levels(business_id,item_id,quantity) values($1,$2,$3)
                       on conflict(business_id,item_id) do update set quantity=stock_levels.quantity+$3""", business_id, item_id, delta)


async def _buyer_item(c, buyer_business_id, seller_item_id):
    return await c.fetchval("""insert into items(business_id,name,aliases,unit) select $1,name,aliases,unit from items where id=$2
                               on conflict(business_id,name) do update set unit=items.unit returning id""", buyer_business_id, seller_item_id)


async def commit_deal(pool, deal_id, version, today: date | None = None) -> dict:
    """The whole write, in one transaction. Believes only the database, never the caller. Idempotent on deal_id."""
    async with pool.acquire() as c, c.transaction():
        d = await c.fetchrow("select * from deals where id=$1 for update", deal_id)
        if not d:
            raise CommitRefused("no_such_deal")
        if d["state"] == "COMMITTED":
            return await _recorded(c, d, True)
        if d["state"] == "REVERSED":
            raise CommitRefused("reversed")
        if d["version"] != version:
            raise CommitRefused("stale_version")
        rows = await c.fetch("select party,answer from deal_confirmations where deal_id=$1 and deal_version=$2", deal_id, version)
        if {r["party"] for r in rows if r["answer"] == "yes"} != {"seller", "buyer"}:
            raise CommitRefused("missing_confirmation")
        buyer_party = await _party(c, d["seller_business_id"], d["buyer_business_id"])
        seller_party = await _party(c, d["buyer_business_id"], d["seller_business_id"])
        # Serialise commits against this customer so two deals cannot both fit under one credit limit.
        await c.execute("select pg_advisory_xact_lock(hashtextextended($1,0))", str(buyer_party))
        checks = await run_checks(c, seller_business_id=d["seller_business_id"], buyer_business_id=d["buyer_business_id"],
                                  buyer_party_id=buyer_party, item_id=d["item_id"], base_quantity=d["base_quantity"],
                                  total=d["total_paise"], due_date=d["due_date"], quantity=d["quantity"], rate_paise=d["rate_paise"],
                                  deal_id=deal_id, today=today, lock=True)
        approved = await c.fetchval("""select true from approvals where deal_id=$1 and deal_version=$2 and decision='approved'
                                       and decided_by_user_id is not null""", deal_id, version) or False
        if not rules.allowed(checks, approved):
            raise CommitRefused("check_failed", checks)
        for e in ledger.deal_entries(str(d["seller_business_id"]), str(d["buyer_business_id"]), str(buyer_party), str(seller_party), d["total_paise"]):
            await post(c, e, deal_id, f"deal {deal_id}")
        buyer_item = await _buyer_item(c, d["buyer_business_id"], d["item_id"])
        await _move(c, d["seller_business_id"], d["item_id"], -d["base_quantity"], deal_id)
        await _move(c, d["buyer_business_id"], buyer_item, d["base_quantity"], deal_id)
        await c.execute("insert into reminders(deal_id,due_date) values($1,$2) on conflict do nothing", deal_id, d["due_date"])
        await c.execute("update deals set state='COMMITTED',committed_at=now() where id=$1", deal_id)
        await audit(c, "gateway", "deal.committed", str(deal_id), {"version": version, "approved": approved})
        return await _recorded(c, d, False)


async def _recorded(c, d, already):
    e = await c.fetch("select id,kind from journal_entries where deal_id=$1 and kind in('sale','purchase')", d["id"])
    return {"committed": True, "already_committed": already, "deal_id": str(d["id"]), "total_paise": d["total_paise"],
            "due_date": d["due_date"].isoformat(), "entry_ids": {r["kind"]: str(r["id"]) for r in e}}


async def undo(pool, deal_id, actor: str, reason: str) -> dict:
    async with pool.acquire() as c, c.transaction():
        d = await c.fetchrow("select * from deals where id=$1 for update", deal_id)
        if not d or d["state"] not in ("COMMITTED", "REVERSED"):
            return {"reversed": False, "reason": "not_committed"}
        if d["state"] == "COMMITTED":
            for e in await c.fetch("select * from journal_entries where deal_id=$1 and kind in('sale','purchase')", deal_id):
                lines = await c.fetch("""select a.code,l.party_id,l.debit_paise,l.credit_paise from journal_lines l
                                         join accounts a on a.id=l.account_id where entry_id=$1""", e["id"])
                orig = ledger.Entry(str(e["business_id"]), e["kind"], tuple(
                    ledger.Line(x["code"], x["debit_paise"], x["credit_paise"], x["party_id"]) for x in lines))
                await post(c, ledger.reversal(orig), deal_id, reason, e["id"])
            for m in await c.fetch("select * from stock_movements where deal_id=$1 and reverses_movement_id is null", deal_id):
                await _move(c, m["business_id"], m["item_id"], -m["delta"], deal_id, m["id"])
            await c.execute("update reminders set status='cancelled' where deal_id=$1", deal_id)
            await c.execute("update deals set state='REVERSED',reversed_at=now() where id=$1", deal_id)
            await audit(c, actor, "deal.reversed", str(deal_id), {"reason": reason})
        ids = await c.fetch("select id from journal_entries where deal_id=$1 and kind='reversal'", deal_id)
        return {"reversed": True, "deal_id": str(deal_id), "reversal_entry_ids": [str(r["id"]) for r in ids]}


async def audit(c, actor, action, subject, detail):
    await c.execute("insert into audit_log(actor,action,subject,detail) values($1,$2,$3,$4)", actor, action, subject, json.dumps(detail, default=str))


async def log_tool(c, session_id, deal_id, version, tool, args, result, latency_ms):
    await c.execute("insert into tool_calls(session_id,deal_id,deal_version,tool,args,result,latency_ms) values($1,$2,$3,$4,$5,$6,$7)",
                    session_id, deal_id, version, tool, json.dumps(args, default=str), json.dumps(result, default=str), latency_ms)


async def deal_view(c, deal_id, business_id):
    d = await c.fetchrow(
        """select d.*,i.name item,sb.name seller_name,bb.name buyer_name,sb.default_language seller_language,
             bb.default_language buyer_language from deals d join items i on i.id=d.item_id
           join businesses sb on sb.id=d.seller_business_id join businesses bb on bb.id=d.buyer_business_id
           where d.id=$1 and $2::uuid in(d.seller_business_id,d.buyer_business_id)""", deal_id, business_id)
    if not d:
        return None
    entries = await c.fetch(
        """select e.id,e.kind,e.created_at,a.code,a.name,l.debit_paise,l.credit_paise from journal_entries e
           join journal_lines l on l.entry_id=e.id join accounts a on a.id=l.account_id
           where e.deal_id=$1 and e.business_id=$2 order by e.created_at,a.code""", deal_id, business_id)
    confs = await c.fetch("select party,answer,method,clip_gcs_uri,language,deal_version,created_at from deal_confirmations where deal_id=$1 order by created_at", deal_id)
    return {"deal": dict(d), "entries": [dict(e) for e in entries], "confirmations": [dict(x) for x in confs]}


# Read-only reporting, used by ledger_agent. Always scoped to one business.
async def balances(c, business_id):
    return [dict(r) for r in await c.fetch(
        """select p.display_name party,sum(case when a.code='1100' then l.debit_paise-l.credit_paise else 0 end)::bigint owes_us_paise,
             sum(case when a.code='2100' then l.credit_paise-l.debit_paise else 0 end)::bigint we_owe_paise
           from journal_lines l join accounts a on a.id=l.account_id join parties p on p.id=l.party_id
           where a.business_id=$1 group by 1 order by 2 desc""", business_id)]


async def deals_between(c, business_id, start: date, end: date):
    return [dict(r) for r in await c.fetch(
        """select i.name item,d.quantity,d.unit,d.rate_paise,d.total_paise,d.due_date,d.state,d.committed_at,
             case when d.seller_business_id=$1 then 'sold' else 'bought' end direction,
             case when d.seller_business_id=$1 then bb.name else sb.name end counterparty
           from deals d join items i on i.id=d.item_id join businesses sb on sb.id=d.seller_business_id
           join businesses bb on bb.id=d.buyer_business_id where $1 in(d.seller_business_id,d.buyer_business_id)
           and d.state in('COMMITTED','REVERSED') and (d.committed_at at time zone 'Asia/Kolkata')::date between $2 and $3
           order by d.committed_at desc limit 200""", business_id, start, end)]


async def overdue(c, business_id, today: date | None = None):
    return [dict(r) for r in await c.fetch(
        """select bb.name party,d.total_paise,d.due_date,d.id deal_id from deals d join reminders r on r.deal_id=d.id
           join businesses bb on bb.id=d.buyer_business_id where d.seller_business_id=$1 and d.state='COMMITTED'
           and d.due_date<$2 and r.status not in('paid','cancelled') order by d.due_date""", business_id, today or today_ist())]


async def stock_levels(c, business_id):
    return [dict(r) for r in await c.fetch(
        "select i.name item,s.quantity,i.unit from stock_levels s join items i on i.id=s.item_id where s.business_id=$1 order by 1", business_id)]
