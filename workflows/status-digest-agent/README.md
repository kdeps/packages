# Status digest agent

A team status agent. It reads the Slack channels and the Jira issues of your
team and tells you, in one message:

- the **blockers**: issues that Jira shows as blocked, and people who wrote in
  the chat that they are stuck, also when their issue is not marked in Jira;
- the **decisions** that were made in the chat, with who made them and where;
- the work **at risk**: issues past their due date, and issues in progress
  that nobody touched for days;
- what was **done**.

You get the digest as JSON and as a text for Slack. It can post the text to a
channel, and it does so by itself each working day at 09:00. You can also ask
it questions in plain words.

A model finds the blockers and the decisions in the chat: for each one it
writes one sentence and the number of a message. All else comes from the
data: the words, the person, the time, the issue, the status and every count.
A finding that points to a message that does not exist is dropped.

![The digest of the example day, with the API request and response](https://raw.githubusercontent.com/kdeps/packages/main/workflows/status-digest-agent/screenshots/web-digest.png)

```
 Slack channels ──┐                      ┌──► JSON
 (history,        │                      │
  thread replies) ├─► SQLite ─► model ───┼──► text for Slack ──► chat.postMessage
 Jira issues ─────┤   (once   (blocker   │    (on request, and each
 (search by JQL)  │   for each or        │     working day at 09:00)
 messages, issues │   message) decision?)└──► POST /api/v1/ask
 in the request ──┘                           an agent loop with sql_read
```

![A digest of the example team](https://raw.githubusercontent.com/kdeps/packages/main/workflows/status-digest-agent/screenshots/digest.png)

## You need

3.2 GB of disk space for one local model (`ministral3`), which downloads at the
first start, and a computer with 8 GB of memory. No API key. For your own digest, access to Slack or Jira; the
example needs neither.

Without a graphics card, an answer to a question (`/api/v1/ask`) takes 1 to 5 minutes.

## Run it

Install it from [kdeps.io](https://kdeps.io):

```bash
kdeps install status-digest-agent
export KDEPS_API_AUTH_TOKEN=dev-token
kdeps run status-digest-agent
```

Or run it from the source folder:

```bash
kdeps validate .
kdeps test .                          # 10 evals, no model and no network
export KDEPS_API_AUTH_TOKEN=dev-token
kdeps run .
```

Leave it running. For the commands on this page, open a second terminal and set the same token there:

```bash
export KDEPS_API_AUTH_TOKEN=dev-token
```

## Use it in the browser

The package has its own web interface. Start it, and open <http://127.0.0.1:17260/> (kdeps prints
this address when it starts). The page has a form for each route, with examples
that you load in one click. Next to each result it shows the API request that it
sent, as HTTP or as a `curl` command that you can copy, and the API response that
came back. So you see at once how to call the same route from your own code.

The example "Example day" fills in 20 chat messages and 10 issues with times of today, so you can try the digest with no Slack and no Jira.

The page asks once for the API token, the value of `KDEPS_API_AUTH_TOKEN`, and keeps
it in your browser. `http://127.0.0.1:17260/#token=dev-token` sets it from the link. The page is
[`public/index.html`](public/index.html), the same file in every package; what it offers
for this one is in [`public/app.json`](public/app.json). It calls only the API of the
package, on the same port: no other server and no build step.

## Try it without Slack and Jira

[`example/activity.json`](example/activity.json) has one day of an invented
team: 20 chat messages in two channels and 10 issues. This sends them and
prints the digest, from any folder:

```bash
curl -s https://raw.githubusercontent.com/kdeps/packages/main/workflows/status-digest-agent/example/load.py | python3 -
```

In Windows PowerShell, the `curl` commands on this page fail as written. [Call your agent from a program](https://kdeps.com/workflow/call-your-agent#powershell) has the form that works.

It takes about a minute on a laptop CPU. The picture above is its output.

## Connect Slack

1. Create a Slack app for your workspace at <https://api.slack.com/apps> and
   give its bot these scopes: `channels:history`, `channels:read`,
   `users:read`, and `chat:write` to post the digest. For private channels
   also `groups:history` and `groups:read`.
2. Install the app and invite it to each channel: `/invite @your-app`.
3. Set the token and the channel ids (the id is at the end of the channel's link):

```bash
export SLACK_BOT_TOKEN=xoxb-...
export STATUS_SLACK_CHANNELS="C0123456789, C0987654321"
export STATUS_SLACK_POST_CHANNEL=C0555555555     # where the digest goes
```

## Connect Jira

Make an API token at <https://id.atlassian.com/manage-profile/security/api-tokens>.

```bash
export JIRA_URL=https://your-team.atlassian.net
export JIRA_EMAIL=you@example.com
export JIRA_API_TOKEN=...
export STATUS_JIRA_JQL="project in (PAY, PLAT) AND (statusCategory != Done OR resolved >= -7d) ORDER BY updated DESC"
```

Slack alone works, and Jira alone works. Without `STATUS_JIRA_JQL` the agent
reads every open issue that the account sees, and those resolved in the last
7 days, up to 500.

## 1. Get the digest

```bash
curl -X POST http://127.0.0.1:17260/api/v1/digest \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"days": 1, "post": true}'
```

| Field | Meaning |
|---|---|
| `days` | The period, 1 to 31 days. Default: `STATUS_DAYS` (1). On Monday, ask for 3. |
| `post` | `true` posts the text to `STATUS_SLACK_POST_CHANNEL`, or to `channel`. |
| `sync` | `false` does not call Slack and Jira; the digest is built from what is stored. |
| `messages` | Chat messages to add: `{channel, author, text, at, id, thread}`. Only `text` is required. |
| `issues` | Issues to add: `{key, summary, status, assignee, priority, labels, due, updated, blocked_by}`. Only `key` is required. |

With `messages` and `issues` you can feed the agent from any other chat or
issue tracker (Teams, Discord, Linear, GitHub): send what you have.

![The message that the agent posts to Slack](https://raw.githubusercontent.com/kdeps/packages/main/workflows/status-digest-agent/screenshots/slack.png)

The answer has `headline`, `counts`, `blockers`, `decisions`, `at_risk`,
`done`, `text`, `posted_to` and `warnings`:

![Part of the digest as JSON](https://raw.githubusercontent.com/kdeps/packages/main/workflows/status-digest-agent/screenshots/json.png)

- A blocker with `source: jira` is an open issue whose status or label says
  blocked, or that an open issue blocks ("is blocked by"). `waiting_on` names
  that issue and its owner; `said` has what people wrote about it in the chat.
- A blocker with `source: chat` is a message. When it names an issue that
  Jira does not show as blocked, `note` says so: the board is behind the team.
- A wait that a decision in the same thread ended is not shown as a blocker.
- `warnings` says in plain words when Slack or Jira refused a call, for
  example a channel that the app is not in. The rest of the digest is still made.

`GET /api/v1/digest` shows the last digest again without any work, and
`GET /api/v1/digest?id=3` an older one.

## 2. Get it each morning

While the agent runs, it makes the digest each working day at 09:00 and posts
it to `STATUS_SLACK_POST_CHANNEL`. Change the time with `STATUS_CRON` (the five
fields of cron) and the time zone with `STATUS_TIMEZONE`:

```bash
export STATUS_CRON="30 8 * * 1-5"
export STATUS_TIMEZONE=Europe/Amsterdam
kdeps run . --plan          # shows the next time
kdeps run . --tick daily    # makes and posts one digest now
```

## 3. Ask a question

```bash
curl -X POST http://127.0.0.1:17260/api/v1/ask \
  -H "Authorization: Bearer $KDEPS_API_AUTH_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"question": "What is Ben working on, and is any of it blocked?"}'
```

An agent loop writes its own `SELECT` statements with the `sql_read` tool,
which cannot change the data, reads the rows and answers.

![Two questions and their answers](https://raw.githubusercontent.com/kdeps/packages/main/workflows/status-digest-agent/screenshots/ask.png)

## Settings

| Variable | Default | Meaning |
|---|---|---|
| `STATUS_SLACK_CHANNELS` | | Channel ids to read, with `, ` between them |
| `STATUS_SLACK_POST_CHANNEL` | | The channel that gets the digest |
| `STATUS_JIRA_JQL` | open issues, and those resolved in 7 days | The issues to read |
| `STATUS_BLOCKED_STATUSES` | `blocked; on hold; impeded; waiting` | Status names that mean blocked |
| `STATUS_BLOCKED_LABELS` | `blocked; blocker; impediment` | Labels that mean blocked |
| `STATUS_STALE_DAYS` | `5` | Days without an update before an issue in progress is at risk |
| `STATUS_DAYS` | `1` | The period of a digest |
| `STATUS_CRON`, `STATUS_TIMEZONE` | `0 9 * * 1-5`, `UTC` | When the daily digest is made |
| `STATUS_TITLE` | `Team status` | The first words of the text |
| `STATUS_TEAM` | `a software team` | What the model is told about the team |
| `STATUS_MODEL`, `STATUS_ASK_MODEL` | `ministral3` | The model that reads the chat, and the one that answers questions |
| `STATUS_MAX_MESSAGES`, `STATUS_CHUNK` | `150`, `10` | New messages read for one digest (the newest), and how many in one call |

## What was tested, and what was not

Tested with the local model `ministral3` on a machine with 4 CPUs and no GPU:

- The example (20 messages, 10 issues): the three people who wrote that they
  are stuck and both decisions were found, and nothing was invented, in 47
  seconds. One reply ("I am waiting for security to approve it") was listed as
  a blocker in one run and not in another. A question takes 1.5 to 3 minutes.
- The calls to Slack (`auth.test`, `users.list`, `conversations.info`,
  `conversations.history`, `conversations.replies`, `chat.postMessage`) and to
  Jira (`/rest/api/3/search/jql` with two pages), against a local stand-in
  that answers with the shapes of the real replies. This session could not
  reach slack.com or a Jira site, so **a real workspace was not tested**.
- A model can miss a blocker or a decision, or misread one. Each finding shows
  the message that it stands on, so a wrong one is quick to see. `llama3.2:3b`
  missed more and wrote some twice: it is not the default.

Limits: each model call reads 10 messages, so a thread that is cut between two
calls is read with less context. A message is read one time; a digest of 150
new messages takes about 8 minutes on a CPU, and messages over the limit are
read by the next digest (`counts.messages_not_read`). Comments in Jira are not
read. Up to 1000 Slack people and 999 messages for each channel and period.

## Files

| File | What it is |
|---|---|
| `workflow.yaml` | The workflow: steps, prompts, SQL and evals |
| `db/001-status.sql` | The SQLite tables and views |
| `example/activity.json`, `example/load.py` | One day of an invented team, and the script that sends it |
| `<version>.kdeps` | The package that `kdeps install` downloads |
