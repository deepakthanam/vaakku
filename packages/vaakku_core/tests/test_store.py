"""Against a real Postgres (TEST_DATABASE_URL, database is wiped). Concurrency, idempotency and the DB-level guards."""
import asyncio
import os
import sys
import uuid
from datetime import date
from decimal import Decimal
from pathlib import Path

import asyncpg
import pytest

from vaakku_core import store

URL = os.environ.get("TEST_DATABASE_URL")
pytestmark = pytest.mark.skipif(not URL, reason="TEST_DATABASE_URL not set")
sys.path.insert(0, str(Path(__file__).parents[3] / "db"))
I = "00000000-0000-4000-8000-0000000000"
SELLER, RAVI, BABU, ONION = I + "a1", I + "b1", I + "b2", I + "d1"
OWNER, STAFF = "00000000-0000-4000-8000-000000000001", "00000000-0000-4000-8000-000000000002"
TODAY, DUE = date(2026, 12, 1), date(2026, 12, 4)


def db(fn):
    async def go():
        import reset
        await reset.reset(URL)
        pool = await asyncpg.create_pool(URL)
        try: await fn(pool)
        finally: await pool.close()
    def test(): asyncio.run(go())
    test.__name__ = fn.__name__
    return test


async def deal(pool, buyer=RAVI, qty=50, rate=4200, yes=("seller", "buyer"), version=1):
    sid = await pool.fetchval("insert into sessions(mode,seller_business_id,buyer_business_id) values('counter',$1,$2) returning id", SELLER, buyer)
    did = await store.upsert_deal(pool, str(uuid.uuid4()), session_id=sid, seller_business_id=SELLER, buyer_business_id=buyer, item_id=ONION,
                                  quantity=Decimal(qty), unit="kg", base_quantity=Decimal(qty), rate_paise=rate, total=qty * rate,
                                  due_date=DUE, version=version, state="CONFIRMING", mode="counter", low_confidence=[])
    for p in yes: await store.add_confirmation(pool, did, version, p, "yes", "voice_directed", "gs://c", "ml")
    return did


async def counts(pool):
    return (await pool.fetchval("select count(*) from journal_entries where kind<>'opening'"),
            await pool.fetchval("select count(*) from stock_movements"), await pool.fetchval("select count(*) from reminders"))


@db
async def test_commit_writes_everything_once(pool):
    d = await deal(pool)
    rs = await asyncio.gather(*(store.commit_deal(pool, d, 1, TODAY) for _ in range(8)))
    assert sum(not r["already_committed"] for r in rs) == 1 and len({str(r["entry_ids"]) for r in rs}) == 1
    assert await counts(pool) == (2, 2, 1)
    assert await pool.fetchval("select quantity from stock_levels where business_id=$1 and item_id=$2", SELLER, ONION) == 450
    assert await store.outstanding(pool, SELLER, I + "c1") == 400000 + 210000
    b = await store.balances(pool, RAVI)
    assert b[0]["we_owe_paise"] == 210000


@db
async def test_undo_reverses_exactly_and_once(pool):
    before = await store.outstanding(pool, SELLER, I + "c1")
    d = await deal(pool); await store.commit_deal(pool, d, 1, TODAY)
    rs = await asyncio.gather(*(store.undo(pool, d, "user:x", "mistake") for _ in range(5)))
    assert all(len(r["reversal_entry_ids"]) == 2 for r in rs)
    assert await counts(pool) == (4, 4, 1)
    assert await store.outstanding(pool, SELLER, I + "c1") == before
    assert await pool.fetchval("select quantity from stock_levels where business_id=$1 and item_id=$2", SELLER, ONION) == 500
    assert await pool.fetchval("select status from reminders") == "cancelled"
    with pytest.raises(store.CommitRefused): await store.commit_deal(pool, d, 1, TODAY)


