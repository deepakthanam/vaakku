"""Drop, migrate and seed the database in DATABASE_URL. Refuses a non-local host unless --yes-cloud is passed."""
import asyncio
import os
import pathlib
import sys
from urllib.parse import urlparse

import asyncpg

HERE = pathlib.Path(__file__).parent


async def reset(url: str):
    c = await asyncpg.connect(url)
    await c.execute("drop schema public cascade; create schema public")
    for f in sorted((HERE / "migrations").glob("*.sql")):
        await c.execute(f.read_text("utf-8"))
    await c.execute((HERE / "seed.sql").read_text("utf-8"))
    await c.close()


if __name__ == "__main__":
    url = os.environ["DATABASE_URL"]
    if urlparse(url).hostname not in ("localhost", "127.0.0.1") and "--yes-cloud" not in sys.argv:
        sys.exit("refusing to wipe a non-local database without --yes-cloud")
    asyncio.run(reset(url))
    print("reset done")
