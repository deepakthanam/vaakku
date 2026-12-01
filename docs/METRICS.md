# Metrics

10 live runs against the real models, gateway commit `bf95d4e`, local gateway on a Windows laptop in India, Live API in asia-south1, deployed verifier agent. **One pass only, not the three planned.** The network failed during run 10, so the other 16 runs of 26 never opened a session (ReadTimeout), and the batch was then stopped by low memory. One run per scenario says little about reliability. In earlier development runs on changing code the same scenarios passed and failed intermittently.

Speech is Gemini TTS, not people, and noise is synthetic. Real voices in a real market have not been tested.

| Metric | Result |
|---|---|
| Scenarios passed | 8 of 10 runs |
| Voice response, median | 983 ms |
| Voice response, 95th percentile | 1457 ms |
| Turns under 1 s | 17 of 30 (57%) |
| Read-backs heard with every amount right | 10 of 11 (independent model listening to the recorded audio) |
| Deals recorded with no typing or tapping | 6 of 6 |
| Cost per recorded deal | $0.090 mean (Live and Translate usage metadata; excludes the Flash verifier and clip judge, Cloud Run, Cloud SQL) |
| Language pairs tested | Malayalam-English with Hindi only |
| Exceptions caught | correction 2, over_limit 2, undo 1, unclear_amount 1, duplicate 1, yes_refused 1 |

Latency is from the end of the last speech frame to the first audio byte, so it includes the 600 ms end-of-speech silence the VAD waits for. The slowest turns are ones where the agent was waiting on purpose (the verifier deciding whether two people had agreed).

| Scenario | Passed | Failures |
|---|---|---|
| happy | 1/1 |  |
| correction | 1/1 |  |
| over_approved | 1/1 |  |
| over_rejected | 1/1 |  |
| one_no | 1/1 |  |
| undo | 1/1 |  |
| noisy | 1/1 |  |
| duplicate | 1/1 |  |
| skip_other | 0/1 | Fail: timed out waiting for the read-back: state=CHECKED v2 conf=[] terms='Onion 50 kg @ Rs 42 due Fri 04 Dec' |
| call | 0/1 | RuntimeError: independent ear unavailable: TransportError HTTPSConnectionPool(host='oauth2.googleapis.com', po |

`call` committed correctly, but is counted as failed because the independent listener was unreachable to check the read-back. `skip_other` never reached the attack: the agreement was missed and the verifier timed out; nothing was written.

## Clip judge (offline, `sim/judge_eval.py`, 84 judgements)

Genuine answers accepted 23 of 24. Non-answers, refusals, haggling, speaking for the other person, and answering in the other person's language: all refused, 48 of 48. **A person imitating the other's yes in the other's language: accepted 11 of 12.** Counter mode cannot verify a voice; Call mode separates people by channel. Median 3.1 s, 95th percentile 21 s (four at a time).
