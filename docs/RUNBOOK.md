# Runbook

Run from the repository root in Git Bash, with `.env` filled in and `export GCP_PROJECT_ID=vaakku-f52264 GOOGLE_CLOUD_PROJECT=vaakku-f52264`. No script changes gcloud's default project.

| Task | Command |
|---|---|
| Create cloud resources | `bash infra/setup.sh` (exits non-zero if any command failed) |
| Migrate and seed | `python infra/cloud_db.py init` |
| Verify least privilege | `python infra/cloud_db.py check` |
| **Reset data before a rehearsal** | `python infra/cloud_db.py reset --yes` (wipes the cloud database, then reseeds) |
| Deploy agents | `python agents/deploy.py` |
| Deploy gateway and worker | `VERIFIER_AGENT=... APPROVER_AGENT=... LEDGER_AGENT=... bash infra/deploy.sh` (names are in `.env` as `*_DEPLOYED`) |
| Keep it warm for the demo | prefix the previous line with `MIN_INSTANCES=1`; redeploy with 0 afterwards |
| Deploy the PWA | `cd apps/mobile && flutter build web --release --no-web-resources-cdn --dart-define-from-file=dart_defines.json`, then `firebase deploy --only hosting` |
| BigQuery views | `sed "s/PROJECT/$GCP_PROJECT_ID/g" infra/views.sql \| bq query --use_legacy_sql=false` |
| Check everything end to end | `python sim/cloud_check.py https://<gateway>` (after a reset; it expects seed balances) |
| Local gateway and scenarios | `bash sim/gateway.sh`, then `python sim/run.py happy -v` |

## Sign-in for testers

Test numbers +91 99999 00001 (owner), 00002 (staff), 00003 (Ravi), 00004 (Babu). Codes are random and only in `.env` (`TEST_PHONE_CODES`).
**The PWA is public: anyone with a code signs in as that person.** Do not put codes in slides or the repository. Delete the test numbers after judging.

## Rotate

- Database passwords: `gcloud secrets versions add db-app-password --data-file=-`, then `gcloud sql users set-password vaakku_app ...`, then redeploy the gateway and worker (and the agents for `db-ro-password`).
- Test codes: PATCH `identitytoolkit.googleapis.com/admin/v2/projects/<id>/config?updateMask=signIn.phoneNumber`.

## Stop spending

- Pause: `gcloud sql instances patch vaakku-db --activation-policy=NEVER` (the largest fixed cost; `ALWAYS` to resume) and redeploy with `MIN_INSTANCES=0`.
- Each Agent Runtime instance is created with `min_instances` 0.
- Remove everything: `gcloud projects delete vaakku-f52264`.

## Looker Studio

Create a report, add the BigQuery connector, project `vaakku-f52264`, dataset `vaakku`. `v_kpis`: scorecards for share recorded without typing and cost per deal, and
a table of language pairs. `v_latency`: time series of `p50_ms` and `p95_ms` by `day`. `v_exceptions`: stacked bar of `n` by `day` and `kind`.
