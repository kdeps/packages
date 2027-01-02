# Document chaser

An agent for an accounting or bookkeeping firm that waits for documents of
its clients. The books of a month cannot be closed without the bank
statement, the payroll report and the rest, and most of the work to get them
is small and repeated: ask, ask again, read the answer, tick off what came.
This agent does that work:

- it **asks** each client for everything that is missing, in one message, and
  **reminds** them when there is no answer;
- it **reads the answer**: "attached are the bank statement and the payroll
  report, the till report comes on Friday, we closed the credit card";
- it **ticks off** a document when a file is there for it, and only then;
- it **waits** when a client asks for time, and asks again the day after;
- it **never waives** a document: when a client says that there is none, a
  person decides;
- a person can **send a file back** with one sentence, and the client reads
  that sentence in the next message;
- after three messages with no answer it stops writing and tells the team
  **whom to call**;
- it hands every message that it does not understand **to a person**, with
  the reason.

You can also ask it questions in plain words.

```
 checklist (CSV) ─► SQLite ─► a round ─────────────► one message for each client ─► outbox ─► your mail tool
                              (working days, 9:00)    request, reminder, last reminder        (DOCCHASE_SEND_WEBHOOK)
                                                      then: the list of clients to call
 a client writes back, with files
   the names of the files ─► rules ──────────────┐
   each sentence ─► local model ─► one word ─►   ├─► received, comes later (ask again after the day),
                    checked against the sentence │   said sent but no file, or: a person decides
                                                 └─► a thank-you that lists what came and what is open
```

