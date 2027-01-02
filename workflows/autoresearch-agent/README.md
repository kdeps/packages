# Autoresearch agent

An improvement loop for one file. You give it a file, a command that prints a
score, and a number of attempts. It then repeats one step: a model proposes a
change, the agent measures the score again, and the change stays only when the
score is better. Each attempt is in a log.

This is the pattern of [autoresearch](https://github.com/karpathy/autoresearch)
by Andrej Karpathy (one file, one number, a fixed budget, keep or discard), made
general: the score can be a time, a size, an error rate, or the pass rate of an
evaluation. No code of that project is in this package.

```
autoresearch.json     the file, the measurement, the check, the direction (you write it)
        │
        ▼
POST /api/v1/run {"budget": 5}
        │
        ▼
   measure the baseline
        │
        ▼
 ┌───────────┐  reads the file, the score and the earlier attempts,
 │   model   │  and calls one tool: try_change
 └─────┬─────┘
       ▼
   try_change (code, no model): change the file ─► run the check ─► measure
        │                                   better: keep       not better or broken: put back
        ▼
   again, until the budget is spent ─► the scores, each attempt, the diff

GET  /api/v1/log       the attempts of the runs in this folder
POST /api/v1/restore   put the file back as it was before the last run
```

The model only proposes text. The scores, the comparison, the decision to keep
or to put back, and the budget are code (`scripts/autoresearch.py`).

## You need

[Python 3](https://kdeps.com/workflow/programs#python),
[uv](https://kdeps.com/workflow/resources/python#install-uv), a folder with an experiment to
start it in, and 3.2 GB of disk space for one local model (`ministral3`),
which downloads at the first start. A computer with 8 GB of memory. No API key.
Without a graphics card, each attempt takes 1 to 3 minutes.

## Run it

Install it from [kdeps.io](https://kdeps.io), and start it **in the folder of
your experiment**:

```bash
kdeps install autoresearch-agent
cd my-experiment                      # has autoresearch.json
export KDEPS_API_AUTH_TOKEN=dev-token
kdeps run autoresearch-agent
```

Or run it from the source folder:

```bash
kdeps validate .
kdeps test .                          # 6 evals, no model and no network
cd example
export KDEPS_API_AUTH_TOKEN=dev-token
kdeps run ..
```

kdeps runs the Python steps with `uv`. The harness uses only the standard library.

Leave it running. For the commands on this page, open a second terminal and set the same token there:

```bash
export KDEPS_API_AUTH_TOKEN=dev-token
```

## Use it in the browser

The package has its own web interface. Start it, and open <http://127.0.0.1:17240/> (kdeps prints
this address when it starts). The page has a form for each route, with examples
that you load in one click. Next to each result it shows the API request that it
sent, as HTTP or as a `curl` command that you can copy, and the API response that
came back. So you see at once how to call the same route from your own code.

Start kdeps in the folder of your experiment, as above: the page runs the experiment of that folder.

![A run of the loop: the scores and each attempt, with the API request and response](screenshots/web-run.png)

![The log of attempts](screenshots/web-log.png)

The page asks once for the API token, the value of `KDEPS_API_AUTH_TOKEN`, and keeps
it in your browser. `http://127.0.0.1:17240/#token=dev-token` sets it from the link. The page is
[`public/index.html`](public/index.html), the same file in every package; what it offers
for this one is in [`public/app.json`](public/app.json). It calls only the API of the
package, on the same port: no other server and no build step.

## 1. Write the experiment

`autoresearch.json`, in the folder where you start kdeps:

```json
{
  "target": "wordcount.py",
  "measure": "python3 bench.py",
  "check": "python3 check.py",
  "direction": "lower",
  "goal": "Make top_words faster. It must return the same result as before.",
  "repeats": 3,
  "min_gain": 5,
  "timeout": 60
}
```

| Key | What it is | Default |
|---|---|---|
| `target` | The one file that the agent may change. A path inside the folder, at most 24 KB | required |
| `measure` | A command. The last number on the last line that it prints is the score | required |
| `direction` | `lower` or `higher`: which score is better | required |
| `check` | A command that must exit with 0, such as your tests. A change that fails it is put back and not measured | none |
| `goal` | What to improve and what must stay the same, for the model | "Improve the score." |
| `repeats` | Measurements for each attempt. The score is their median | 1 |
| `min_gain` | A change stays only when it is this many percent better than the best score | 1 |
| `timeout` | Seconds for one run of `measure` or `check` | 120 |

The folder [`example/`](example) has this experiment: a slow word counter, a
benchmark that prints milliseconds, and a check of the results.

## 2. Run the loop

```bash
curl -X POST http://127.0.0.1:17240/api/v1/run \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"budget": 4}'
```

In Windows PowerShell, the `curl` commands on this page fail as written. [Call your agent from a program](https://kdeps.com/workflow/call-your-agent#powershell) has the form that works.

This is a real run of the example with the local model `ministral3` on a
computer with 4 CPU cores and no GPU. It took 6 minutes 23 seconds:

![Four attempts: two kept, two put back](https://raw.githubusercontent.com/kdeps/packages/main/workflows/autoresearch-agent/screenshots/run.png)

The first change (a dictionary in place of a list search) made the function 143
times faster and stayed. The next two broke the file: the check failed, and the
agent put the file back. The answer also has the difference between the file
before the run and the file now:

![The diff of the file](https://raw.githubusercontent.com/kdeps/packages/main/workflows/autoresearch-agent/screenshots/diff.png)

| In the answer | What it is |
|---|---|
| `baseline`, `best`, `gainPercent` | The score before the run, the best score, and how much better it is |
| `attempts` | Each attempt: `status`, the `hypothesis` of the model, the `score`, the `reason` |
| `status` | `kept`, `reverted` (not better), `check_failed`, or `crash` (the measurement failed or ran too long) |
| `diff` | The changes that stayed, as a unified diff |

`.autoresearch/` in your folder holds `original` (the file before the run),
`best`, and `log.jsonl` with every attempt and its diff, also the ones that were
put back. The folder ignores itself in git.

## 3. Read the log, or undo the run

```bash
curl http://127.0.0.1:17240/api/v1/log -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN"
curl -X POST http://127.0.0.1:17240/api/v1/restore -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN"
```

`restore` puts the file back as it was before the last run. It refuses when the
file changed after the run.

## What the agent can and cannot do

- **The request cannot name a file or a command.** It gives only `budget`. The
  target and the commands come from `autoresearch.json`, which only a person
  with access to the folder can write. A caller of the API cannot make the
  agent run a command of their own.
- **The model has one tool.** It cannot run a command, read another file, or
  use the network. `try_change` writes the target file and nothing else, so the
  model cannot change the measurement or the check.
- **It stops at the budget**: at most 50 attempts in one run, and one run at a
  time in a folder.
- **A stopped run leaves no change that was not measured.** The next run puts
  the best measured version back first.
- The text of the file goes to the model. Do not use a file with secrets with a
  cloud model.
- `measure` and `check` are your commands and run with your rights. kdeps also
  works here with `KDEPS_PERMISSION_MODE=workspace-write`.

**The agent improves the number, not your intent.** A change that makes the
score better and breaks something that nothing measures will stay. Put what must
not change into `check`. In the run above, the model also changed a docstring
and the set of stripped characters; the check passed, so both stayed. Read the
diff before you commit it.

## Settings

| Variable | What it does | Default |
|---|---|---|
| `AUTORESEARCH_MODEL` | The model that proposes changes. It must call tools | `ministral3` |
| `AUTORESEARCH_CONFIG` | Another name for the experiment file, inside the folder | `autoresearch.json` |

A small local model gives the whole new file each time, so use it for a small
file, and expect broken attempts: in the test, `ministral3` broke a string with
both kinds of quotes in every attempt. A stronger model
(`AUTORESEARCH_MODEL=claude-sonnet-5-5` and its API key) can replace a part of a
larger file: `try_change` takes `old_text` and `new_text` for that. This package
was tested with `ministral3` only.

Each attempt is a plain chat that calls the tool, not the kdeps agent loop
(`chat.loop`). The agent loop was tested first: its own instructions made each
model call 4,700 tokens, about 7 minutes on this computer. The plain chat needs
1,600.

## Licence

Apache-2.0.
