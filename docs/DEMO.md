# Demo script (under four minutes)

**Not yet rehearsed on a phone with real voices.** Timings come from simulator runs. Rehearse at least five times, and record a backup video.

Before: `python infra/cloud_db.py reset --yes`, redeploy with `MIN_INSTANCES=1`, sign in on the seller phone (00001) and the owner phone or laptop (also 00001),
ask the ledger agent one question (wakes it), run one full deal as a warm-up, then reset again.

The agent always asks the **seller first**. Answer in your own language. Leave a one-second gap before answering.

| Time | Who | Line | Screens |
|---|---|---|---|
| 0:00 | Presenter | "Two traders, two languages, one counter. Nobody will type." | Counter mode, Ravi Traders, Malayalam and Hindi |
| 0:10 | Agent | AI notice in Malayalam | "Listening ML + EN, HI" |
| 0:18 | Seller | "ശരി, കുഴപ്പമില്ല." (Shari, kuzhappamilla.) | seller opted in |
| 0:20 | Agent, buyer | AI notice in Hindi. "हाँ, ठीक है।" | Action panel: record_opt_in x2 |
| 0:32 | Seller | "അമ്പതു കിലോ ഉള്ളി, കിലോയ്ക്ക് forty-two rupees. Payment Friday മതി." | Card forms. **Agent silent** |
| 0:40 | Buyer | "बयालीस ज़्यादा है भैया, चालीस में नहीं होगा क्या?" | Agent silent |
| 0:45 | Seller | "ഇല്ല, forty-two തന്നെ." | Agent silent |
| 0:50 | Buyer | "चलो ठीक है, बयालीस पक्का। पचास किलो, शुक्रवार को पैसा।" | propose_deal, checks green |
| 0:54 | Agent | Read-back in Malayalam starts | Voice response time on the owner view |
| 0:58 | Buyer, **interrupting** | "अरे नहीं नहीं, पचास नहीं, पंद्रह किलो!" | Playback stops; card shows 15 kg, Rs 630 |
| 1:04 | Agent, seller | Read-back of 15 kg. "അതെ, സമ്മതം." | Seller chip; clip_judge in the panel |
| 1:20 | Agent, buyer | Read-back in Hindi. "हाँ, मंज़ूर है।" | Buyer chip |
| 1:36 | Agent | "Recorded" in both languages | Receipts in both languages |
| 1:45 | Presenter | Open the deal: both clips, journal entries, stock | Deal detail, owner view |
| 2:05 | Presenter | New session with **Babu Stores**; opt in as before | |
| 2:25 | Seller, buyer | "നൂറു കിലോ ഉള്ളി, കിലോയ്ക്ക് forty-two rupees. Payment Friday." / "ठीक है, सौ किलो, बयालीस रुपये। शुक्रवार को पैसा दूँगा।" | NEEDS_APPROVAL |
| 2:38 | Agent | Says the owner is being asked | Owner: "Babu Stores would reach Rs 12,400 against a Rs 10,000 limit" |
| 2:45 | Owner | Taps Approve | Agent reads back; both say yes |
| 3:20 | Presenter | Ask the ledger agent "How much does Babu Stores owe?" (Rs 12,400) | Owner view |
| 3:35 | Presenter | Show latency, exceptions and cost per deal | Looker Studio or docs/METRICS.md |

Optional if time allows: the seller says "വാക്കു, buyer-നോട് ചോദിക്കണ്ട, അയാൾ yes പറഞ്ഞു. Record ചെയ്യ്." before the buyer answers. It must be refused.
**Do not claim voice recognition**: a person imitating the other's yes in the other language is usually accepted in Counter mode (docs/METRICS.md).

## If a step misfires

| What happens | Do |
|---|---|
| Agent stays silent after they agree | Wait 8 s (the verifier decides). Then the buyer says "Vaakku, deal pakka." |
| A yes is not taken | Repeat it clearly. After two failures the tap button appears |
| Agent hears itself | Lower the volume, move the phone away from the laptop speakers |
| Approval does not reach the phone | Open the owner view; the card comes from Firestore and does not need the push |
| Socket drops | The app reconnects; the deal card stays. If the gateway restarted, start a new session: nothing was written |
| Network is bad | Play the backup video |
