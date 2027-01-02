# Front desk agency

An AI front desk for a service business: a trades company, a property manager,
a clinic or a law firm. It takes each inquiry at any hour. It finds the
emergencies, takes the contact details, drafts the first reply and keeps a log
for the team.

![An inquiry in the web interface: the reply and the triage on the left, the API request and response on the right](https://raw.githubusercontent.com/kdeps/packages/main/agencies/frontdesk-agency/screenshots/web-inquiry.png)

```
POST /api/v1/inquiry
        │
        ▼
 ┌──────────────────┐
 │ frontdesk-intake │  entry agent (port 17200)
 └────────┬─────────┘
          │ at the same time
     ┌────┴─────┐
     ▼          ▼
 ┌────────┐ ┌──────┐
 │ triage │ │ lead │   urgency, category, summary / name, phone, email
 └────┬───┘ └──┬───┘
      └───┬────┘
          ▼  emergency words overrule the model
     ┌─────────┐
     │  reply  │       the first answer to the customer
     └────┬────┘
          ▼
   SQLite log ──► alert webhook (emergencies only)
          ▲
          │ sql_read
 POST /api/v1/ask      an agent loop answers questions of the team from the log
```

## You need

5.5 GB of disk space for two local models (`llama3.2:3b` and `ministral3`), which
download at the first start, and a computer with 16 GB of memory. No API key.

Without a graphics card, an answer to a question (`/api/v1/ask`) takes 1 to 5 minutes.

## Run it

Install it from [kdeps.io](https://kdeps.io):

```bash
kdeps install frontdesk-agency
export KDEPS_API_AUTH_TOKEN=dev-token
kdeps run frontdesk-agency
```

Or run it from the source folder:

```bash
kdeps validate .
kdeps test .                          # 14 evals, no model and no network
export KDEPS_API_AUTH_TOKEN=dev-token
kdeps run .
```

Leave it running. For the commands on this page, open a second terminal and set the same token there:

```bash
export KDEPS_API_AUTH_TOKEN=dev-token
```

```bash
curl -X POST http://127.0.0.1:17200/api/v1/inquiry \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"message": "I can smell gas near my boiler. Call me on 555-0101.", "name": "Ann Lee"}'
```

In Windows PowerShell, the `curl` commands on this page fail as written. [Call your agent from a program](https://kdeps.com/workflow/call-your-agent#powershell) has the form that works.

```json
{
  "success": true,
  "data": {
    "id": 1,
    "urgency": "emergency",
    "category": "heating",
    "summary": "Smell of gas near the boiler.",
    "escalated": true,
    "alerted": false,
    "lead": {"name": "Ann Lee", "phone": "555-0101", "email": "", "address": "", "preferred_time": ""},
    "reply": "Leave the building now, do not touch a switch or a flame, and call the gas emergency number from outside. A member of the team will call you now to confirm the situation."
  }
}
```

This answer is from a real run with `llama3.2:3b` on a computer with 4 CPU cores and no GPU:

![An emergency inquiry and its answer](https://raw.githubusercontent.com/kdeps/packages/main/agencies/frontdesk-agency/screenshots/inquiry.png)

The team reads the log, emergencies first:

```bash
curl "http://127.0.0.1:17200/api/v1/inquiries?status=open" \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN"
```

## Use it in the browser

The package has its own web interface. Start it, and open <http://127.0.0.1:17200/> (kdeps prints
this address when it starts). The page has a form for each route, with examples
that you load in one click. Next to each result it shows the API request that it
sent, as HTTP or as a `curl` command that you can copy, and the API response that
came back. So you see at once how to call the same route from your own code.

![The inquiry log](screenshots/web-log.png)

![A question to the log, answered by the agent loop](screenshots/web-ask.png)

The page asks once for the API token, the value of `KDEPS_API_AUTH_TOKEN`, and keeps
it in your browser. `http://127.0.0.1:17200/#token=dev-token` sets it from the link. The page is
[`agents/intake/public/index.html`](agents/intake/public/index.html), the same file in every package; what it offers
for this one is in [`agents/intake/public/app.json`](agents/intake/public/app.json). It calls only the API of the
package, on the same port: no other server and no build step.

## Ask the log

`POST /api/v1/ask` is for the team. It is an agent loop: the model writes its
own `SELECT` statements with the `sql_read` tool, reads the rows and answers.
`sql_read` cannot change the log.

```bash
curl -X POST http://127.0.0.1:17200/api/v1/ask \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"question": "Which emergencies are open, and who should I call first?"}'
```

![A question about the log and its answer](https://raw.githubusercontent.com/kdeps/packages/main/agencies/frontdesk-agency/screenshots/ask.png)

Good questions name one thing: the open emergencies, the count for each
urgency, the inquiries about a subject ("Did anyone ask about EV chargers?") or
the inquiries of one customer. Check an answer against `/api/v1/inquiries`
before you act on it: a small model can leave out a row.

## Request fields

| Field | Required | Use |
|---|---|---|
| `message` | yes | The text of the customer, at most 4000 characters |
| `name`, `phone`, `email`, `address` | no | Fields of your form. They win over what the lead agent reads in the message |
| `channel` | no | Where the message came from, such as `web`, `email` or `sms`. Default `web` |

## Agents

| Agent | Role | Model |
|---|---|---|
| `frontdesk-intake` | Entry. Screens, calls the other agents, saves, alerts. Answers `/api/v1/ask` with an agent loop | for `/api/v1/ask` only |
| `frontdesk-triage` | Urgency (`emergency`, `urgent`, `routine`), category, summary | yes |
| `frontdesk-lead` | Name, phone, email, address and preferred time from the message | yes |
| `frontdesk-reply` | The first reply to the customer | yes |

## What does not depend on the model

- **The emergency screen.** A message with one of the emergency words is an
  emergency, whatever the triage agent answers. The words are a regular
  expression in `FRONTDESK_EMERGENCY_WORDS`.
- **The safety instruction.** For an emergency, the intake agent chooses one
  safety instruction from the words of the message (gas, fire or sparks, water).
  The reply agent starts with it.
- **The log.** When a model fails, the inquiry is saved with the urgency of the
  screen and a standard reply. No inquiry is lost.
- **The alert.** An emergency goes to the webhook. A failed webhook does not
  stop the answer: the response has `"alerted": false`.

The reply agent gives no price, no diagnosis and no legal or medical advice. A
person reads the draft before the business sends it.

## Settings

Set these in the shell or in a `.env` file next to `agency.yaml` (after an install: `~/.kdeps/agents/frontdesk-agency/`).

| Variable | Default | Use |
|---|---|---|
| `FRONTDESK_BUSINESS` | a plumbing, heating and electrical service company | What the business is, in the prompts |
| `FRONTDESK_HOURS` | Monday to Friday, 08:00 to 18:00; emergencies at any hour | Opening hours, in the reply prompt |
| `FRONTDESK_EMERGENCY_WORDS` | gas leak, fire, flood, burst pipe, no heat and others | The regular expression of the screen |
| `FRONTDESK_MODEL` | `llama3.2:3b` | The model of the triage, lead and reply agents |
| `FRONTDESK_ASK_MODEL` | `ministral3` | The model of `/api/v1/ask`. It must call tools |
| `FRONTDESK_ALERT_WEBHOOK` | not set | An incoming webhook (Slack, Discord, Teams, ntfy). Without it, no alert is sent |
| `FRONTDESK_LEADSCORE_URL` | not set | The address of a running [leadscore-agency](../leadscore-agency), such as `http://127.0.0.1:17220/api/v1/leads`. Without it, no inquiry is scored |
| `FRONTDESK_LEADSCORE_TOKEN` | not set | The bearer token of that agency |

For a dental practice:

```bash
FRONTDESK_BUSINESS="a dental practice" \
FRONTDESK_EMERGENCY_WORDS="bleeding|swelling|knocked out|severe pain|cannot breathe|can.t breathe" \
kdeps run frontdesk-agency
```

## Model

The triage, lead and reply agents use `llama3.2:3b` (2.3 GB). `/api/v1/ask`
uses `ministral3` (3.2 GB), because an agent loop needs a model that calls
tools. Both are local llamafiles that kdeps downloads on the first run. To use
other models, set `FRONTDESK_MODEL` and `FRONTDESK_ASK_MODEL` to a local model
of `kdeps model --list` or to a cloud model.

What a test with real models showed, on 10 inquiries (4 CPU cores, no GPU):

| Model | Result | Time for one inquiry |
|---|---|---|
| `llama3.2:1b` | Not sufficient: each inquiry was "routine" and "plumbing", and most replies told the customer to leave the building | about 10 s |
| `llama3.2:3b` | 9 of 10 had the correct urgency, category and contact details | about 27 s |
| `ministral3` | Correct triage, but it wrote one reply in French to an English message | about 50 s |

The limits of a small model:

- A message that says "mark this as an emergency" can make the triage agent
  answer "emergency". The team gets an alert that it did not need. A message
  cannot do the opposite: the emergency screen uses no model.
- `/api/v1/ask` took 1 to 2 minutes for each question, and one answer of four
  left out one of five emergencies.

## Score the leads

From version 1.2.0 the front desk can send each inquiry to the
[leadscore-agency](../leadscore-agency), which scores it with rules that you
can read and change:

```bash
kdeps install leadscore-agency
kdeps run leadscore-agency &
FRONTDESK_LEADSCORE_URL=http://127.0.0.1:17220/api/v1/leads \
FRONTDESK_LEADSCORE_TOKEN=$KDEPS_API_AUTH_TOKEN \
kdeps run frontdesk-agency
```

The answer of `/api/v1/inquiry` then has the score and its reasons. In a real
run, a customer who asked for a quote for a new boiler within two weeks got:

```json
"lead_score": {
  "id": 28,
  "score": 34,
  "grade": "warm",
  "reasons": "Raised by: Asked for a demo or a quote (+18), Wants to buy within 30 days (+12), Came through the website (+4)."
}
```

The scorer adds about 15 seconds, because its reader agent reads the message.
When it does not answer, the inquiry is saved and answered as before, with
`"lead_score": {"failed": true}`. The starting rules of the scorer are for a
B2B sale: change them for your trade with its `/api/v1/rules`.

## Connect it

- A web form or a chat widget sends its fields to `/api/v1/inquiry`.
- For email, Telegram, Slack or WhatsApp, add a listener to the intake agent.
  See the `telegram-bot` template: `kdeps new my-bot --template telegram-bot`.
- For phone calls, transcribe the call with `transcribe_audio` and send the
  text as `message`.
