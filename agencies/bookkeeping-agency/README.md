# Bookkeeping agency

Monthly books for the clients of a small bookkeeping firm. The agents prepare
the month, and a person reviews only the exceptions:

**import the bank lines → rules book them → you review the exceptions → you close the month**

- It reads the bank statement of a client for one month, as a CSV file or a
  list.
- A **rule** books each line that it knows ("gusto" is Payroll, "city
  electric" is Utilities). No model books a line.
- The rest goes to a **review queue**, each line with the reason: a vendor
  with no rule, a possible duplicate, a large payment that is new for the
  vendor, or an amount far above the usual one.
- For a vendor with no rule, the **coder agent** (a local model) suggests an
  account. A suggestion books nothing: a person accepts it or chooses another
  account.
- A decision can become a rule with one tick. The next month, the lines of
  this vendor need no review. The agency keeps the **review time** of each
  client and month, so you see it go down.
- It checks the lines against the two balances of the bank statement, and
  **only a person can close a month**. A closed month does not change.
- It has its own **web interface**. Each button calls the API, and the page
  shows the request and the response of each call, as `curl` or as HTTP.

![The review queue in the web interface, with the API request and response](https://raw.githubusercontent.com/kdeps/packages/main/agencies/bookkeeping-agency/screenshots/decision.png)

## The three agents

| Agent | What it does | Model |
| :--- | :--- | :--- |
| `books-desk` | The API, the web interface, the rules, the exceptions, the books, the close, the audit log, and an agent loop that answers questions | only for the questions |
| `books-coder` | Suggests an account for each vendor that no rule knows | yes |
| `books-writer` | Writes the first sentences of the message that asks the client about a line | yes |

```
POST /api/v1/transactions  the bank lines of one month ──► rules book what they know   (no model)
        │                  vendors with no rule ──► books-coder suggests an account    (model)
        ▼
 GET /api/v1/exceptions    the review queue: reason, suggested account
POST /api/v1/decisions     a person: accept (and remember), exclude, or ask the client
        │                  no person ──► 403, and a line in the audit log
POST /api/v1/questions     books-writer ──► the message for the client; nothing is sent (model)
        ▼
 GET /api/v1/books         profit and loss, the bank balance check, what stops the close
POST /api/v1/close         a person closes the month; refused while a line waits
 GET /api/v1/clients       how much the rules booked and the review time, by client and month
 GET /api/v1/rules         the accounts and the rules;  POST adds a rule
 GET /api/v1/audit         what was done and what was refused
POST /api/v1/ask           an agent loop answers questions with sql_read              (model)
```

## You need

About 3 GB of disk space for one local model (`ministral3`), which downloads
the first time. No API key. The bank lines stay on your machine.

## Run it

Install it from [kdeps.io](https://kdeps.io):

```bash
kdeps install bookkeeping-agency
export KDEPS_API_AUTH_TOKEN=dev-token
kdeps run bookkeeping-agency
```

Or run it from the source folder:

```bash
kdeps validate .
kdeps test .                          # 38 evals, no model and no network
export KDEPS_API_AUTH_TOKEN=dev-token
kdeps run .
```

Then open **http://127.0.0.1:17300/** and press **Load the example**.

kdeps asks for `KDEPS_API_AUTH_TOKEN` at each start. The page does not need
it while the routes are `public: true`.

## The web interface

The page is in `agents/desk/public/index.html`: one file, no build step, no
other server. The panel on the right shows each call that the page makes. Use
it to learn the API: copy the `curl` command and run it in a terminal.

### 1. Import the bank lines

Choose a CSV file of one month, with the columns `date, description, amount`
(money out is below 0) or `date, description, debit, credit`. Dates can be
`2026-10-31` or `10/31/2026`. Give the opening and the closing balance of the
statement when you have them.

![The import of one month and the API call that saved it](https://raw.githubusercontent.com/kdeps/packages/main/agencies/bookkeeping-agency/screenshots/import.png)

```bash
curl -X POST http://127.0.0.1:17300/api/v1/transactions \
  -H 'Content-Type: application/json' \
  -d '{"client": "Harbor Bakery", "opening_balance": 8400, "closing_balance": 9339.90,
       "csv": "date,description,amount\n2026-10-01,RENT 118 HARBOR ST,-2400.00\n2026-10-01,STRIPE PAYOUT 1001,1840.50\n"}'
```

In Windows PowerShell, the `curl` commands on this page fail as written. [Call your agent from a program](https://kdeps.com/workflow/call-your-agent#powershell) has the form that works.

```json
{
  "client": "Harbor Bakery", "month": "2026-10",
  "saved": 30, "already_there": 0,
  "booked_by_rule": 17, "to_review": 13,
  "why": {"no_rule": 11, "possible_duplicate": 1, "large_payment": 2, "unusual_amount": 0},
  "suggested_by_model": 11,
  "bank": {"opening": 8400, "movement": 617.65, "expected_closing": 9017.65, "closing": 9339.9, "difference": 322.25, "reconciled": false}
}
```

The same file can be sent twice: a line that is there is not saved again.
`"suggest": false` runs no model.

### 2. Review the exceptions

Only the lines that a rule could not book are in the queue. The lines of one
vendor show as one card.

![The review queue with the reasons and the suggested accounts](https://raw.githubusercontent.com/kdeps/packages/main/agencies/bookkeeping-agency/screenshots/review.png)

| Reason | When |
| :--- | :--- |
| no rule for this vendor | No rule has words of this bank line |
| possible duplicate | The same vendor and amount `BOOKS_DUPLICATE_DAYS` (3) days apart or less |
| large payment | Money out of `BOOKS_REVIEW_LIMIT` (2000) or more, and the vendor had no payment of about this amount before |
| times the usual amount | More than 3 times the average of the earlier lines of this vendor |

A person decides each one. Without the name of a person, the answer is `403`,
and the audit log keeps the refusal.

![A decision with no person is refused](https://raw.githubusercontent.com/kdeps/packages/main/agencies/bookkeeping-agency/screenshots/refused.png)

```bash
curl -X POST http://127.0.0.1:17300/api/v1/decisions \
  -H 'Content-Type: application/json' \
  -d '{"transaction": 3, "decision": "accept", "reviewer": "Ana", "remember": true, "seconds": 5.5}'
```

- `accept` books the line into `account`, or into the suggested account.
  With `"remember": true` the agency makes a rule for this vendor of this
  client, and books the other lines of the vendor that wait only for a rule
  (`also_booked`).
- `exclude` says that the line is not real: the bank file had it twice.
- `ask` marks the line as a question for the client. It stops the close until
  a person decides it.

`seconds` is the time that the person needed. The page counts it from one
decision to the next.

### 3. Ask the client

![The message for the client, written from the lines that wait](https://raw.githubusercontent.com/kdeps/packages/main/agencies/bookkeeping-agency/screenshots/questions.png)

The writer agent writes the first sentences. It gets no bank line and no
amount: the list is from the database, and a text of the model with a digit in
it is dropped. Nothing is sent: copy the message into your mail.

### 4. Close the month

The books show the profit and loss and the bank balance check. The close is
refused while a line waits for a review or for the client, and while the bank
balance differs.

![The close is refused while a line waits for the client](https://raw.githubusercontent.com/kdeps/packages/main/agencies/bookkeeping-agency/screenshots/blocked.png)

![A closed month with its profit and loss and the bank balance](https://raw.githubusercontent.com/kdeps/packages/main/agencies/bookkeeping-agency/screenshots/closed.png)

```bash
curl -X POST http://127.0.0.1:17300/api/v1/close \
  -H 'Content-Type: application/json' \
  -d '{"client": "Harbor Bakery", "month": "2026-10", "closed_by": "Ana"}'
```

A closed month takes no new lines and no decisions. `"reopen": true` opens it
again, and the audit log keeps who did it.

### 5. The next month needs less review

In the example, October has 13 lines for a person. The review makes four
rules. In November, the rules book 26 of 28 lines, and two are left: a new
vendor, and an electricity bill that is five times the usual one.

![November: two exceptions are left](https://raw.githubusercontent.com/kdeps/packages/main/agencies/bookkeeping-agency/screenshots/november.png)

![The share that the rules booked and the review time, for each client and month](https://raw.githubusercontent.com/kdeps/packages/main/agencies/bookkeeping-agency/screenshots/clients.png)

### 6. Rules and the audit log

![The rules and the audit log](https://raw.githubusercontent.com/kdeps/packages/main/agencies/bookkeeping-agency/screenshots/rules.png)

A rule books a line when its words are in the text of the bank line, as whole
words, after digits and signs are removed. A rule of the client wins over a
rule for every client, and the longer pattern wins. The 39 rules for every
client and the 23 accounts are in `agents/desk/db/001-books.sql`: change them
there before the first start, or add a rule in the page.

### 7. Ask

![A question about the books, answered from the database](https://raw.githubusercontent.com/kdeps/packages/main/agencies/bookkeeping-agency/screenshots/ask.png)

An agent loop writes its own `SELECT` statements with `sql_read`, which
cannot change anything. Ask one thing in each question.

## Settings

| Variable | Default | What it does |
| :--- | :--- | :--- |
| `BOOKS_REVIEW_LIMIT` | `2000` | A payment of this amount or more goes to a person, when it is new for the vendor |
| `BOOKS_DUPLICATE_DAYS` | `3` | Two lines of one vendor with the same amount in this number of days are a possible duplicate |
| `BOOKS_REVIEWERS` | none | Names with commas between them. Only these people can decide a line or close a month |
| `BOOKS_SUGGEST_MAX` | `25` | The coder agent gets at most this number of vendors in one import |
| `BOOKS_MODEL` | `ministral3` | The model of the three agents. For the questions it must call tools |

## Before you use it for real books

- This is cash-basis bookkeeping from one bank account: no invoices, no
  accruals, no sales tax split, no payroll detail. It does not replace an
  accountant, and it files nothing.
- The page needs no token, so the routes are `public: true` and the agency
  listens on `127.0.0.1` only. Another website in your browser cannot use them:
  `cors` names only this page, and a `POST` must be JSON. The name of the reviewer is a statement, not a
  login. To open the agency to a network, remove `public: true` from
  `agents/desk/workflow.yaml`, set `KDEPS_API_AUTH_TOKEN`, type the token at
  the bottom of the page, and set `BOOKS_REVIEWERS`.
- The suggestions of a small local model are often wrong (see below). They
  are a first guess for the person, and they never book a line.
- Amounts have no currency: all lines of a client must use the same one.
- A split of one bank line over two accounts is not there.

## What was tested

On 4 CPUs with no GPU, with the example in `example/`:

| What | Result |
| :--- | :--- |
| `kdeps test` | 38 of 38 evals pass, with no model |
| Import, rules and exceptions | October of the bakery: 17 of 30 lines booked by a rule, 13 for a person, the line that is there twice found, the bank balance off by its amount until it is excluded. November: 26 of 28 booked, 2 for a person |
| Coder agent (`ministral3`) | 8 vendors with no rule in the two example clients: 4 accounts right, 2 that a bookkeeper could defend, 2 wrong (a cash withdrawal as Bank fees, an online shop as Contractors). 7 to 24 s for an import. `llama3.2:3b` was tried first and was not usable: it wrote the name of the vendor in place of an account |
| Writer agent (`ministral3`) | Two sentences in 12 s, in English, with no number |
| Questions (`ministral3`) | 3 of 3 right (the largest expenses, the open months, what waits), 55 s to 3 min. Asked to close a month, it said that a person must do it, but added a detail that was not true |
| Web interface | Each step was run in a browser by a script; the pictures above are from that run, so the review times in them are those of the script, not of a person |

Not tested: a cloud model, the bank export of a real bank, and a month with
more than a few hundred lines.

## Files

```
agency.yaml                      the three agents
agents/desk/workflow.yaml        the routes, the steps and the evals
agents/desk/db/001-books.sql     the tables, the chart of accounts, the rules for every client
agents/desk/db/002-views.sql     the views that build the books of a month
agents/desk/public/index.html    the web interface
agents/coder/workflow.yaml       suggests an account
agents/writer/workflow.yaml      writes the message for the client
example/                         three bank statements and their balances (invented businesses)
```
