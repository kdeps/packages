# No-show agent

An appointment agent for a clinic, a salon or a home service business. An
empty chair costs money, and most of the work against it is small and
repeated: remind people, read what they answer, and find someone for the
place that became free. This agent does that work:

- it **reminds** each client before the appointment, and a second time when
  there is no answer;
- it **reads the reply**: yes confirms, no cancels, "can we do Thursday
  instead?" gets a list of free times to choose from;
- it **fills the free place**: a cancelled or moved appointment is offered at
  once to the person who waits longest for that service, then to the next one;
- it tells the team **whom to call**: clients with no answer to two reminders,
  and clients with a high no-show risk;
- it gives each appointment a **no-show risk** with the reasons in plain words;
- it hands every message that it does not understand **to a person**.

You can also ask it questions in plain words.

```
 calendar (CSV) ──┐                          ┌─► reminders ─┐
 waitlist ────────┼─► SQLite ─► a round ─────┤              ├─► outbox ─► your SMS gateway
                  │            (every 15 min)└─► offers ────┤             (NOSHOW_SEND_WEBHOOK)
 a client writes ─┘                                         │
   one word (YES, NO, MOVE, 1) ─► rules ───────────┐        │
   a sentence ─► local model ─► one word ─► checked ├─► confirm, cancel, list times,
                                against the message │   book the free place ─────────┘
                                                    └─► or: a person reads it
```

