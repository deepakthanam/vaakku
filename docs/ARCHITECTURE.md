# Architecture

```
 Seller phone ─┐                              ┌─ gemini-3.8-live, asia-south1        : deal agent
 Buyer phone  ─┼─ WSS ─ Cloud Run gateway ────┼─ gemini-3.5-live-translate, global x2 : Call mode only
 Owner phone  ─┘        │  DealMachine         └─ ADK agents on Agent Runtime          : off the audio path
   ▲  ▲                 │  tool executor
   │  └── Firestore ◄───┤  (deal card, action panel, approvals; captions until close)
   └───── FCM ◄─────────┤
                        ├─ Cloud SQL Postgres 17 (ledger, stock, deals, audit)
                        ├─ Cloud Storage (two confirmation clips per deal)
                        └─ Pub/Sub ─► worker (receipts, Cloud Tasks reminders) and ─► BigQuery
```

## Where the invariant is enforced

Nothing is written to any ledger until both parties have given a spoken yes to the same version of the terms.

| Layer | What it refuses | Proven by |
|---|---|---|
| `state.py` | A commit unless both yeses, each with a clip, are for the current version. Any change or any "no" makes a new version. | every action in every state, and a breadth-first walk |
| Tool executor, `session.py` | A yes or an opt-in not preceded by the agent's question and followed by speech; one answer used for two people; a yes given before the total was spoken to that person; speaking during the negotiation without a reason | `test_enforcement.py`, mutation-tested |
| Commit transaction, `store.py` | Believes only rows: two yes rows for the row's current version, stock, credit, duplicate, due date, an owner's approval row | `test_store.py`, including concurrent commits |
| Postgres triggers and grants | A sale or purchase without two yes rows, an unbalanced entry, any change to journal rows, terms changed without a new version | `test_store.py`; `infra/cloud_db.py check` on the live database |

## What the enforcement cannot do

- **Counter mode cannot tell voices apart.** It checks that someone spoke after a question directed to one person, and that one stretch of speech
  counts once. If the seller answers the buyer's question in the buyer's place, and the model takes it as a yes, the code cannot know. The clip is the
  evidence. Call mode does not have this gap, since each person has their own channel.
- **"The total was spoken" is read from the Live API's output transcript**, which comes from the same model that speaks. The simulator checks it with a
  separate model.
- **A clip shows that speech occurred.** Whether it says yes is the Live model's judgement.

## Scale and design seams

- **Session state** is in memory, so the gateway runs one instance and both parties must reach it. At scale: a session-to-instance map in Memorystore
  with the state machine rebuilt from `deals`, `deal_confirmations` and `approvals`, which already hold everything a commit reads.
- **Memory Bank**: attach `VertexAiMemoryBankService` to `approver` and `ledger_agent` ("usually pays four days late"), scoped by business id.
- **RAG Engine**: price lists and credit policy documents, as a retrieval tool on `approver`. Never on the audio path.
- **Model Armor**: in front of `ledger_agent` questions and on tool output. The verifier already treats the transcript as data.
- **AlloyDB**: same schema. **Workflows**: approval escalation to a second owner. **Eventarc**: triggers on ledger changes.
- **Cloud Load Balancing and Cloud Armor**: in front of the gateway, with the run.app URL then restricted to the load balancer.
- **KMS and Sensitive Data Protection**: customer-managed keys on the clips bucket; a lifecycle rule for clip retention is a policy decision not yet made.
- **Reach mode**: `telephony.py` is the seam; the prototype uses the guest link.

## Privacy

Stored: the structured deal, the audit trail, and two clips. Not stored: session audio, and transcripts (kept in memory for the verifier; captions are deleted
from Firestore on close). `source_utterance` and `due_text` are removed before a tool call is logged. The model page lists ML processing for `us` and `eu` only,
and Live Translate and the text models run on `global`, so audio and transcripts may be processed outside India.
