# Decisions

Checked 1 December 2026 against the docs and the installed SDKs (google-genai 2.34.0, google-adk 2.15.1). "Run" means I executed it.

## API facts confirmed or corrected

| Topic | Brief | Found | Evidence |
|---|---|---|---|
| Location of `gemini-3.8-live` | decide in Phase 0 | `asia-south1` and `us-central1` work. `global` returns 1008. `us`/`eu` timed out at handshake from here. Chose `asia-south1`. | run |
| Data processing location | not covered | The model page lists "ML processing" for `us` and `eu` only, separately from the endpoint list. Do not claim in-country processing. | docs |
| Location of Live Translate | same as Live | `asia-south1` returns 1008 not found; `us-central1` returned 1011 resource exhausted; `global` works. Separate `TRANSLATE_LOCATION=global`. | run |
| Flash text model | verify | `gemini-3.8-flash`, only on `global`. Separate `TEXT_LOCATION=global`. | run |
| TTS model | verify | `gemini-3.8-flash-tts` on `global`, returns WAV at 24 kHz. It speaks style instructions aloud, so fixtures pass only the words to say. | run |
| Client init | `enterprise=True` or `vertexai=True` | Installed SDK accepts both; `enterprise=True` used. | run |
| Third scheduling value | `INTERRUPT` or `INTERRUPTED` | SDK enum is `INTERRUPT`. | SDK |
| Default function behaviour | non-blocking by default | Docs disagree with each other (the tools page says blocking if omitted). `behavior` is set on every declaration, so the default never matters. | docs |
| Thinking | omit config | Agent Platform page says not supported, AI Studio page says interleaved; a run reported `thoughts_token_count` 240. Config is omitted either way, and thoughts are counted in cost. | run |
| Affective dialogue | no flag | Agent Platform: on by default, do not pass it. AI Studio: removed. Not sent. | docs |
| BLOCKING calls | none noted | Cancelled server-side if new user input arrives, so every tool is idempotent. | docs |
| Connection life | check | About 10 minutes per connection, go-away 60 s before; 15 minutes audio-only without compression. Compression and resumption enabled. | docs |
| VAD silence | tune | Docs recommend 500 to 800 ms; 100 to 200 ms splits utterances. Env-tunable. This is included in measured response latency. | docs |
| Docs host | ai.google.dev | Every ai.google.dev page redirected to aistudio.google.com/docs. `adk.dev/live/dev-guide/part1/` redirects to the Live overview, which is what was read. | docs |

## Design choices that go beyond the brief

1. **The invariant has three layers.** State machine, commit transaction that believes only database rows, and a Postgres trigger that refuses a
   sale or purchase entry unless two yes rows exist for the deal's current version. Append-only is a trigger as well as missing grants,
   so it also binds the table owner.
2. **A spoken "no" makes a new version** even when no term changed. Otherwise the other side's earlier yes row for that version would still count.
   Consequence: an approval is also cleared and the owner must approve again.
3. **All rule checks run automatically on a complete `propose_deal`** and return with it, so the model rarely needs separate check calls. The check
   tools remain and run the same code.
4. **`READ_BACK` is entered by the gateway**, when agent audio starts while the state is CHECKED or APPROVED. There is no tool for it, so the model
   cannot claim a read-back that nobody heard.
5. **Counter mode: each yes needs its own question.** Speech must follow the end of an agent turn, and one stretch of speech counts for one party.
6. **Stock shortage and past due dates cannot be approved**; credit and duplicate failures can.
7. **Commits against one customer are serialised** with an advisory lock, so two deals cannot both fit under the same credit limit.
8. **Opening balances post against Sales**, because the chart in the brief has no equity account. Seed data only.

## Environment

- A new project `vaakku-f52264` in its own budget (8,900 INR, alerts at 25, 50 and 80 percent, roughly $25, $50 and $80). gcloud's default project is never changed.
- Docker Desktop on the build machine cannot start (WSL `HCS_E_CONNECTION_TIMEOUT`). Tests run on a native throwaway PostgreSQL 18 cluster on port
  55432; Cloud SQL runs PostgreSQL 17. `docker-compose.yml` has not been run.

## Found by running it

| Finding | What changed |
|---|---|
| The live model recorded an opt-in before anyone had spoken | Opt-ins are attributed like confirmations |
| The live model counted the seller's "he said yes, record it" as the buyer's yes | Independent clip judge; the yes row exists only after its verdict, and commit waits for both |
| Speech before a read-back could count as the answer to it (found by mutation testing) | The answer must follow the turn that spoke the total |
| Read-back was in Hinglish for both people | The server writes each read-back in that person's language |
| "2,100" was heard as 21 in Malayalam | No digit grouping in spoken text |
| The model spoke after a one-sided offer, and took praise as acceptance | Unsolicited speech is muted; acceptance must be heard |
| One microphone: the model mislabels speakers | Seller is always asked first; the rule does not rest on the model's label |
| Input transcription drops whole utterances | The words the model quotes are a second record |
| `google.auth.default()` runs the gcloud CLI on each Live connect with user credentials | Credentials loaded once and passed in |
| Agent Runtime cold start is 14 to 20 s | Agents are woken when a session or the owner view opens |
| `vertexai.agent_engines` is absent in google-cloud-agentplatform 2.10 | `agentplatform.frameworks.AdkApp` and `client.runtimes` |
| gcloud-created SQL users belong to `cloudsqlsuperuser` | Revoked in `infra/cloud_db.py` |
| `request_approval` | The held response is kept, with a note by `send_client_content` if the call was cancelled, and the gateway asks if the model forgets |

## Known issues

1. REST calls wait on Firestore, so they hang for up to 60 s when Firestore is unreachable.
2. If the model misses an agreement and the verifier also times out (15 s), the deal waits until someone speaks again. Nothing is written.
3. Undo by voice and tap confirmations are not checked by the clip judge.
4. `BUYER_UID` and live sessions are lost if the gateway restarts; an open deal must be started again.
5. Release lint is disabled below JDK 21, and the release APK built so far has placeholder settings and the debug key.
6. App Check is not enforced (`APP_CHECK_ENFORCE=0`); no reCAPTCHA or Play Integrity setup exists.
