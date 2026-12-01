"""Connections to everything outside: Postgres, Firestore, Pub/Sub, Storage, FCM, Trace. Nothing here blocks audio."""
import asyncio
import datetime as dt
import json
import logging
import os
import pathlib
import uuid

import asyncpg

from .config import cfg

log = logging.getLogger("vaakku.infra")
pool: asyncpg.Pool | None = None
_fs = _pub = _gcs = None
DEV_CLIPS = pathlib.Path(os.environ.get("DEV_CLIP_DIR", "sim/out/clips"))


async def connect_db():
    global pool
    if cfg.database_url:
        pool = await asyncpg.create_pool(cfg.database_url, min_size=1, max_size=8, statement_cache_size=0 if cfg.dev else 100)
    else:
        from google.cloud.sql.connector import create_async_connector
        connector = await create_async_connector()

        async def getconn(*_, **__):
            return await connector.connect_async(cfg.sql_instance, "asyncpg", user=cfg.db_user, password=cfg.db_password, db="vaakku")
        pool = await asyncpg.create_pool(min_size=1, max_size=8, connect=getconn)
    return pool


def firestore():
    global _fs
    if _fs is None:
        from google.cloud.firestore import AsyncClient
        _fs = AsyncClient(project=os.environ.get("FIREBASE_PROJECT_ID") or cfg.project)
    return _fs


def firebase():
    import firebase_admin
    if not firebase_admin._apps:
        firebase_admin.initialize_app(options={"projectId": cfg.project})
    return firebase_admin


class LiveDoc:
    """Ordered, coalescing Firestore writer for one session. Callers never wait on it."""

    def __init__(self, session_id: str):
        self.id, self.n, self.c = session_id, 0, 0
        self.pending: dict = {}
        self.q: asyncio.Queue = asyncio.Queue()
        self.task = asyncio.create_task(self._run())
        self.ref = firestore().collection("sessions").document(session_id)

    def update(self, **kw):
        fresh = not self.pending
        self.pending.update(kw)
        if fresh:
            self.q.put_nowait(("doc", None, None))

    def action(self, n=None, **kw) -> int:
        if n is None:
            self.n += 1
            n = self.n
        self.q.put_nowait(("actions", n, {"n": n, **kw}))
        return n

    def caption(self, n=None, **kw) -> int:
        if n is None:
            self.c += 1
            n = self.c
        self.q.put_nowait(("captions", n, {"n": n, "at": dt.datetime.now(dt.timezone.utc), **kw}))
        return n

    async def _run(self):
        while True:
            kind, n, data = await self.q.get()
            try:
                if kind == "doc":
                    data, self.pending = self.pending, {}
                    await self.ref.set({**data, "updated_at": dt.datetime.now(dt.timezone.utc)}, merge=True)
                else:
                    await self.ref.collection(kind).document(f"{n:05d}").set(data, merge=True)
            except Exception as e:
                log.warning("firestore write failed: %s", str(e)[:200])
            finally:
                self.q.task_done()

    async def close(self):
        """Flush, then delete the captions: transcripts are never retained."""
        try:
            await asyncio.wait_for(self.q.join(), 10)
        except asyncio.TimeoutError:
            pass
        self.task.cancel()
        try:
            async for d in self.ref.collection("captions").list_documents():
                await d.delete()
        except Exception as e:
            log.warning("caption cleanup failed: %s", str(e)[:200])


def publish(event_type: str, /, **data):
    global _pub
    body = {"type": event_type, "at": dt.datetime.now(dt.timezone.utc).isoformat(), **data}
    log.info("event %s", json.dumps(body, default=str))
    try:
        if _pub is None:
            from google.cloud import pubsub_v1
            _pub = pubsub_v1.PublisherClient()
        f = _pub.publish(_pub.topic_path(cfg.project, cfg.topic), json.dumps(body, default=str).encode(), type=event_type)
        f.add_done_callback(lambda f: f.exception() and log.error("publish %s failed: %s", event_type, f.exception()))
    except Exception as e:
        log.error("publish failed: %s", e)


def _bucket():
    global _gcs
    if _gcs is None:
        from google.cloud import storage
        _gcs = storage.Client(project=cfg.project)
    return _gcs.bucket(cfg.clips_bucket)