@pytest.mark.parametrize("yes", [(), ("seller",), ("buyer",)])
def test_one_sided_claim_writes_nothing(yes):
    @db
    async def inner(pool):
        d = await deal(pool, yes=yes)
        with pytest.raises(store.CommitRefused) as e: await store.commit_deal(pool, d, 1, TODAY)
        assert e.value.reason == "missing_confirmation" and await counts(pool) == (0, 0, 0)
    inner()


@db
async def test_yes_to_old_version_does_not_count(pool):
    d = await deal(pool)
    await pool.execute("update deals set quantity=15,base_quantity=15,total_paise=63000,version=2 where id=$1", d)
    for v in (1, 2):
        with pytest.raises(store.CommitRefused): await store.commit_deal(pool, d, v, TODAY)
    assert await counts(pool) == (0, 0, 0)


@db
async def test_over_limit_needs_owner(pool):
    d = await deal(pool, BABU, 100)
    with pytest.raises(store.CommitRefused) as e: await store.commit_deal(pool, d, 1, TODAY)
    assert [c.name for c in e.value.checks if not c.ok] == ["credit"]
    a = await store.request_approval(pool, d, 1, "over limit")
    assert await store.decide_approval(pool, a, STAFF, "approved") is None
    assert await store.decide_approval(pool, a, OWNER, "approved") is not None
    assert (await store.commit_deal(pool, d, 1, TODAY))["committed"]


@db
async def test_two_deals_cannot_share_one_limit(pool):
    ds = [await deal(pool, BABU, 40, 4200 + i) for i in range(3)]   # each fits alone (1,680 under a headroom of 1,800)
    rs = await asyncio.gather(*(store.commit_deal(pool, d, 1, TODAY) for d in ds), return_exceptions=True)
    assert sum(isinstance(r, dict) for r in rs) == 1


@db
async def test_stock_and_duplicate_rechecked(pool):
    with pytest.raises(store.CommitRefused): await store.commit_deal(pool, await deal(pool, RAVI, 501, 100), 1, TODAY)
    await store.commit_deal(pool, await deal(pool), 1, TODAY)
    with pytest.raises(store.CommitRefused) as e: await store.commit_deal(pool, await deal(pool), 1, TODAY)
    assert [c.name for c in e.value.checks if not c.ok] == ["duplicate"]


@db
async def test_database_guards_hold_without_the_code(pool):
    async def refuses(sql, *a):
        with pytest.raises(asyncpg.PostgresError): await pool.execute(sql, *a)
    acc = await pool.fetchval("select id from accounts where business_id=$1 and code='1100'", SELLER)
    # unbalanced entry
    with pytest.raises(asyncpg.PostgresError):
        async with pool.acquire() as c, c.transaction():
            e = await c.fetchval("insert into journal_entries(business_id,kind) values($1,'opening') returning id", SELLER)
            await c.execute("insert into journal_lines(entry_id,account_id,debit_paise) values($1,$2,100)", e, acc)
    # sale without both yeses
    one = await deal(pool, yes=("seller",))
    await refuses("insert into journal_entries(business_id,deal_id,kind) values($1,$2,'sale')", SELLER, one)
    await refuses("insert into journal_entries(business_id,kind) values($1,'sale')", SELLER)
    # append-only, immutable, no silent term change
    for t in ("journal_entries", "journal_lines"):
        await refuses(f"delete from {t}"); await refuses(f"update {t} set id=id")
    await refuses("update deals set quantity=1 where id=$1", one)
    d = await deal(pool); await store.commit_deal(pool, d, 1, TODAY)
    await refuses("update deals set quantity=1,version=9 where id=$1", d)
    await refuses("update deals set state='CHECKED' where id=$1", d)
    await refuses("insert into deal_confirmations(deal_id,deal_version,party,answer,method,clip_gcs_uri) values($1,1,'seller','yes','tap','')", d)
    assert await counts(pool) == (2, 2, 1)
