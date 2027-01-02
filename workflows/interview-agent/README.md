# Interview agent

A user research agent. Give it the notes of your customer interviews, one by
one. It gives you:

- an **empathy map** of each interview: what the customer says, thinks, does and feels;
- the **problems that customers keep repeating**, counted by interview, with their own words;
- a **5 Whys chain** to the root cause of a problem, in which each cause is marked
  as `evidence` (the notes show it) or `assumption` (the model reasoned it), with
  the questions to ask in the next interview;
- answers to your own questions about the interviews, in plain words.

The models read and write text. They never judge themselves: SQLite counts the
interviews, and SQLite checks that a quote or a proof is in the notes as
written. A quote that the model changed or invented is not shown as a quote.

```
POST /api/v1/interviews   notes of one interview
        │
        ▼
  empathy map (model) ──► problems, each with a quote and a theme (model)
        │                              │
        └────────────► SQLite ◄────────┘   is the quote in the notes? (no model)
                          │
 GET  /api/v1/themes      │  which themes are in 2 or more interviews (no model)
 POST /api/v1/whys        │  5 Whys for one interview, or for a repeated theme
                          │  each cause: evidence or assumption (no model)
 POST /api/v1/ask         │  an agent loop answers questions with sql_read
```

## You need

5.5 GB of disk space for two local models (`llama3.2:3b` and `ministral3`), which
download at the first start, and a computer with 16 GB of memory. No API key.

Without a graphics card, an answer to a question (`/api/v1/ask`) takes 1 to 5 minutes.

## Run it

Install it from [kdeps.io](https://kdeps.io):

```bash
kdeps install interview-agent
export KDEPS_API_AUTH_TOKEN=dev-token
kdeps run interview-agent
```

Or run it from the source folder:

```bash
kdeps validate .
kdeps test .                          # 17 evals, no model and no network
export KDEPS_API_AUTH_TOKEN=dev-token
kdeps run .
```

Leave it running. For the commands on this page, open a second terminal and set the same token there:

```bash
export KDEPS_API_AUTH_TOKEN=dev-token
```

## Use it in the browser

The package has its own web interface. Start it, and open <http://127.0.0.1:17250/> (kdeps prints
this address when it starts). The page has a form for each route, with examples
that you load in one click. Next to each result it shows the API request that it
sent, as HTTP or as a `curl` command that you can copy, and the API response that
came back. So you see at once how to call the same route from your own code.

The example "Add all 5 example interviews" sends the example interviews one by one and then opens the themes.

![An interview with its problems and empathy map, and the API request and response](screenshots/web-interview.png)

![The themes that customers repeat, after the five example interviews were added in one click](screenshots/web-themes.png)

![A 5 Whys chain](screenshots/web-whys.png)

The page asks once for the API token, the value of `KDEPS_API_AUTH_TOKEN`, and keeps
it in your browser. `http://127.0.0.1:17250/#token=dev-token` sets it from the link. The page is
[`public/index.html`](public/index.html), the same file in every package; what it offers
for this one is in [`public/app.json`](public/app.json). It calls only the API of the
package, on the same port: no other server and no build step.

## Try it with the example interviews

[`example/interviews.json`](example/interviews.json) has five invented
interviews about an invoicing tool. This sends them all, from any folder:

```bash
curl -s https://raw.githubusercontent.com/kdeps/packages/main/workflows/interview-agent/example/load.py | python3 -
```