![A client answers with two files, a promise and a document that does not exist](https://raw.githubusercontent.com/kdeps/packages/main/workflows/docchase-agent/screenshots/web-reply.png)

It goes with [bookkeeping-agency](../../agencies/bookkeeping-agency#readme):
this agent gets the documents in, and the agency makes the books from them.
When the two run next to each other, a bank line that the bookkeeper cannot
place becomes a request here by itself, and the answer of the client goes
back. See [With bookkeeping-agency](#with-bookkeeping-agency).

## What the model does, and what it does not

A model only **reads** here. The answer of a client is cut into sentences,
and for each sentence a small local model chooses one of four words:
`attached`, `later`, `never` or `other`. kdeps lets it choose only from these
four (`harness.output.choices`).

The rules decide what happens:

- The word counts only when the sentence has a word that fits it ("attached"
  or "here is" for a document that is sent, "Friday" or "next week" for later,
  "closed" or "we have no" for a document that does not exist).
- The word goes to the documents that the sentence names: "payroll" is the
  payroll report, "amex" is the credit card statement (the table
  `file_words`). "The rest" and "everything" are the documents that no
  sentence names.
- A document is **received** only when a file came with the message: a file
  whose name fits the document, or a file that is left when the client says
  that the document is attached. "I sent it last week" with no file gets a
  friendly "we did not find a file", and a person is told.
- "We have none" is never done by the agent. The document waits for a
  person, who waives it or keeps asking.

The model never writes a message to a client and never counts. The texts are
fixed sentences, and the days, the lists and the report come from SQLite.

In a test with 26 answers about 88 documents and `ministral3` on a machine
with 4 CPUs and no GPU, the agent did what was expected for 81 documents and
left 7 for a person (a zip file with "everything", two "I already sent it",
one "no mileage log this month"). No answer led to a wrong action. An answer
took 2 to 6 seconds. The rules were tuned with 16 of the 26 answers; the
other 10 were new. Expect less on your own messages: the safe way out (a
person reads it) is what counts.

## You need

3.2 GB of disk space for one local model (`ministral3`), which downloads at the
first start, and a computer with 8 GB of memory. No API key.

Without a graphics card, an answer to a question (`/api/v1/ask`) takes 1 to 5 minutes.

## Run it

Install it from [kdeps.io](https://kdeps.io):

```bash
kdeps install docchase-agent
export KDEPS_API_AUTH_TOKEN=dev-token      # any text; the API and the web interface ask for it
kdeps run docchase-agent
```

Or from this folder:

```bash
export KDEPS_API_AUTH_TOKEN=dev-token
kdeps run .
```

It listens on `http://127.0.0.1:17330`. The data is in `data/docchase.db`.

Leave it running. For the commands on this page, open a second terminal and set the same token there:

```bash
export KDEPS_API_AUTH_TOKEN=dev-token
```

## Use it in the browser

Open `http://127.0.0.1:17330/` and type the token once. Each route has a form
with examples, and next to each result you see the API request (as HTTP or
curl) and the API response.

**Send the checklist** has "Run the whole example": three invented clients,
two answers, rounds on later days, and a decision of a person, in about 30
seconds.

The first round writes one message for each client, with every document:

![The first round: one message for each client](https://raw.githubusercontent.com/kdeps/packages/main/workflows/docchase-agent/screenshots/web-round.png)

A client answers with one file, a promise and a question. The file is ticked
off, the promise is noted, and the question goes to a person:

![A file, a promise and a question](https://raw.githubusercontent.com/kdeps/packages/main/workflows/docchase-agent/screenshots/web-reply-question.png)

A person sends a file back, with one sentence for the client:

![A person sends a file back](https://raw.githubusercontent.com/kdeps/packages/main/workflows/docchase-agent/screenshots/web-send-back.png)

Three days later: a reminder for the client who did not answer, and for the
others only what is still open, with the sentence of the person:

![The round three days later](https://raw.githubusercontent.com/kdeps/packages/main/workflows/docchase-agent/screenshots/web-reminder.png)

After three messages with no answer, the agent stops and says whom to call:

![Whom to call](https://raw.githubusercontent.com/kdeps/packages/main/workflows/docchase-agent/screenshots/web-call.png)

Every document with its state, and how far each client is:

![The documents](https://raw.githubusercontent.com/kdeps/packages/main/workflows/docchase-agent/screenshots/web-documents.png)

The messages that a person must read come first, with the reason:

![The messages](https://raw.githubusercontent.com/kdeps/packages/main/workflows/docchase-agent/screenshots/web-messages.png)

![The report](https://raw.githubusercontent.com/kdeps/packages/main/workflows/docchase-agent/screenshots/web-report.png)

![A question in plain words](https://raw.githubusercontent.com/kdeps/packages/main/workflows/docchase-agent/screenshots/web-ask.png)

## Use the API

Every call needs `-H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN"`.

### 1. Send the checklist

One row for each document that you need from a client. The columns can have
your own names (`company`, `e-mail`, `doc`, `month`, `deadline`...).

```bash
curl -s -X POST http://127.0.0.1:17330/api/v1/checklist \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" -H "Content-Type: application/json" \
  -d "$(curl -s https://raw.githubusercontent.com/kdeps/packages/main/workflows/docchase-agent/example/checklist.csv | jq -Rs '{csv: .}')"
```

This sends the [example checklist](example/checklist.csv) and needs [jq](https://jqlang.org). For your own file: `-d "$(jq -Rs '{csv: .}' my-checklist.csv)"`.

```json
{"added": 10, "missing": 10, "clients": 3, "already_there": 0, "ignored": []}
```

A row that you send again is not added again, so you can send the whole list
each month. `GET /api/v1/checklist` lists the documents; `?status=missing`,
`?status=call` or `?client=harbor` narrow it.

### 2. A round

```bash
curl -s -X POST http://127.0.0.1:17330/api/v1/chase -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN"
```

A client gets a message when a document is open, the last message is 3 days
old or older, and fewer than 3 messages went out with no answer. The agent
does a round by itself every working day at 9:00 (`DOCCHASE_CRON`); a round
that you start also runs on a weekend. `{"now": "2027-01-08 09:00"}` does the
round of another day, to see what will happen.

```
Hello Tom Okafor,

A short reminder: we are still waiting for 3 documents.

- Bank statement (December 2026), due on 12 January
- Mileage log (December 2026), due on 12 January
- Supplier invoices (December 2026), due on 12 January

You can answer this message and attach the files. If a document does not
exist, or if it will come later, just tell us.

Thank you,
Your accounting team
```

### 3. What a client writes back

`email` is the address of the client (also `from`; `Name <address>` works),
`text` is the message (also `body`), and `files` has the names of the
attached files, as a list or as one text with commas.

```bash
curl -s -X POST http://127.0.0.1:17330/api/v1/replies \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" -H "Content-Type: application/json" \
  -d '{"email": "mara@harborbakery.example",
       "text": "Hi, attached are the bank statement and the payroll report. The till report I will send on Friday. We closed the credit card in September so there is no statement for it.",
       "files": ["chk4410_dec.pdf", "Gusto-payroll-December.pdf"]}'
```

The answer has what the agent did for each document, what the model chose for
each sentence, if a person must read the message and why, and the text that
goes back to the client (`reply`).

### 4. The decision of a person

```bash
curl -s -X POST http://127.0.0.1:17330/api/v1/documents \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" -H "Content-Type: application/json" \
  -d '{"id": 1, "action": "send_back", "by": "Dana",
       "reason": "This statement is for November: please send the one for December."}'
```

| `action` | What it does |
| :--- | :--- |
| `received` | The document is there (it came another way) |
| `waive` | The document is not needed. Only a person can do this |
| `send_back` | The file is not right. The document is open again, and `reason` is in the next message |
| `keep` | The client says that there is none, and it is needed: the agent asks again, with `reason` |
| `reopen` | Ask for it again |

### 5. See and ask

```bash
curl -s "http://127.0.0.1:17330/api/v1/messages?needs_person=true" -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN"
curl -s http://127.0.0.1:17330/api/v1/report -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN"
curl -s -X POST http://127.0.0.1:17330/api/v1/ask \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" -H "Content-Type: application/json" \
  -d '{"question": "Whom do we have to call?"}'
```

`POST /api/v1/messages {"handled": 12}` closes a message that a person
answered. The question is answered by an agent loop: the model writes its
own `SELECT` statements with `sql_read`, which can read and cannot change
anything. It takes 1 to 4 minutes on a machine with no GPU.

## Send the messages

Without a setting, the messages stay in the outbox as drafts: you see them
and nothing goes out. Set `DOCCHASE_SEND_WEBHOOK` to the address of what
sends them (an automation tool, a mail service, your own script). It gets
one POST for each round or answer:

```json
{"firm": "Northside Books",
 "messages": [{"id": 7, "to": "tom@cedarplumbing.example", "client": "Cedar Plumbing",
               "kind": "reminder", "subject": "Reminder: 3 documents still open", "text": "Hello Tom Okafor, ..."}]}
```

`kind` is `request`, `reminder`, `last_reminder` or `thanks`. Let the same
tool call `POST /api/v1/replies` for each answer, with the names of the
attached files.

## With bookkeeping-agency

[bookkeeping-agency](../../agencies/bookkeeping-agency#readme) prepares the
books of a month from a bank export, and a person reviews only the
exceptions. Some bank lines need the client: what was this payment for, and
where is the receipt? Run the two next to each other, each with the address
of the other, and that question is a document here:

```bash
# terminal 1: this agent, port 17330
export KDEPS_API_AUTH_TOKEN=dev-token
DOCCHASE_BOOKS_URL=http://127.0.0.1:17300 kdeps run docchase-agent

# terminal 2: the agency, port 17300
export KDEPS_API_AUTH_TOKEN=dev-token
BOOKS_DOCCHASE_URL=http://127.0.0.1:17330 BOOKS_DOCCHASE_TOKEN=dev-token kdeps run bookkeeping-agency
```

1. In the agency, the bookkeeper presses **Ask the client** on a bank line.
   The line is a document here at once, with the question under it. The next
   round asks for it, in the same message as everything else that is open:

   ![The round asks for three bank lines, each with the question of the bookkeeper](https://raw.githubusercontent.com/kdeps/packages/main/workflows/docchase-agent/screenshots/web-books-round.png)

2. The client answers. A file ticks the line off, as for every document. For
   a bank line, words are an answer too ("that was the market stall fee"):
   the agent stops asking, and the words go to the agency. So does "I have
   no receipt", and "on Monday".

   ![The answer of the client: a file, no receipt, and a promise](https://raw.githubusercontent.com/kdeps/packages/main/workflows/docchase-agent/screenshots/web-books-reply.png)

3. The line is back in the review queue of the agency, with the file name or
   the words. The bookkeeper books it; a line that is booked while the agent
   still asks is closed here.

   ![The documents of the bank lines, each with its ref](https://raw.githubusercontent.com/kdeps/packages/main/workflows/docchase-agent/screenshots/web-books-documents.png)

The agency still decides everything about the books, and a person there
reads each answer. This agent only carries the question and the answer.

It works with any system, not only the agency. A row of the checklist can
have a `ref` (the name of the document in your system) and a `note` (a
sentence for the client, under the line):

```bash
curl -s -X POST http://127.0.0.1:17330/api/v1/checklist \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" -H "Content-Type: application/json" \
  -d '{"from": "bookkeeping-agency", "items": [{"client": "Harbor Bakery", "contact": "Mara Lindqvist",
        "email": "mara@harborbakery.example", "period": "October 2026", "due": "2027-01-09",
        "document": "Receipt for AMZN MKTP US 2K4, 412.00 on 14 October",
        "ref": "books:13", "note": "What did you buy here?"}]}'
```

- The same `ref` again with a new `note` asks again (`asked_again`).
- The same `ref` with `"status": "waived"` or `"received"` closes it (`closed`).
- When the state of such a document changes, the agent sends one
  `POST <DOCCHASE_BOOKS_URL>/api/v1/documents` with
  `{"from": "docchase-agent", "updates": [{"ref", "state", "file", "said", "until", "by", "document"}]}`.
  `state` is `received`, `answered` (words, no file), `none` (the client says
  that there is none, or a person here waived it), `later` or `asked`. A call
  that fails goes out again with the next round, answer or decision.

Before the month starts, this agent also gets the usual documents in (the
bank statement, the payroll report): send the checklist of each client here,
and send the bank export to the agency when `GET /api/v1/checklist` shows
that the client is complete.

## Settings

| Variable | Default | What it is |
| :--- | :--- | :--- |
| `KDEPS_API_AUTH_TOKEN` | none, required | The token of the API and the web interface |
| `DOCCHASE_FIRM` | `Your accounting team` | The name at the end of each message |
| `DOCCHASE_GAP_DAYS` | `3` | Days between two messages to the same client |
| `DOCCHASE_MAX_MESSAGES` | `3` | Messages with no answer before a person calls |
| `DOCCHASE_PROMISE_DAYS` | `3` | Days for a client who says "later" with no day. A day that the client names counts, at most 14 days |
| `DOCCHASE_WEEKENDS` | `no` | `yes`: the round of the schedule also writes on Saturday and Sunday |
| `DOCCHASE_CRON` | `0 9 * * *` | When the agent does a round by itself |
| `DOCCHASE_TIMEZONE` | `UTC` | The time zone of the days |
| `DOCCHASE_SEND_WEBHOOK` | empty | Where the messages go; empty keeps them as drafts |
| `DOCCHASE_BOOKS_URL` | empty | The address of bookkeeping-agency, such as `http://127.0.0.1:17300`. It hears what the client answered about a bank line |
| `DOCCHASE_BOOKS_TOKEN` | empty | Its API token, when its routes are not public |
| `DOCCHASE_MODEL` | `ministral3` | The model that reads the sentences |
| `DOCCHASE_ASK_MODEL` | `ministral3` | The model of the questions. It must call tools |

The words that connect a file name with a document are rows of the table
`file_words` in `data/docchase.db` (`credit card` and `amex`, `payroll` and
`gusto`...). Add your own.

## Test it

```bash
kdeps validate .
kdeps test .        # 39 tests, no model needed
```

## Limits

- The agent sees the names of the files, not what is in them. A person (or
  another step of yours) checks that the statement is the right one, and
  sends it back when it is not.
- It writes and reads English.
- For a document with a `ref`, every sentence that names it counts as the
  answer, also a question back. A person in the other system reads it.
- It does not send email by itself and does not read a mailbox: your mail
  tool calls the webhook and `POST /api/v1/replies`.
- A sentence that says two things ("the statement is attached and payroll
  comes Friday") gets one word. The file is still ticked off by its name; the
  promise can be missed, and the document is then asked for again.
- The example clients (Harbor Bakery, Pine Dental Studio, Cedar Plumbing) are
  invented.