async def save_clip(session_id: str, party: str, version: int, data: bytes) -> str:
    name = f"{session_id}/v{version}-{party}-{uuid.uuid4().hex[:8]}.wav"
    if not cfg.clips_bucket:
        if not cfg.dev:
            raise RuntimeError("CLIPS_BUCKET is not set")
        p = DEV_CLIPS / name
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(data)
        return f"file://{p.as_posix()}"
    await asyncio.to_thread(lambda: _bucket().blob(name).upload_from_string(data, content_type="audio/wav", timeout=10))
    return f"gs://{cfg.clips_bucket}/{name}"


async def signed_url(uri: str) -> str | None:
    if not uri.startswith("gs://"):
        return None

    def go():
        import google.auth
        from google.auth.transport.requests import Request
        cred, _ = google.auth.default(scopes=["https://www.googleapis.com/auth/cloud-platform"])
        cred.refresh(Request())
        blob = _bucket().blob(uri.split("/", 3)[3])
        return blob.generate_signed_url(version="v4", expiration=dt.timedelta(minutes=10), method="GET",
                                        service_account_email=cred.service_account_email, access_token=cred.token)
    return await asyncio.to_thread(go)


async def push(user_ids, title: str, body: str, data: dict, urgent=False):
    """FCM to every device of these users. Returns the number delivered to FCM."""
    rows = await pool.fetch("select fcm_tokens from users where id=any($1::uuid[])", user_ids)
    tokens = [x for r in rows for x in r["fcm_tokens"]]
    if not tokens:
        return 0

    def go():
        from firebase_admin import messaging as m
        firebase()
        msg = m.MulticastMessage(tokens=tokens, notification=m.Notification(title=title, body=body),
                                 data={k: str(v) for k, v in data.items()},
                                 android=m.AndroidConfig(priority="high" if urgent else "normal"))
        return m.send_each_for_multicast(msg).success_count
    try:
        return await asyncio.to_thread(go)
    except Exception as e:
        log.warning("fcm failed: %s", str(e)[:200])
        return 0


def tracer():
    from opentelemetry import trace
    return trace.get_tracer("vaakku")


def setup_trace():
    if not os.environ.get("K_SERVICE"):
        return
    from opentelemetry import trace
    from opentelemetry.exporter.cloud_trace import CloudTraceSpanExporter
    from opentelemetry.sdk.trace import TracerProvider
    from opentelemetry.sdk.trace.export import BatchSpanProcessor
    p = TracerProvider()
    p.add_span_processor(BatchSpanProcessor(CloudTraceSpanExporter(project_id=cfg.project)))
    trace.set_tracer_provider(p)


async def warm():
    """Everything slow to import or connect happens here, off the event loop, before any audio arrives."""
    def go():
        global _pub
        if cfg.clips_bucket:
            _bucket().exists()
        from google.cloud import pubsub_v1
        _pub = pubsub_v1.PublisherClient()
        firebase()
        from . import agents_client, live
        agents_client.warm()
        for loc in (cfg.live_location, cfg.translate_location, cfg.text_location):
            live.client(loc)
    try:
        await asyncio.to_thread(go)
        await firestore().collection("sessions").document("_warm").get()
        from . import agents_client
        await agents_client.verify("Pachaas kilo pyaaz, bayalis rupaye.", {"today": "2026-12-01", "quantity": 50, "rate_inr": 42, "due_date": ""})
    except Exception as e:
        log.warning("warm-up incomplete: %s", str(e)[:200])


async def lag_monitor():
    """A stalled event loop bunches speech and ruins latency, so it is always reported, with the stack that caused it."""
    import sys
    import threading
    import time
    import traceback
    beat, main = [time.monotonic()], threading.get_ident()

    def watch():
        reported = 0.0
        while True:
            time.sleep(0.1)
            if time.monotonic() - beat[0] > 0.4 and reported != beat[0]:
                reported = beat[0]
                st = traceback.extract_stack(sys._current_frames()[main])
                log.warning("event loop stalled at: %s", " < ".join(f"{x.filename[-40:]}:{x.lineno} {x.name}" for x in st[::-1][:9]))
    threading.Thread(target=watch, daemon=True).start()
    while True:
        await asyncio.sleep(0.05)
        if (d := time.monotonic() - beat[0]) > 0.3:
            log.warning("event loop stall lasted %d ms", d * 1000)
        beat[0] = time.monotonic()