In Windows PowerShell, the `curl` commands on this page fail as written. [Call your agent from a program](https://kdeps.com/workflow/call-your-agent#powershell) has the form that works.

Each interview takes about a minute on a laptop CPU. To send your own, give
the script a file with the same fields: `python3 load.py my-interviews.json`.

## 1. Send the notes of an interview

`notes` is required: your notes or the transcript, at most 8000 characters.
`customer` and `segment` are optional.

```bash
curl -X POST http://127.0.0.1:17250/api/v1/interviews \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"customer": "Mara, office manager", "segment": "agency", "notes": "Mara runs the office of a 12-person design agency. Every Friday she reads the hours of each project in the time tracker and types them into the invoice. \"I type the same hours twice,\" she said. Last month she billed a client for 14 hours where the tracker had 41. She tried to import a CSV file, but our import page rejected it. \"The import said invalid file and nothing else, so I gave up.\""}'
```

![The empathy map and the problems of one interview](https://raw.githubusercontent.com/kdeps/packages/main/workflows/interview-agent/screenshots/interview.png)

- `in_notes` is `true` when the words of a `says` line are in the notes as written.
- The `quote` of a problem is empty when the words that the model gave are not in the notes.
- `also_in` is the number of other interviews with a problem under the same theme.
- When the model fails, the notes are still saved, with `"analysed": false`.

`GET /api/v1/interviews` lists the interviews. `GET /api/v1/interviews?id=1` shows one again.

## 2. See what customers keep repeating

```bash
curl http://127.0.0.1:17250/api/v1/themes \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN"
```

![The themes that are in more than one interview](https://raw.githubusercontent.com/kdeps/packages/main/workflows/interview-agent/screenshots/themes.png)

A theme counts once for each interview, however often one customer came back to
it. `repeated` has the themes of two or more interviews, `once` has the others.
Each theme has its `evidence`: the customer, the problem and the quote.
`?segment=agency` counts one segment only. This route uses no model, so it
answers at once.

## 3. Find the root cause with 5 Whys

For a theme that customers repeat. The agent reads the notes of the newest six
interviews that have this theme:

```bash
curl -X POST http://127.0.0.1:17250/api/v1/whys \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"theme": "manual work"}'
```

![A 5 Whys chain for a theme that five customers share](https://raw.githubusercontent.com/kdeps/packages/main/workflows/interview-agent/screenshots/whys.png)

Or for one interview: `{"interview_id": 1}`. The chain starts from the first
problem of that interview; give `"problem": "..."` to start from another one.

- `basis` is `evidence` when the proof of the model is in the notes as written,
  and `assumption` when it is not. The `verdict` counts them.
- `next_questions` are for the next interview: they test the assumptions.
- When the model writes no chain, the answer is a 502 and nothing is saved.

## 4. Ask a question

An agent loop writes its own `SELECT` statements with the `sql_read` tool,
which cannot change the data.

```bash
curl -X POST http://127.0.0.1:17250/api/v1/ask \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"question": "What do customers say about integration?"}'
```

![A question about the interviews and its answer](https://raw.githubusercontent.com/kdeps/packages/main/workflows/interview-agent/screenshots/ask.png)

Good questions name one thing: the problems under a theme, what customers
feel, the interviews about a subject, the root causes found so far.

## How it was tested

- `kdeps test .` runs 17 evals with the models replaced by fixed answers.
- With the real local models on 4 CPU cores and no GPU, on the five example
  interviews. The screenshots above are that output.

| Step | Model | Time |
|---|---|---|
| One interview (two model calls) | `llama3.2:3b` | 40 to 55 s |
| Themes | none | under 1 s |
| 5 Whys of one interview | `ministral3` | about 1 min |
| 5 Whys of a theme (five interviews) | `ministral3` | about 2 min |
| One question | `ministral3` | about 4 min |

## Settings

| Variable | Default | Use |
|---|---|---|
| `INTERVIEW_PRODUCT` | `a software product` | What your product is, for the prompts |
| `INTERVIEW_THEMES` | eight themes, see `workflow.yaml` | The themes, with `; ` between them. Each is `name` or `name: when it fits` |
| `INTERVIEW_REPEAT_MIN` | `2` | A theme is repeated from this number of interviews |
| `INTERVIEW_MODEL` | `llama3.2:3b` | The model that reads an interview |
| `INTERVIEW_WHYS_MODEL` | `ministral3` | The model of the 5 Whys |
| `INTERVIEW_ASK_MODEL` | `ministral3` | The model of `/api/v1/ask`. It must call tools |
| `KDEPS_API_AUTH_TOKEN` | none | The bearer token of the API |

The data is in `data/interviews.db` (SQLite): `interviews`, `observations`,
`problems` and `analyses`.

## Limits

- The default models are small (3B). They find two or three problems in an
  interview and can miss one, and they can file a problem under a theme that
  fits only partly. A larger model in `INTERVIEW_MODEL` and
  `INTERVIEW_WHYS_MODEL` reads more carefully.
- `evidence` means that the words are in the notes. It does not mean that the
  words prove the cause: read the chain before you act on it.
- A cause in a chain for a theme can be true for some of the customers only.
- A question with two parts often gets an answer to one part. Ask one thing.
- Interview notes are data for the models; the prompts tell them not to follow
  instructions in the notes, and no model can change a count or a mark.
- Interview notes can hold personal data. Everything stays on your machine
  with the default local models.
