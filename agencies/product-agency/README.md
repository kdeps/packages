# Product agency

An AI product desk for a software team. It files each piece of user feedback
under a theme, ranks the candidate features by RICE score with the feedback
behind each one, and writes the scope of a release for the capacity that the
team has.

The models read and write text. The numbers are never left to a model: the
RICE score, the rank, the scope and the risks are computed in SQLite.

```
POST /api/v1/feedback                POST /api/v1/features
        │                                     │ no model
        ▼                                     ▼
 ┌──────────────┐  theme, sentiment,   RICE = reach x impact x confidence / effort
 │   analyst    │  kind, summary              │
 └──────┬───────┘                             │
        └──────────────► SQLite ◄─────────────┘
                           │
        GET /api/v1/backlog│  features by RICE, with the feedback count of their theme
                           │
        POST /api/v1/plan  │  scope for a capacity: must, should, could, wont + risks
                           ▼
                     ┌───────────┐
                     │  planner  │  the goal and the reason for the scope, in words
                     └───────────┘
        POST /api/v1/ask      an agent loop answers questions of the team with sql_read
```

## You need

5.5 GB of disk space for two local models (`llama3.2:3b` and `ministral3`), which
download at the first start, and a computer with 16 GB of memory. No API key.

Without a graphics card, an answer to a question (`/api/v1/ask`) takes 1 to 5 minutes.

## Run it

Install it from [kdeps.io](https://kdeps.io):

```bash
kdeps install product-agency
export KDEPS_API_AUTH_TOKEN=dev-token
kdeps run product-agency
```

Or run it from the source folder:

```bash
kdeps validate .
kdeps test .                          # 18 evals, no model and no network
export KDEPS_API_AUTH_TOKEN=dev-token
kdeps run .
```

Leave it running. For the commands on this page, open a second terminal and set the same token there:

```bash
export KDEPS_API_AUTH_TOKEN=dev-token
```

## Use it in the browser

The package has its own web interface. Start it, and open <http://127.0.0.1:17210/> (kdeps prints
this address when it starts). The page has a form for each route, with examples
that you load in one click. Next to each result it shows the API request that it
sent, as HTTP or as a `curl` command that you can copy, and the API response that
came back. So you see at once how to call the same route from your own code.

![Feedback filed under a theme, with the API request and response](screenshots/web-feedback.png)

![The backlog by RICE score](screenshots/web-backlog.png)

![The scope of a release](screenshots/web-plan.png)

The page asks once for the API token, the value of `KDEPS_API_AUTH_TOKEN`, and keeps
it in your browser. `http://127.0.0.1:17210/#token=dev-token` sets it from the link. The page is
[`agents/desk/public/index.html`](agents/desk/public/index.html), the same file in every package; what it offers
for this one is in [`agents/desk/public/app.json`](agents/desk/public/app.json). It calls only the API of the
package, on the same port: no other server and no build step.

## 1. File the feedback

```bash
curl -X POST http://127.0.0.1:17210/api/v1/feedback \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"text": "The lead list takes 20 seconds to load since scoring was turned on.", "source": "support", "segment": "Enterprise"}'
```

