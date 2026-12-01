# Registering `ledger_agent` in the Gemini Enterprise app

Not done in the prototype. Written from the general shape of the product; check each step against the current console before following it.

1. The agent must be on Agent Runtime: `python agents/deploy.py ledger_agent`. Its resource name is in `.env` as `LEDGER_AGENT_DEPLOYED`.
2. In the Google Cloud console open Gemini Enterprise, create or choose an app, then Agents, Add agent, and choose the Agent Runtime type.
3. Give a name, a one-line description, and the resource name from step 1. The description decides when the app routes a question here:
   "Answers an owner's questions about their own ledger: who owes what, sales, overdue payments, stock. Read-only."
4. Grant the Gemini Enterprise service agent permission to call the runtime.
5. Share the agent with owners and accountants only.

## What must change first

Vaakku's gateway sets `business_id` in session state after checking membership, and the tools read it from there, so the model cannot choose whose books it
reads. **The Gemini Enterprise app creates the session itself, so that state is empty and every tool will fail.** That failure is safe, but it means registration
is not enough. Before use, add an authorisation resource so the agent receives the user's identity, and a `before_agent_callback` that looks up the user's
business from that identity and sets the state. Never take the business id from the conversation.
