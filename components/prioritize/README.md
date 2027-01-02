# prioritize

A component that ranks a list. Give it items with numbers, and it gives back
each item with:

- a **score**: RICE (reach x impact x confidence / effort) or value / effort;
- a **rank**, with the items you mark as required first;
- a **quadrant**: `quick win`, `big bet`, `fill-in` or `time sink`;
- with a capacity, a **priority**: `must`, `should`, `could` or `wont`.

It is arithmetic only: no model, no database, no network and no script, so it
answers in a few milliseconds and the same input always gives the same answer.
Any workflow or agency can call it: a backlog, leads, support tickets, research
ideas, or the options that a model wrote in the step before.

![The ranking as a page with a value versus effort chart](screenshots/report.png)

## Install it

In the folder of your workflow or agency:

```bash
kdeps install prioritize      # into components/prioritize
kdeps info prioritize         # its inputs
```

Outside a project, the same command installs it for every project of this computer.

## Use it in the browser

The package has its own web interface. Start it, and open <http://127.0.0.1:17280/> (kdeps prints
this address when it starts). The page has a form for each route, with examples
that you load in one click. Next to each result it shows the API request that it
sent, as HTTP or as a `curl` command that you can copy, and the API response that
came back. So you see at once how to call the same route from your own code.

A component has no page of its own. This page belongs to the example workflow in [`example/`](example): start it as shown under [The example](#the-example).

![A ranked list, with the API request and response](screenshots/web-rank.png)

![The report with its chart, shown in the page](screenshots/web-report.png)

The page asks once for the API token, the value of `KDEPS_API_AUTH_TOKEN`, and keeps
it in your browser. `http://127.0.0.1:17280/#token=dev-token` sets it from the link. The page is
[`example/public/index.html`](example/public/index.html), the same file in every package; what it offers
for this one is in [`example/public/app.json`](example/public/app.json). It calls only the API of the
package, on the same port: no other server and no build step.

## Call it

```yaml
- actionId: rank
  component:
    name: prioritize
    with:
      items: "{{ input('items') }}"
      capacity: 12              # optional
```

Read the answer with `output('rank').data`: `output('rank').data.top` is the
name of the first item, `output('rank').data.table` is a Markdown table for a
prompt, a message or `toHTML()`.

### Inputs

| Input | | |
| :--- | :--- | :--- |
| `items` | required | A list of objects. Each has a `name` and the numbers of the method. Optional: `id`, and `required: true` to put the item first whatever its score |
| `method` | `auto` | `rice`, `value_effort`, or `auto`: RICE when an item has a `reach`, else value versus effort |
| `capacity` | none | The effort that is available, in the unit of your efforts (person-weeks, points, hours). With it each item gets a `priority` |
| `valueThreshold` | the median | An item with at least this value has a high value |
| `effortThreshold` | the median | An item with at most this effort has a low effort |

The numbers of an item:

| Method | Fields | Score |
| :--- | :--- | :--- |
| `rice` | `reach` (0 or more), `impact` (0 or more), `confidence` (0 to 1, or a percentage: 80 is 0.8), `effort` (above 0) | reach x impact x confidence / effort |
| `value_effort` | `value` (0 or more), `effort` (above 0) | value / effort |

A number can be text (`"40"`), as it is in a form or a CSV file.

### Output

```json
{
  "method": "rice",
  "count": 7,
  "top": "Single sign-on",
  "ranked": [
    {"rank": 1, "id": "F3", "name": "Single sign-on", "score": 105, "value": 315, "effort": 3,
     "reach": 150, "impact": 3, "confidence": 0.7, "required": true,
     "quadrant": "quick win", "priority": "must"}
  ],
  "skipped": [{"index": 7, "id": "F8", "name": "Custom themes", "problems": ["reach must be a number, 0 or more"]}],
  "thresholds": {"value": 315, "effort": 4},
  "quadrants": {"quickWins": ["..."], "bigBets": ["..."], "fillIns": ["..."], "timeSinks": ["..."]},
  "scope": {"capacity": 12, "used": 12, "left": 0, "overCapacity": false,
            "included": ["..."], "stretch": ["..."], "excluded": ["..."]},
  "table": "| rank | name | score | value | effort | quadrant | priority |\n..."
}
```

![The JSON answer](screenshots/json.png)

## The rules

- **Order.** Required items first, then the highest score. Equal scores: the
  lower effort first, then the order of your list.
- **Value.** For RICE the value of an item is reach x impact x confidence, the
  score before the effort divides it. The quadrant compares this value and the
  effort with the two thresholds.

  | | effort at most the threshold | effort above it |
  | :--- | :--- | :--- |
  | **value at least the threshold** | quick win | big bet |
  | **value below it** | fill-in | time sink |

- **Scope.** The capacity is filled in rank order. A required item is a `must`
  and always uses capacity. Another item is a `should` when it fits in what is
  left. An item that does not fit is passed over, so a smaller item after it
  can still fit. It is a `could` when it fits in 1.5 times the capacity with
  what is already chosen, and a `wont` when it does not. `scope.overCapacity`
  is true when the required items alone need more than the capacity.
- **An item with a problem** (no name, text where a number must be, an effort
  of 0) is not ranked. It is listed under `skipped` with the reason, and the
  other items are still ranked. `index` is its place in your list, from 0.
- **A call that cannot be answered** (`items` is not a list, or the method has
  another name) fails the step with status 400 and a message that says why.
- Scores and values have 2 decimals.

## The example

[`example/`](example) is a small API around the component, with the request of
the pictures above in [`example/items.json`](example/items.json):

```bash
cd example
kdeps install prioritize
kdeps test .                       # 3 evals
export KDEPS_API_AUTH_TOKEN=dev-token
kdeps run .                        # port 17280
```

Leave it running. In a second terminal, in the same folder:

```bash
export KDEPS_API_AUTH_TOKEN=dev-token

curl -X POST http://127.0.0.1:17280/api/v1/prioritize \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" \
  -H "Content-Type: application/json" -d @items.json

curl -X POST http://127.0.0.1:17280/api/v1/report \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" \
  -H "Content-Type: application/json" -d @items.json > report.html
```

`/api/v1/report` gives the page of the first picture: the chart is made with
`chart()` and the table with `toHTML()`, both from the answer of the component.

## Change it

The source is [`component.yaml`](component.yaml): one step, each line of
`before:` makes one value.

```bash
kdeps validate .
kdeps test .                       # 8 evals, no model and no network
```
