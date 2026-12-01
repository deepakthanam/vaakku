"""Pub/Sub push, Cloud Tasks and Cloud Scheduler handlers. Cloud Run IAM admits only the pusher service account."""
import asyncio
import base64
import datetime as dt
import json
import logging
import os
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request

from vaakku_core import receipts
from vaakku_core.dates import IST, today_ist
from vaakku_gateway import infra
from vaakku_gateway.config import cfg
from vaakku_gateway.session_names import ITEM_NAMES

logging.basicConfig(level=logging.INFO, format="%(levelname)s %(name)s %(message)s")
log = logging.getLogger("vaakku.worker")


@asynccontextmanager
async def lifespan(_):
    await infra.connect_db()
    yield
    await infra.pool.close()


app = FastAPI(lifespan=lifespan, docs_url=None, redoc_url=None, openapi_url=None)


async def deal(deal_id):
    return await infra.pool.fetchrow(
        """select d.*,i.name item,sb.name seller_name,bb.name buyer_name,s.seller_language,s.buyer_language from deals d join items i on i.id=d.item_id
           join businesses sb on sb.id=d.seller_business_id join businesses bb on bb.id=d.buyer_business_id join sessions s on s.id=d.session_id
           where d.id=$1""", deal_id)


async def tell(d, kind, on_date=dt.date(2000, 1, 1), sides=("seller", "buyer")):
    """Each side in their own language, once."""
    out = {}
    for side in sides:
        biz, other = d[f"{side}_business_id"], d["buyer_name" if side == "seller" else "seller_name"]
        row = await infra.pool.fetchrow("insert into notifications(deal_id,kind,business_id,on_date) values($1,$2,$3,$4) on conflict do nothing returning kind",
                                        d["id"], kind, biz, on_date)
        if not row:
            out[side] = "already"
            continue
        users = await infra.pool.fetch("select m.user_id,u.language from memberships m join users u on u.id=m.user_id where m.business_id=$1", biz)
        n = 0
        for u in users:
            text = receipts.text("reminder" if kind == "overdue" else kind, u["language"], other=other, total_paise=d["total_paise"], item=d["item"],
                                 item_names=ITEM_NAMES.get(d["item"]), quantity=d["quantity"], unit=d["unit"], rate_paise=d["rate_paise"], due=d["due_date"])
            n += await infra.push([u["user_id"]], "Vaakku", text, {"type": "receipt" if kind == "reversed" else kind, "deal_id": d["id"], "business_id": biz})
        await infra.pool.execute("update notifications set delivered=$5 where deal_id=$1 and kind=$2 and business_id=$3 and on_date=$4", d["id"], kind, biz, on_date, n)
        out[side] = n
    log.info("told %s %s %s", kind, d["id"], out)
    return out


def _tasks():
    from google.cloud import tasks_v2
    c = tasks_v2.CloudTasksClient()
    return tasks_v2, c, c.queue_path(cfg.project, cfg.region, "reminders")


async def schedule_reminder(d):
    """09:00 in India on the due date. Cloud Tasks allows at most 30 days ahead; later ones are picked up by the daily sweep."""
    when = dt.datetime.combine(d["due_date"], dt.time(9), IST)
    now = dt.datetime.now(IST)
    if when > now + dt.timedelta(days=29):
        return None
    when = max(when, now + dt.timedelta(seconds=30))

    def go():
        from google.api_core.exceptions import AlreadyExists
        from google.protobuf.timestamp_pb2 import Timestamp
        t, c, q = _tasks()
        ts = Timestamp()
        ts.FromDatetime(when.astimezone(dt.timezone.utc).replace(tzinfo=None))
        name = f"{q}/tasks/remind-{d['id']}"
        try:
            c.create_task(parent=q, task=t.Task(name=name, schedule_time=ts, http_request=t.HttpRequest(
                url=f"{os.environ['WORKER_URL']}/tasks/remind", http_method=t.HttpMethod.POST, headers={"content-type": "application/json"},
                body=json.dumps({"deal_id": str(d["id"])}).encode(),
                oidc_token=t.OidcToken(service_account_email=os.environ["PUSHER_SA"], audience=os.environ["WORKER_URL"]))))
        except AlreadyExists:
            pass
        return name
    name = await asyncio.to_thread(go)
    await infra.pool.execute("update reminders set task_name=$2,status='scheduled' where deal_id=$1 and status='pending'", d["id"], name)
    return name


async def cancel_reminder(d):
    name = await infra.pool.fetchval("select task_name from reminders where deal_id=$1", d["id"])
    if not name:
        return

    def go():
        from google.api_core.exceptions import NotFound
        try:
            _tasks()[1].delete_task(name=name)
        except NotFound:
            pass
    await asyncio.to_thread(go)


@app.post("/pubsub")
async def pubsub(r: Request):
    e = json.loads(base64.b64decode((await r.json())["message"]["data"]))
    if e["type"] not in ("deal.committed", "deal.reversed"):
        return {"ignored": e["type"]}
    d = await deal(e["deal_id"])
    if not d:
        return {"ignored": "unknown deal"}
    # The database decides, so a late or replayed message cannot announce something that is no longer true.
    if e["type"] == "deal.committed" and d["state"] == "COMMITTED":
        await schedule_reminder(d)
        return await tell(d, "receipt")
    if e["type"] == "deal.reversed" and d["state"] == "REVERSED":
        await cancel_reminder(d)
        return await tell(d, "reversed")
    return {"ignored": "superseded"}


@app.post("/tasks/remind")
async def remind(r: Request):
    d = await deal((await r.json())["deal_id"])
    if not d or d["state"] != "COMMITTED":
        return {"skipped": True}
    out = await tell(d, "reminder")
    await infra.pool.execute("update reminders set status='sent' where deal_id=$1 and status in('pending','scheduled')", d["id"])
    return out


@app.post("/sweep")
async def sweep():
    """Daily: schedule reminders that have come within range, and re-notify unpaid deals past their day."""
    today = today_ist()
    n = 0
    for x in await infra.pool.fetch("""select d.id,d.due_date from deals d join reminders r on r.deal_id=d.id where d.state='COMMITTED'
                                       and r.status not in('paid','cancelled')"""):
        d = await deal(x["id"])
        if x["due_date"] < today:
            await tell(d, "overdue", today)
            n += 1
        else:
            await schedule_reminder(d)
    return {"overdue": n}


@app.get("/health")
async def health():
    return {"ok": await infra.pool.fetchval("select 1") == 1}
