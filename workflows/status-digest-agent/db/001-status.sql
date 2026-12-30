-- One chat message. ts is the id of the message in its channel (the Slack ts,
-- or the id of an imported message). analysed = 1 when the model has read it.
CREATE TABLE messages (
  id INTEGER PRIMARY KEY,
  source TEXT NOT NULL DEFAULT 'slack',
  channel_id TEXT NOT NULL,
  channel TEXT NOT NULL,
  ts TEXT NOT NULL,
  at TEXT NOT NULL,
  author TEXT NOT NULL,
  text TEXT NOT NULL,
  thread_ts TEXT NOT NULL DEFAULT '',
  url TEXT NOT NULL DEFAULT '',
  analysed INTEGER NOT NULL DEFAULT 0,
  UNIQUE (channel_id, ts)
);
CREATE INDEX messages_at ON messages(at);

-- One Jira issue. category is 'new', 'indeterminate' (in progress) or 'done'.
-- blocked_by is a JSON list of {key, summary, status, done}.
-- blocked = 1 when the issue is open and its status, a label or an open
-- "is blocked by" link says so; blocked_reason says which.
CREATE TABLE issues (
  key TEXT PRIMARY KEY,
  summary TEXT NOT NULL,
  status TEXT NOT NULL,
  category TEXT NOT NULL,
  assignee TEXT NOT NULL DEFAULT '',
  priority TEXT NOT NULL DEFAULT '',
  labels TEXT NOT NULL DEFAULT '[]',
  due TEXT NOT NULL DEFAULT '',
  updated TEXT NOT NULL,
  blocked_by TEXT NOT NULL DEFAULT '[]',
  url TEXT NOT NULL DEFAULT '',
  blocked INTEGER NOT NULL DEFAULT 0,
  blocked_reason TEXT NOT NULL DEFAULT '',
  synced_at TEXT NOT NULL
);

-- A blocker or a decision that the model found in a message. The model gives
-- the kind, one sentence and the number of the message; the words, the author
-- and the time come from the message.
CREATE TABLE findings (
  id INTEGER PRIMARY KEY,
  kind TEXT NOT NULL,
  message_id INTEGER NOT NULL REFERENCES messages(id),
  summary TEXT NOT NULL,
  created_at TEXT NOT NULL,
  UNIQUE (kind, message_id)
);

CREATE TABLE digests (
  id INTEGER PRIMARY KEY,
  created_at TEXT NOT NULL,
  since TEXT NOT NULL,
  headline TEXT NOT NULL,
  text TEXT NOT NULL,
  body TEXT NOT NULL,
  posted_to TEXT NOT NULL DEFAULT ''
);

-- A finding with its message, and the first issue that the message names
-- (or, when it names none, the first message of its thread). thread is the
-- same for all messages of one thread.
CREATE VIEW chat_findings AS
SELECT f.id, f.kind, f.summary, m.author, m.channel, m.at, m.text AS said, m.url,
       m.channel_id || ' ' || CASE WHEN m.thread_ts != '' THEN m.thread_ts ELSE m.ts END AS thread,
       coalesce(
         (SELECT i.key FROM issues i
          WHERE instr(upper(m.text), i.key) > 0
            AND substr(m.text || ' ', instr(upper(m.text), i.key) + length(i.key), 1) NOT GLOB '[0-9]'
          ORDER BY instr(upper(m.text), i.key) LIMIT 1),
         (SELECT i.key FROM issues i
          WHERE instr(upper(p.text), i.key) > 0
            AND substr(p.text || ' ', instr(upper(p.text), i.key) + length(i.key), 1) NOT GLOB '[0-9]'
          ORDER BY instr(upper(p.text), i.key) LIMIT 1),
         '') AS issue_key
FROM findings f
JOIN messages m ON m.id = f.message_id
LEFT JOIN messages p ON p.channel_id = m.channel_id AND p.ts = m.thread_ts AND m.thread_ts != '';

-- An issue with what the chat says about it: chat_blocker is the newest
-- blocker that someone wrote about this issue, or ''.
CREATE VIEW work AS
SELECT i.key, i.summary, i.status, i.category, i.assignee, i.priority, i.due, i.updated,
       i.blocked, i.blocked_reason,
       coalesce((SELECT f.author || ': ' || f.said FROM chat_findings f
                 WHERE f.kind = 'blocker' AND f.issue_key = i.key
                 ORDER BY f.at DESC LIMIT 1), '') AS chat_blocker,
       i.url
FROM issues i;
