"""Migrate and seed Cloud SQL through the connector.  python infra/cloud_db.py init   |   reset --yes   |   check

init refuses if the schema already exists. reset drops everything and reseeds, for rehearsals.
"""
import asyncio
import os
import pathlib
import secrets
import subprocess
import sys

import asyncpg
from google.cloud.sql.connector import create_async_connector

ROOT = pathlib.Path(__file__).parents[1]
P = os.environ["GCP_PROJECT_ID"]
R = os.environ.get("GCP_REGION", "asia-south1")
GCLOUD = "gcloud.cmd" if os.name == "nt" else "gcloud"


def secret(name):
    r = subprocess.run([GCLOUD, "secrets", "versions", "access", "latest", f"--secret={name}", f"--project={P}"], capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else None


def admin_password():
    pw = secret("db-admin-password")
    if not pw:
        pw = secrets.token_urlsafe(24)
        subprocess.run([GCLOUD, "secrets", "create", "db-admin-password", "--data-file=-", f"--project={P}", "--replication-policy=user-managed",
                        f"--locations={R}"], input=pw, text=True, check=True, capture_output=True)
        subprocess.run([GCLOUD, "sql", "users", "set-password", "postgres", "--instance=vaakku-db", f"--password={pw}", f"--project={P}"],
                       check=True, capture_output=True)
    return pw


async def main(cmd):
    con = await create_async_connector()

    async def login(user, pw):
        return await con.connect_async(f"{P}:{R}:vaakku-db", "asyncpg", user=user, password=pw, db="vaakku")
    if cmd in ("init", "reset"):
        c = await login("postgres", admin_password())
        exists = await c.fetchval("select to_regclass('public.deals') is not null")
        if cmd == "init" and exists:
            sys.exit("schema exists; use reset --yes")
        if cmd == "reset" and "--yes" not in sys.argv:
            sys.exit("reset wipes the cloud database; pass --yes")
        async with c.transaction():
            await c.execute("drop schema public cascade; create schema public")
            for u in ("vaakku_app", "vaakku_ro"):   # gcloud makes every user a member of cloudsqlsuperuser
                await c.execute(f"revoke cloudsqlsuperuser from {u}; alter role {u} nocreatedb nocreaterole")
            for f in sorted((ROOT / "db" / "migrations").glob("*.sql")):
                await c.execute(f.read_text("utf-8"))
            await c.execute((ROOT / "db" / "seed.sql").read_text("utf-8"))
        print("migrated and seeded")
        await c.close()
    app, ro = await login("vaakku_app", secret("db-app-password")), await login("vaakku_ro", secret("db-ro-password"))

    async def refused(c, sql):
        try:
            async with c.transaction():
                await c.execute(sql)
        except (asyncpg.InsufficientPrivilegeError, asyncpg.ReadOnlySQLTransactionError):
            return True
        return False
    bad = [s for c, s in ((app, "update journal_lines set debit_paise=1"), (app, "delete from journal_entries"), (app, "delete from deal_confirmations"),
                          (app, "truncate journal_lines"), (app, "alter table journal_entries disable trigger all"), (app, "drop table deals"),
                          (app, "create role x"), (app, "set role cloudsqlsuperuser"), (ro, "insert into users(display_name) values('x')"),
                          (ro, "set default_transaction_read_only=off; insert into users(display_name) values('x')"), (ro, "update deals set state='x'"))
           if not await refused(c, s)]
    print("deals readable by ro:", await ro.fetchval("select count(*) from deals"), "| items:", await app.fetchval("select count(*) from items"))
    await app.close(), await ro.close(), await con.close_async()
    sys.exit(f"NOT REFUSED: {bad}" if bad else "least privilege: all 11 forbidden statements refused")


asyncio.run(main(sys.argv[1]))
