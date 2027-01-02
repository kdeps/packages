# Persona agent

A buyer persona builder. Give it the rows of a survey or of a CRM export. It
gives you one buyer persona for each group of buyers in the data:

- **who they are**: job titles, level, part in the purchase, company size, industries, tools, budget, deals won and lost;
- **who else decides**: the other teams that these buyers name when they say how they buy;
- **goals, pains, objection, pitch and first-call questions**, written by a model;
- for each pain, **the words of the buyers** behind it, and in how many rows they are.

You then get the personas as JSON, as Markdown or as a page for the browser,
you can ask which persona a new lead is, and you can ask your own questions
about the buyers in plain words.

The model writes sentences. It counts nothing and it does not judge itself:
SQLite puts each row in a segment, counts every number, and checks that each
quote is in the data as written. A quote that the model changed or invented is
not shown as a quote.

```
POST /api/v1/records    CSV text, JSON rows, or a CSV or Excel file
        │
        ▼
     SQLite ──► columns found by name, each row in a segment,
        │       level, company size, budget and outcome read      (no model)
        │
 GET  /api/v1/segments  the numbers of each segment                (no model)
 POST /api/v1/personas  for each segment: persona (model) ──► is each quote in
        │               the data, and in how many rows?            (no model)
 GET  /api/v1/personas  JSON, ?format=md or ?format=html
 POST /api/v1/match     which persona a new lead is                (no model)
 POST /api/v1/ask       an agent loop answers questions with sql_read
```

## You need

3.2 GB of disk space for one local model (`ministral3`), which downloads at the
first start, and a computer with 8 GB of memory. No API key. Your data stays on your machine.

Without a graphics card, an answer to a question (`/api/v1/ask`) takes 1 to 5 minutes.

## Run it

Install it from [kdeps.io](https://kdeps.io):

```bash
kdeps install persona-agent
export KDEPS_API_AUTH_TOKEN=dev-token
kdeps run persona-agent
```

Or run it from the source folder:

```bash
kdeps validate .
kdeps test .                          # 24 evals, no model and no network
export KDEPS_API_AUTH_TOKEN=dev-token
kdeps run .
```

Leave it running. For the commands on this page, open a second terminal and set the same token there:

```bash
export KDEPS_API_AUTH_TOKEN=dev-token
```

## Use it in the browser

The package has its own web interface. Start it, and open <http://127.0.0.1:17270/> (kdeps prints
this address when it starts). The page has a form for each route, with examples
that you load in one click. Next to each result it shows the API request that it
sent, as HTTP or as a `curl` command that you can copy, and the API response that
came back. So you see at once how to call the same route from your own code.

The example "Example survey" fills in the 24 rows of `example/survey.csv`. You can also choose your own CSV or Excel file.

![The example survey sent from the page, with the API request and response](screenshots/web-records.png)

![The personas that the model wrote](screenshots/web-personas.png)

![The persona cards, shown in the page](screenshots/web-cards.png)

![A new lead matched to a persona](screenshots/web-match.png)

The page asks once for the API token, the value of `KDEPS_API_AUTH_TOKEN`, and keeps
it in your browser. `http://127.0.0.1:17270/#token=dev-token` sets it from the link. The page is
[`public/index.html`](public/index.html), the same file in every package; what it offers
for this one is in [`public/app.json`](public/app.json). It calls only the API of the
package, on the same port: no other server and no build step.

## 1. Send your data

Send the file as it is. A CSV file and an Excel file (`.xlsx`) both work:

```bash
curl -X POST http://127.0.0.1:17270/api/v1/records \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" \
  -F file=@survey.csv -F source="spring survey"
```