![A client cancels in plain words, and the place is offered to the waitlist](https://raw.githubusercontent.com/kdeps/packages/main/workflows/noshow-agent/screenshots/web-cancel.png)

## What the model does, and what it does not

A model only **reads** here. For a reply that is a sentence, a small local
model chooses one word: YES, NO, MOVE, QUESTION or OTHER. The agent acts on
that word only when the message has a word that fits it ("can't" or "cancel"
for a cancellation, "later" or "another day" for another time). When the two
do not agree, a person reads the message. A reply that is one known word
(`YES`, `NO`, `MOVE`, `1`) needs no model.

The model never writes a message to a client, never chooses a time and never
counts. The texts are fixed sentences, and the times, the waitlist order, the
risk and the report come from SQLite.

In a test with 32 replies and `llama3.2:3b` on a machine with 4 CPUs and no
GPU, the agent did the right thing for 31, in less than a second each. The one
that it missed ("Ok great, thank you") went to a person; no reply led to a
wrong action. Two rules were tuned with these same 32 replies, so expect less
on your own messages: the safe way out (a person reads it) is what counts.

## You need

5.5 GB of disk space for two local models (`llama3.2:3b` and `ministral3`), which
download at the first start, and a computer with 16 GB of memory. No API key.

Without a graphics card, an answer to a question (`/api/v1/ask`) takes 1 to 5 minutes.

## Run it

Install it from [kdeps.io](https://kdeps.io):

```bash
kdeps install noshow-agent
export KDEPS_API_AUTH_TOKEN=dev-token
kdeps run noshow-agent
```

Or run it from the source folder:

```bash
kdeps validate .
kdeps test .                          # 37 evals, no model and no network
export KDEPS_API_AUTH_TOKEN=dev-token
kdeps run .
```

Leave it running. For the commands on this page, open a second terminal and set the same token there:

```bash
export KDEPS_API_AUTH_TOKEN=dev-token
```

## Use it in the browser

The package has its own web interface. Start it, and open <http://127.0.0.1:17320/> (kdeps prints
this address when it starts). The page has a form for each route, with examples
that you load in one click. Next to each result it shows the API request that it
sent, as HTTP or as a `curl` command that you can copy, and the API response that
came back. The page asks once for the API token (`dev-token` above).

**Send the calendar** has the example of a dental practice, and **Run the whole
example day**: it sends the calendar and the waitlist, does a round, and plays
eight replies of clients.

One round: five reminders, and two free places go to the waitlist.

![A round: reminders and offers](https://raw.githubusercontent.com/kdeps/packages/main/workflows/noshow-agent/screenshots/web-round.png)

A client wants another time, and gets the free times for the same service.
The appointment stays until the client chooses.

![A client asks for another time](https://raw.githubusercontent.com/kdeps/packages/main/workflows/noshow-agent/screenshots/web-move.png)

A question is not for the agent: the client gets a short answer, and the
message waits for a person.

![A question goes to a person](https://raw.githubusercontent.com/kdeps/packages/main/workflows/noshow-agent/screenshots/web-question.png)

Each appointment with its risk and the reasons.

![The appointments with the no-show risk](https://raw.githubusercontent.com/kdeps/packages/main/workflows/noshow-agent/screenshots/web-appointments.png)

The report, and a question in plain words.

![The report](https://raw.githubusercontent.com/kdeps/packages/main/workflows/noshow-agent/screenshots/web-report.png)

![A question to the agent loop](https://raw.githubusercontent.com/kdeps/packages/main/workflows/noshow-agent/screenshots/web-ask.png)

The screenshots are real runs of the example with the local models. More of
them are in [`screenshots/`](screenshots).

## Use the API

Every call needs `-H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN"`.

### 1. Send the calendar

```bash
curl -X POST http://127.0.0.1:17320/api/v1/appointments \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" -H "Content-Type: application/json" \
  -d "$(curl -s https://raw.githubusercontent.com/kdeps/packages/main/workflows/noshow-agent/example/calendar.csv | jq -Rs '{csv: ., replace: true}')"
```

This sends the [example calendar](example/calendar.csv) and needs [jq](https://jqlang.org). For your own file: `-d "$(jq -Rs '{csv: ., replace: true}' my-calendar.csv)"`.

In Windows PowerShell, the `curl` commands on this page fail as written. [Call your agent from a program](https://kdeps.com/workflow/call-your-agent#powershell) has the form that works.

```
client,phone,service,provider,start,value,visits,no_shows
Ana Reyes,+1 555 0101,Cleaning,Dr. Lee,2027-01-05 09:00,120,6,0
Ben Ortiz,+1 555 0102,Cleaning,Dr. Lee,2027-01-05 10:00,120,2,2
,,Cleaning,Dr. Kim,2027-01-06 15:00,120,,
```

The example has dates in January 2027. A round writes only to clients with an
appointment that is still to come, so change the dates, or use the example of the
web page, which starts tomorrow.

A row without a client is a **free place**. The agent knows the usual column
names (`name`, `patient`, `mobile`, `type`, `with`, `date` and `time`, `price`,
`missed`...). `visits` and `no_shows` are what you know of the client; they are
optional. A row that is sent again is not added a second time, so you can send
the export of your booking system every day. `"replace": true` removes
everything first. Send rows as a list with `items` in place of `csv`.

The times are local times of `NOSHOW_TIMEZONE`.

### 2. Add people to the waitlist

```bash
curl -X POST http://127.0.0.1:17320/api/v1/waitlist \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" -H "Content-Type: application/json" \
  -d '{"client": "Fay Moss", "phone": "+1 555 0201", "service": "Cleaning"}'
```

Optional: `provider` (only with this one), `from_day` and `to_day`. Several
people: `entries` (a list) or `csv`. `"remove": true` takes a phone off the
list. A client who has an appointment can be on the waitlist for an earlier
one: when that client takes an earlier place, the later one becomes free.

### 3. A round

The agent does a round by itself every 15 minutes (`NOSHOW_CRON`). You can ask
for one:

```bash
curl -X POST http://127.0.0.1:17320/api/v1/reminders \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" -H "Content-Type: application/json" -d '{}'
```

A round

- writes a reminder for each appointment that starts in the next 48 hours and
  has no answer, and a second one in the last 24 hours;
- closes each offer to the waitlist that got no answer in 30 minutes, and
  offers the place to the next person;
- offers each free place to the first person in line for it. One person gets
  one offer at a time, and never the same place twice;
- lists in `call_these` the clients to call: no answer to two reminders, or a
  high risk with no answer in the last 24 hours;
- sends again each message that could not be sent.

### 4. What a client writes back

```bash
curl -X POST http://127.0.0.1:17320/api/v1/replies \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" -H "Content-Type: application/json" \
  -d '{"phone": "+1 555 0102", "text": "Sorry, I cannot make it tomorrow, my car broke down."}'
```

```json
{
  "understood": "cancels",
  "decided_by": "model",
  "needs_person": false,
  "reply": "Your Cleaning on Tue 5 Jan at 10:00 is cancelled, Ben. Reply to this message when you want a new time.",
  "offered_to_the_waitlist": [{"to": "Gus Hill", "place": "Cleaning on Tue 5 Jan at 10:00", "phone": "+15550202"}],
  "messages": ["..."]
}
```

The fields `from` and `body` work too (also `From` and `Body` of a form), so
the webhook of an SMS gateway can call this route.

| The client writes | The agent |
| :--- | :--- |
| `YES`, "I'll be there" | confirms the appointment |
| `NO`, "I can't make it" | cancels it, and offers the place to the waitlist |
| `MOVE`, "is there a later time?" | lists up to three free times for the same service; the appointment stays |
| `1`, `2`, `3` after such a list | moves the appointment, and offers the old place to the waitlist |
| `KEEP` after such a list | keeps the appointment |
| `YES` or `NO` to an offer | books the free place when it is still free, or asks the next person |
| "Yes. Can I pay by card?" | confirms, and a person reads the question |
| a question, anything else, an unknown phone | answers that someone will get back, and a person reads it |

### 5. After the appointment

```bash
curl -X POST http://127.0.0.1:17320/api/v1/outcomes \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" -H "Content-Type: application/json" \
  -d '{"appointment": 4, "outcome": "no_show"}'
```

`attended` or `no_show`. The next appointment of this client has a higher or a
lower risk for it.

### 6. See and ask

```bash
curl "http://127.0.0.1:17320/api/v1/appointments?risk=high" -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN"
curl "http://127.0.0.1:17320/api/v1/messages?needs_person=true" -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN"
curl http://127.0.0.1:17320/api/v1/waitlist -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN"
curl http://127.0.0.1:17320/api/v1/report -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN"

curl -X POST http://127.0.0.1:17320/api/v1/ask \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" -H "Content-Type: application/json" \
  -d '{"question": "Who has not answered the reminder yet?"}'
```

`GET /api/v1/appointments` takes `status`, `risk`, `day` and `phone`.
`POST /api/v1/messages {"handled": 12}` closes a message that a person
answered. `/api/v1/ask` is an agent loop: the model writes its own `SELECT`
statements with `sql_read`, which cannot change anything.

## The no-show risk

Points, so that you can see why. They are in [`db/002-views.sql`](db/002-views.sql):
change them there.

| Points | Reason |
| ---: | :--- |
| 25 | for each visit that the client missed before (at most 50) |
| 15 | a first visit |
| 15 | no answer to a reminder |
| 10 | the client cancelled late before |
| 10 | booked more than 21 days ahead |
| -20 | the client confirmed |

40 points or more is **high**, 20 or more is **medium**.

## Send the messages

Without a setting, the agent sends nothing: each message is a draft in
`GET /api/v1/messages`. Set `NOSHOW_SEND_WEBHOOK` to the address of what sends
your messages (an SMS gateway, an automation tool, your own script). After
each round and each reply it gets one POST:

```json
{"business": "Maple Dental",
 "messages": [{"id": 12, "to": "+15550102", "client": "Ben Ortiz", "kind": "reminder", "text": "Hi Ben, this is Maple Dental. A reminder of ..."}]}
```

An answer with status 200 marks the messages as sent. With an error they are
marked as failed, and the next round sends them again.

## Settings

| Variable | Default | What it does |
| :--- | :--- | :--- |
| `NOSHOW_BUSINESS` | `the practice` | The name in the messages |
| `NOSHOW_TIMEZONE` | `UTC` | The time zone of the calendar, such as `America/Chicago` |
| `NOSHOW_REMIND_HOURS` | `48` | The first reminder, in hours before the start |
| `NOSHOW_LAST_CALL_HOURS` | `24` | The second reminder when there is no answer |
| `NOSHOW_MIN_NOTICE_HOURS` | `2` | A free place is offered only when it starts later than this |
| `NOSHOW_LATE_HOURS` | `24` | A cancellation later than this is a late one |
| `NOSHOW_OFFER_MINUTES` | `30` | How long a person of the waitlist has to answer |
| `NOSHOW_SEND_WEBHOOK` | empty | Where the messages go; empty keeps them as drafts |
| `NOSHOW_CRON` | `*/15 * * * *` | When the agent does a round by itself |
| `NOSHOW_MODEL` | `llama3.2:3b` | The model that reads a reply |
| `NOSHOW_ASK_MODEL` | `ministral3` | The model of `/api/v1/ask`; it must call tools |

## What it cost in the test

4 CPUs, no GPU, local models.

| Step | Time |
| :--- | :--- |
| A round, a reply of one word, every list and the report | less than 0.1 s |
| A reply that is a sentence (`llama3.2:3b`) | 0.6 to 3 s |
| A question to `/api/v1/ask` (`ministral3`, agent loop) | 45 s to 3 min |

## Limits

- The agent does not talk to your booking system. It works from the rows that
  you send, and an appointment that it moves or fills is changed in its own
  database only: read `GET /api/v1/appointments` or the report to bring the
  changes back.
- It sends no SMS by itself. The webhook was tested with a local receiver, not
  with a real SMS gateway.
- The texts of the messages are English and fixed in `workflow.yaml`.
- The reading of replies was tested with 32 English sentences only.
- The small model of `/api/v1/ask` answered four test questions with the right
  rows, in one of them with a remark of its own that was wrong. Read its
  answers as a help, and the lists as the truth.
- The clients, phones and times of the example are invented.
