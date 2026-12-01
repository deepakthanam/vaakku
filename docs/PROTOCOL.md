# Gateway and client protocol

Base URL: `GATEWAY_URL`. All REST calls carry `Authorization: Bearer <Firebase ID token>` and `X-Firebase-AppCheck: <token>`.
Errors: HTTP 4xx with `{"error": code, "message": text}`. Money is integer paise. Dates are `YYYY-MM-DD`.

## REST

| Call | Body | Returns |
|---|---|---|
| `GET /api/me` | | `{user:{id,display_name,language}, businesses:[{id,name,role}]}` (links the Firebase uid to the seeded user with the same phone; claims an unclaimed business with that phone) |
| `POST /api/me/fcm` | `{token}` | `{ok}` |
| `POST /api/me/language` | `{language}` | `{ok}` |
| `GET /api/parties?business_id=` | | `[{id,display_name,phone,language}]` |
| `POST /api/sessions` | `{business_id, mode:"counter"\|"call", party_id?, buyer_name?, buyer_phone?, seller_language, buyer_language}` (`party_id` for a known buyer, else name+phone) | `{session_id, join_code, guest_link}` (`join_code`/`guest_link` only in call mode) |
| `POST /api/sessions/join` | `{join_code}` or `{guest_token}` | `{session_id, role:"buyer"\|"guest"}` |
| `GET /api/deals?business_id=` | | `[{id,item,quantity,unit,rate_paise,total_paise,due_date,state,seller_name,buyer_name,committed_at,can_undo}]` |
| `GET /api/deals/{id}?business_id=` | | `{deal:{...}, confirmations:[{party,method,language,deal_version,created_at,clip_url}], entries:[{id,kind,code,name,debit_paise,credit_paise}], can_undo}` |
| `POST /api/deals/{id}/undo` | `{business_id, reason}` | `{reversed, reversal_entry_ids}` |
| `POST /api/approvals/{id}/decide` | `{decision:"approved"\|"rejected", note?}` | `{ok}` (owner only) |
| `POST /api/ledger/ask` | `{business_id, question, language}` | `{answer}` |

Guests (anonymous auth) may call only `join` and the WebSocket. A guest joins by a guest link `https://<hosting>/#/guest/<token>`.

## WebSocket `wss://<gateway>/ws/session/{session_id}`

First frame, text: `{"type":"auth","id_token":"..","app_check_token":"..","role":"seller|buyer|counter|guest"}`.
Reply: `{"type":"ready","in_rate":16000,"out_rate":24000}` or `{"type":"error","code":"..","message":".."}` then close 4401/4403.

- Binary up: PCM16 LE mono 16 kHz, 100 ms (3200 bytes). Send continuously while the session is open, silence included.
- Binary down: PCM16 LE mono 24 kHz, variable size. Queue and play in order.
- JSON up: `{"type":"tap_confirm","party":"seller|buyer","deal_version":n,"answer":"yes|no"}`, `{"type":"tap_change"}`, `{"type":"end_session"}`.
- JSON down: `{"type":"agent_speaking","value":bool}`, `{"type":"interrupted"}` (drop all queued audio now),
  `{"type":"latency","ms":n}`, `{"type":"tap_fallback","party":".."}` (offer tap-to-confirm for that party), `{"type":"error",...}`, `{"type":"closed"}`.

## Firestore (clients read only)

`sessions/{id}`:
```
{mode, state, seller_uid, buyer_uid, reader_uids:[..], business_ids:[..],
 seller:{name,language}, buyer:{name,language}, join_code,
 deal:{deal_id,version,item,quantity,unit,rate_paise,total_paise,due_date,low_confidence:[..],missing:[..]},
 confirmed:{seller:bool,buyer:bool}, opt_in:{seller:bool,buyer:bool}, checks:{stock:bool,credit:bool,duplicate:bool},
 approval:null|"pending"|"approved"|"rejected"|"timeout", tap_fallback:{seller:bool,buyer:bool},
 agent_speaking:bool, last_latency_ms:int, receipts:{seller:text,buyer:text}, updated_at}
```
`state` is one of OPT_IN, LISTENING, PROPOSED, CHECKED, NEEDS_APPROVAL, APPROVED, REJECTED, READ_BACK, CONFIRMING, COMMITTED, REVERSED, ABANDONED.

`sessions/{id}/actions/{n}` ordered by `n`: `{n, tool, status:"running"|"ok"|"refused"|"error", latency_ms, summary, at}`
`sessions/{id}/captions/{n}` ordered by `n`: `{n, speaker:"seller"|"buyer"|"room"|"agent", for:"seller"|"buyer"|"both", language, text, final, at}`
(in call mode, show the captions whose `for` is your side; deleted on close)

`businesses/{id}` : `{member_uids:[..], owner_uids:[..]}` (used by the rules)
`businesses/{id}/approvals/{id}`: `{id, session_id, deal_id, deal_version, party, item, quantity, unit, total_paise,
 outstanding_paise, limit_paise, would_reach_paise, reason, summary, status:"pending"|"approved"|"rejected"|"timeout", at}`

Rules: read `sessions/{id}/**` if `request.auth.uid in reader_uids`; read `businesses/{id}/**` if uid in `member_uids`.
Listing sessions from the owner view: query `sessions where reader_uids array-contains uid order by updated_at desc limit 5`.
