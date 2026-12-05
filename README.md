# Vaakku

**Two traders, two languages, one deal, recorded only when both say yes.**

Vaakku ("word" in Malayalam) is a voice agent for small traders in India. A Malayalam-speaking seller and a Hindi-speaking buyer bargain the
way they always do, out loud. Vaakku stays silent while they talk, then reads the deal back to each of them in their own language (item,
quantity, rate, total and due date) and asks each one, by name, whether they agree. Nothing goes into the books until both have said yes to
the same terms.

Built for the **Build with Gemini** hackathon, problem statement 02.

## The problem

Most small trade in India is agreed by voice: at a counter, on a call, between people who often do not share a first language. Nothing
is written down properly, so later the quantity, the rate or the due date is remembered differently, and credit goes unpaid. A human
translator is rarely there, and typing a deal into an app in the middle of a busy counter does not happen.

## What it does

- **Speaks each person's language.** Malayalam, Hindi, Tamil and English are configured. Only Malayalam (mixed with English) and Hindi
  have been tested.
- **Silent by default.** It does not interrupt the bargaining. It speaks to get consent, to read back, to ask about something unclear, or
  to report a failed check.
- **Two spoken yeses.** Each yes must answer the agent's question to that person, after they have heard the total. A short clip of each
  yes is kept as evidence, and a separate model checks it.
- **Checks before committing:** stock, the buyer's credit limit, duplicate deals and the due date.
- **Owner approval.** A deal over the credit limit is sent to the owner, who approves or rejects it on their phone.
- **Corrections and undo.** "Not 50, 15" makes a new version that both must confirm again. A recorded deal can be reversed, with an audit
  entry.
- **Ask your books.** The owner can ask questions such as "how much does Ravi owe?" and get an answer from the ledger.
- **Two modes.** *Counter*: both people share one phone. *Call*: each person is on their own phone, and Gemini Live Translate carries
  speech between them.

One deal covers one item. Two items are recorded as two deals, one after the other.

## Demo

- Demo video script: [`docs/demo-script.html`](docs/demo-script.html) (1:55 cut) and [`docs/DEMO.md`](docs/DEMO.md) (live walk-through)
- Web app (PWA): https://vaakku-f52264.web.app. Sign-in uses Firebase test phone numbers, so it is for the demo only.

## Architecture

```
 Seller phone ─┐                              ┌─ Gemini Live, asia-south1          : deal agent
 Buyer phone  ─┼─ WSS ─ Cloud Run gateway ────┼─ Gemini Live Translate             : Call mode only
 Owner phone  ─┘        │  deal state machine  └─ ADK agents on Agent Runtime       : verifier, approver, ledger
                        │  tool executor
                        ├─ Firestore (deal card, approvals, live captions)
                        ├─ Cloud SQL Postgres 17 (ledger, stock, deals, audit)
                        ├─ Cloud Storage (two confirmation clips per deal)
                        └─ Pub/Sub ─► worker (receipts, Cloud Tasks reminders) and ─► BigQuery
```

The rule "nothing is written until both people said yes to the same version" is enforced in four layers: the state machine, the tool
executor, the commit transaction, and Postgres triggers and grants. See [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md), including what the
enforcement cannot do.

### Security and privacy

- Separate service accounts for the gateway, worker and agents, each with only the roles it needs
- Database passwords in Secret Manager; Cloud SQL reached through the connector, with no public IP allow-list
- Firebase ID token and App Check verified on every socket and REST call
- Signed URLs for clip playback
- Full session audio is never stored. Only the structured deal, the audit trail and the two confirmation clips are kept.

## Results

From [`docs/METRICS.md`](docs/METRICS.md): 10 live runs against the real models, with synthetic speech (Gemini TTS) and synthetic noise.

| Metric | Result |
|---|---|
| Scenarios passed | 8 of 10 |
| Voice response time, median / 95th percentile | 983 ms / 1,457 ms |
| Deals recorded with no typing or tapping | 6 of 6 |
| Cost per recorded deal (Live and Translate only) | $0.090 |

This was one pass, not three, and real voices in a real market have not been tested yet. The metrics file has the details and the
failures.

## Repository layout

| Path | What it is |
|---|---|
| `services/gateway` | FastAPI gateway on Cloud Run: WebSocket sessions, the Live API, tool execution |
| `services/worker` | Receipts, reminders and BigQuery events |
| `packages/vaakku_core` | Deal state machine, rules, ledger, store, dates and spoken amounts |
| `agents` | ADK agents (verifier, approver, ledger) and their deploy script |
| `apps/mobile` | Flutter app for Android and the web |
| `db` | Schema migrations and seed data |
| `infra` | Cloud setup, deploy, database admin, Firestore rules, BigQuery views |
| `sim` | Simulator: spoken scenarios against the live models, metrics report, cloud end-to-end check |
| `docs` | Architecture, decisions, protocol, runbook, metrics, demo |

## Running it

You need your own Google Cloud project with billing, Gemini API access and a Firebase project. Secrets and per-project config are not in
this repository.

1. Copy `.env.example` to `.env` and fill it in. Copy `apps/mobile/dart_defines.example.json` to `apps/mobile/dart_defines.json`.
2. Add your own `google-services.json` for Android (from the Firebase console).
3. Create a Python 3 virtual environment at `.venv` and install `packages/vaakku_core`, `services/gateway` (its `requirements.txt`) and
   `agents`.
4. Follow [`docs/RUNBOOK.md`](docs/RUNBOOK.md) to create the cloud resources, migrate and seed the database, deploy the agents, the gateway
   and the web app, and run the end-to-end check.

For local work, `docker compose up` starts Postgres and the Firestore and Pub/Sub emulators. `bash sim/gateway.sh` starts a local gateway,
and `python sim/run.py happy -v` plays a scenario against it.

### Tests

```
pytest packages/vaakku_core/tests services/gateway/tests
```

The store tests need a throwaway Postgres in `TEST_DATABASE_URL` (the database is wiped). They are skipped without it.

## Design decisions

Deviations from the original brief and the reasons for them are in [`docs/DECISIONS.md`](docs/DECISIONS.md).