In Windows PowerShell, the `curl` commands on this page fail as written. [Call your agent from a program](https://kdeps.com/workflow/call-your-agent#powershell) has the form that works.

```json
{
  "success": true,
  "data": {
    "id": 7,
    "theme": "performance",
    "sentiment": "negative",
    "kind": "problem",
    "summary": "Lead list takes 20 seconds to load with scoring enabled.",
    "theme_count": 1
  }
}
```

This answer and the pictures below are from a real run with `llama3.2:3b` on a
computer with 4 CPU cores and no GPU, about 15 seconds for each piece of feedback:

![A piece of feedback and its theme](https://raw.githubusercontent.com/kdeps/packages/main/agencies/product-agency/screenshots/feedback.png)

| Field | Required | Use |
|---|---|---|
| `text` | yes | The words of the user, at most 4000 characters |
| `source` | no | Where it came from, such as `support`, `survey` or `interview` |
| `segment` | no | The group of the user, such as `enterprise` or a region. Use it to compare groups with `/api/v1/ask` |

A theme that is not in `PRODUCT_THEMES` becomes `other`. The feedback is saved
also when the model fails.

## 2. Add the features

```bash
curl -X POST http://127.0.0.1:17210/api/v1/features \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"name": "Faster lead list", "theme": "performance", "reach": 2500, "impact": 1, "confidence": 90, "effort": 3}'
```

| Field | Required | Use |
|---|---|---|
| `name` | yes | The name of the feature |
| `reach` | yes | The number of users that it reaches in a quarter |
| `impact` | yes | From 0.25 (minimal) to 3 (massive) |
| `confidence` | yes | How sure the team is of reach and impact, a percentage from 1 to 100 |
| `effort` | yes | Person-weeks |
| `theme` | no | One of the themes. It joins the feature to the feedback |
| `required` | no | `true` for a feature that the release must have, whatever its score |
| `description` | no | A sentence for the team |

The score is `reach x impact x confidence / 100 / effort`. Here it is
2500 x 1 x 0.9 / 3 = 750. `GET /api/v1/backlog` lists the open features, the
required ones first and then by score. `evidence` is the count of feedback
under the theme of the feature that is not praise.

## 3. Plan a release

```bash
curl -X POST http://127.0.0.1:17210/api/v1/plan \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"release": "2.4", "capacity": 14, "goal": "Sales reps trust the lead score and act on it."}'
```

![The scope of a release for 14 person-weeks](https://raw.githubusercontent.com/kdeps/packages/main/agencies/product-agency/screenshots/plan.png)

(The picture shows five fields of each feature; the answer has all of them.)

`capacity` is in person-weeks. The desk takes the features in rank order and
adds up their effort:

| Priority | Rule | In the answer |
|---|---|---|
| `must` | The feature is `required` | `in_scope` |
| `should` | The effort so far fits the capacity | `in_scope` |
| `could` | The effort so far fits 1.5 times the capacity | `stretch` |
| `wont` | All after that | `left_out` |

`risks` are numbers too: a feature in scope with a confidence under 60%, a
feature that takes more than 40% of the capacity, a theme with feedback that
the scope does not cover, and required features that need more than the
capacity (`overcommitted`).

`goal` and `rationale` are the words of the planner agent. A small model can
word a reason loosely, as in the picture: act on the lists and the risks, and
read the rationale as a draft. When the model fails, the answer has the same
scope and risks, with the goal that you gave.

## Ask the data

`POST /api/v1/ask` is an agent loop: the model writes its own `SELECT`
statements with the `sql_read` tool, reads the rows and answers. `sql_read`
cannot change the data.

```bash
curl -X POST http://127.0.0.1:17210/api/v1/ask \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"question": "Which theme has the most feedback, and what do users say under it?"}'
```

![A question about the feedback and its answer](https://raw.githubusercontent.com/kdeps/packages/main/agencies/product-agency/screenshots/ask.png)

This run used `ministral3` and took about four minutes on 4 CPU cores. Good
questions name one thing: the count for each theme, the problems under a
theme, the sentiment of each segment ("Is feedback from one region more
negative?") or the feedback about a subject.

## Agents

| Agent | Role | Model |
|---|---|---|
| `product-desk` | Entry. Saves, scores, ranks, chooses the scope and the risks. Answers `/api/v1/ask` with an agent loop | for `/api/v1/ask` only |
| `product-analyst` | Theme, sentiment, kind and summary of one piece of feedback | yes |
| `product-planner` | The goal of a release and the reason for its scope | yes |

## Settings

| Variable | Default | Use |
|---|---|---|
| `PRODUCT_NAME` | `a business software product` | What the product is, for the prompts |
| `PRODUCT_THEMES` | `accuracy, transparency, fairness, performance, usability, integration, onboarding, pricing, other` | The themes, with `, ` between them |
| `PRODUCT_MODEL` | `llama3.2:3b` | The model of the analyst and the planner |
| `PRODUCT_ASK_MODEL` | `ministral3` | The model of `/api/v1/ask`. It must call tools |
| `KDEPS_API_AUTH_TOKEN` | none | The bearer token of the API |

The data is in `agents/desk/data/product.db` (SQLite).

## Limits

- The scope is in rank order: a large feature that does not fit is not skipped
  for a smaller one below it.
- A feature is joined to feedback by its theme only, not by its meaning.
- Feedback text is data for the models; the prompts tell them not to follow
  instructions in it, and no model can change a score or the scope.
