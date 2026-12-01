"""Publish the three ADK agents to Agent Runtime and write their resource names to .env.   python agents/deploy.py

For local development no deploy is needed: the gateway runs the same agents in-process when *_AGENT is empty.
"""
import os
import pathlib
import re
import shutil
import sys
import tempfile

import agentplatform
from agentplatform.frameworks import AdkApp

ROOT = pathlib.Path(__file__).parents[1]
P, R = os.environ["GCP_PROJECT_ID"], os.environ.get("GCP_REGION", "asia-south1")
SA = f"vaakku-agents@{P}.iam.gserviceaccount.com"
work = pathlib.Path(tempfile.mkdtemp())
for src in ("agents/vaakku_agents", "packages/vaakku_core/vaakku_core"):
    shutil.copytree(ROOT / src, work / pathlib.Path(src).name, ignore=shutil.ignore_patterns("__pycache__"))
os.chdir(work)      # packaged paths must be relative
sys.path.insert(0, str(work))
from vaakku_agents import agents  # noqa: E402

client = agentplatform.Client(project=P, location=R)
env_path = ROOT / ".env"
names = {}
only = sys.argv[1:] or ["deal_verifier", "approver", "ledger_agent"]
existing = {r.api_resource.display_name: r for r in client.runtimes.list()}
for kind in only:
    cfg = {"display_name": f"vaakku-{kind}", "requirements": ["google-cloud-agentplatform[runtimes,adk]==2.10.0", "google-cloud-aiplatform", "google-adk[gcp]==2.15.1",
           "cloud-sql-python-connector[asyncpg]", "asyncpg", "tzdata", "pydantic"], "extra_packages": ["vaakku_agents", "vaakku_core"],
           "service_account": SA, "staging_bucket": f"gs://{P}-agents", "min_instances": 0, "max_instances": 1,
           "env_vars": {"GCP_PROJECT_ID": P, "TEXT_LOCATION": "global", "TEXT_MODEL": os.environ.get("TEXT_MODEL", "gemini-3.8-flash"),
                        "SQL_INSTANCE": f"{P}:{R}:vaakku-db"}}
    if kind != "deal_verifier":      # the verifier sees a transcript and nothing else; it gets no database access
        cfg["env_vars"]["DB_RO_PASSWORD"] = {"secret": "db-ro-password", "version": "latest"}
    app = AdkApp(agent=getattr(agents, kind)())
    old = existing.get(cfg["display_name"])
    r = client.runtimes.update(name=old.api_resource.name, agent=app, config=cfg) if old else client.runtimes.create(agent=app, config=cfg)
    names[kind] = r.api_resource.name
    print(kind, names[kind], flush=True)
key = {"deal_verifier": "VERIFIER_AGENT", "approver": "APPROVER_AGENT", "ledger_agent": "LEDGER_AGENT"}
text = env_path.read_text("utf-8") if env_path.exists() else ""
for k, n in names.items():
    text = re.sub(rf"^#?{key[k]}_DEPLOYED=.*\n?", "", text, flags=re.M) + f"{key[k]}_DEPLOYED={n}\n"
env_path.write_text(text, "utf-8")