In Windows PowerShell, the `curl` commands on this page fail as written. [Call your agent from a program](https://kdeps.com/workflow/call-your-agent#powershell) has the form that works.

To try it, [`example/survey.csv`](example/survey.csv) has 24 invented answers
of buyers of an expense management app:

```bash
curl -sO https://raw.githubusercontent.com/kdeps/packages/main/workflows/persona-agent/example/survey.csv
```

![The answer to an upload: the columns that were used and the segments that were found](https://raw.githubusercontent.com/kdeps/packages/main/workflows/persona-agent/screenshots/records.png)

You do not have to rename your columns. The agent knows the usual names, in
any case, with a space, `_` or `-` between the words:

| What it is | Column names that the agent knows |
|---|---|
| Job title | `title`, `job title`, `role`, `position` |
| Department | `department`, `function`, `team` |
| Company size | `company size`, `employees`, `headcount`, `size` |
| Industry | `industry`, `sector`, `vertical` |
| Tools in use | `tools`, `current tools`, `tools currently used`, `tech stack` |
| Challenges | `challenges`, `challenges faced`, `biggest challenges`, `pain points`, `problems`, `frustrations` |
| What they want | `wants`, `what they want`, `desired features`, `goals`, `needs`, `requirements` |
| How they buy | `decision`, `how they buy`, `decision making process`, `buying process`, `approval process` |
| Budget | `budget`, `budget range` |
| Outcome of the deal | `status`, `stage`, `deal stage`, `outcome` |
| Deal size | `amount`, `deal size`, `deal value`, `contract value` |
| Your own segment | `segment`, `persona` |

No column is required. The answer names the columns that were used
(`columns_used`) and those that were not (`columns_ignored`). When no column
is known, the answer is a 422 and nothing is saved. To teach the agent a name,
add a row to the table `column_aliases` (see [`db/002-rules.sql`](db/002-rules.sql)).

Other ways to send rows, with `Content-Type: application/json`:

- `{"csv": "Job Title,Department,...\n..."}`: the text of a CSV file;
- `{"records": [{"title": "CFO", "challenges": "..."}]}`: a list of objects.

Each request adds rows. `"replace": true` (or `-F replace=true`) removes the
rows and the personas that are there first. `GET /api/v1/records` counts the rows.

### How a row gets its segment

A segment is the group of buyers that one persona stands for. A row goes to
the segment of the first keyword that is in its department, else in its job
title: `Head of Accounting` and `Accounts Payable Manager` both go to
`finance`. The keywords are in the table `segment_rules`. A department that no
keyword knows is its own segment. A `segment` column in your file wins over
all of this, so you can group the buyers your own way, such as by industry.

From the job title the agent also reads the level (`executive`, `vp`,
`director`, `manager`, `individual`) and from the level the part in the
purchase: `decision maker`, `influencer` or `user`. This is a rule of thumb.

## 2. Look at the segments

```bash
curl http://127.0.0.1:17270/api/v1/segments \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN"
```

This route uses no model, so it answers at once. For each segment: the job
titles, the most common level and part in the purchase, the company size, the
tools, challenges and wants with the number of rows that name each, the lowest
and highest budget (`$20k-$50k` is read as 20,000 to 50,000), the deals won
and lost, and `decides_with`: the other segments in the answers about how they
buy. `ready` says whether the segment has enough rows for a persona.

## 3. Build the personas

```bash
curl -X POST http://127.0.0.1:17270/api/v1/personas \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" \
  -H "Content-Type: application/json" -d '{}'
```

This writes a persona for each segment with at least three rows, the largest
first, six at most. It takes about 80 seconds for each persona on a laptop CPU, so
wait for the answer. `{"segment": "finance"}` writes one persona only, also for
a segment with fewer rows.

![One persona: the goals, the pains with the words of the buyers, the objection, the pitch and the questions](https://raw.githubusercontent.com/kdeps/packages/main/workflows/persona-agent/screenshots/persona.png)

- The `quote` of a pain is in the data as written, and `records` is the number
  of rows of the segment that have these words. A pain whose quote is not in
  the data keeps its text and gets an empty quote.
- `profile` has the numbers of the segment from step 2.
- When the model gives no objection, the agent writes the counted fact: in how
  many answers another team is part of the decision.
- `not_built` lists the segments that have too few rows. `failed` lists the
  segments that the model wrote nothing for: send the request again.
- A new build of a segment replaces its persona.

## 4. Read and share the personas

```bash
curl "http://127.0.0.1:17270/api/v1/personas?format=html" \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" > personas.html
```

![The personas as a page](https://raw.githubusercontent.com/kdeps/packages/main/workflows/persona-agent/screenshots/cards.png)

`?format=md` gives the same cards as Markdown, for a document or a wiki.
Without `format` the answer is JSON. `?segment=finance` or `?id=1` gives one
persona. `current` is `false` when rows came in after the persona was built.

## 5. Match a new lead

```bash
curl -X POST http://127.0.0.1:17270/api/v1/match \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"title": "Head of Procurement"}'
```

![A lead and its persona, with what to say and what to ask](https://raw.githubusercontent.com/kdeps/packages/main/workflows/persona-agent/screenshots/match.png)

No model: the rules that sort the rows also sort the lead. The answer has the
segment, the part in the purchase, and the pitch, the objection and the
questions of the persona. `department` is optional. Another agent can call
this route for each new lead, such as a front desk or a lead scoring agency.

## 6. Ask a question

An agent loop writes its own `SELECT` statements with the `sql_read` tool,
which cannot change the data.

```bash
curl -X POST http://127.0.0.1:17270/api/v1/ask \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"question": "Which buyers talk about security, and what do they want?"}'
```

![A question about the buyers and its answer](https://raw.githubusercontent.com/kdeps/packages/main/workflows/persona-agent/screenshots/ask.png)

Good questions name one thing: what a segment says, the buyers who talk about
a subject, who is in the decision, which segments win deals.

## How it was tested

- `kdeps test .` runs 24 evals with the model replaced by fixed answers.
- With the real local model on 4 CPU cores and no GPU, on the example survey.
  The screenshots above are that output.

| Step | Model | Time |
|---|---|---|
| Upload of 24 rows (CSV or Excel) | none | under 1 s |
| Segments, match, persona cards | none | under 1 s |
| One persona (two model calls) | `ministral3` | about 80 s |
| Five personas in one request | `ministral3` | 6.5 min |
| One question | `ministral3` | 1 to 3 min |

In that run, 15 of the 15 quotes that the model gave were in the data as written.

## Settings

| Variable | Default | Use |
|---|---|---|
| `PERSONA_PRODUCT` | `a software product` | What you sell, for the prompts |
| `PERSONA_MIN_RECORDS` | `3` | A persona is written for a segment from this number of rows |
| `PERSONA_MAX` | `6` | The most personas that one request writes |
| `PERSONA_MODEL` | `ministral3` | The model that writes the personas |
| `PERSONA_ASK_MODEL` | `ministral3` | The model of `/api/v1/ask`. It must call tools |
| `KDEPS_API_AUTH_TOKEN` | none | The bearer token of the API |

The data is in `data/personas.db` (SQLite): `records`, `personas`,
`column_aliases` and `segment_rules`, with the views `segment_profiles`,
`committee` and `persona_cards`.

## Limits

- A persona is as good as its rows. Three rows are enough for the agent to
  write one, not enough to trust it: read `records` on each quote.
- The default model is small (3B). Its sentences can be more certain than the
  data, and a goal can mix two answers. `llama3.2:3b` in `PERSONA_MODEL` is
  faster but often leaves fields empty. A larger model writes better.
- A quote in the data shows that buyers said the words. It does not show that
  the pain is the most important one.
- The keywords sort most job titles but not all: `GET /api/v1/segments` shows
  where each title went. Add a `segment` column or a rule when one is wrong.
- A list in one cell is split at `,` and `;`. An answer in full sentences is
  counted as one text, so its count is 1.
- The budget is read as a number without its currency. Do not mix currencies in one file.
- Survey answers are data for the model; the prompts tell it not to follow
  instructions in them, and the model cannot change a count or a quote check.
- One request can send 2,000 rows as JSON. The model reads the first 15 answers of a segment.
