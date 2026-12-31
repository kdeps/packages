-- One row is one place in the calendar: a service at a time, with or without
-- a client. Every time is the local time of the business, 'YYYY-MM-DD HH:MM'.
CREATE TABLE slots (
  id INTEGER PRIMARY KEY,
  -- The id of the booking system, or start|provider|service. A row that is
  -- sent again with the same ref is not added a second time.
  ref TEXT NOT NULL UNIQUE,
  request TEXT NOT NULL DEFAULT '',
  service TEXT NOT NULL,
  provider TEXT NOT NULL DEFAULT '',
  start_at TEXT NOT NULL,
  minutes INTEGER NOT NULL DEFAULT 30,
  -- What the visit is worth, for the report.
  value REAL NOT NULL DEFAULT 0,
  -- open       nobody has it
  -- booked     a client has it and did not confirm yet
  -- confirmed  the client said yes
  -- moving     the client asked for another time and got a list to choose from
  -- attended, no_show  what happened (POST /api/v1/outcomes)
  status TEXT NOT NULL DEFAULT 'open',
  client TEXT NOT NULL DEFAULT '',
  phone TEXT NOT NULL DEFAULT '',
  booked_at TEXT NOT NULL DEFAULT '',
  reminders INTEGER NOT NULL DEFAULT 0,
  reminded_at TEXT NOT NULL DEFAULT '',
  -- '', 'waitlist' or 'move': how the client got this place
  filled_from TEXT NOT NULL DEFAULT '',
  -- While moving: the ids of the free places that the client can choose, as a JSON list.
  options TEXT NOT NULL DEFAULT ''
);
CREATE INDEX slots_phone ON slots (phone, start_at);
CREATE INDEX slots_start ON slots (status, start_at);

-- What is known of a client. The risk of a no-show is counted from this.
CREATE TABLE clients (
  phone TEXT PRIMARY KEY,
  name TEXT NOT NULL DEFAULT '',
  visits INTEGER NOT NULL DEFAULT 0,
  no_shows INTEGER NOT NULL DEFAULT 0,
  cancels INTEGER NOT NULL DEFAULT 0,
  -- Cancelled less than NOSHOW_LATE_HOURS before the start.
  late_cancels INTEGER NOT NULL DEFAULT 0
);

-- People who want an earlier or another place. The one who waits longest is
-- asked first.
CREATE TABLE waitlist (
  id INTEGER PRIMARY KEY,
  client TEXT NOT NULL,
  phone TEXT NOT NULL,
  service TEXT NOT NULL,
  -- '' is any provider
  provider TEXT NOT NULL DEFAULT '',
  -- 'YYYY-MM-DD' or '': the days that are possible for this person
  from_day TEXT NOT NULL DEFAULT '',
  to_day TEXT NOT NULL DEFAULT '',
  joined_at TEXT NOT NULL,
  -- waiting, offered, booked or removed
  status TEXT NOT NULL DEFAULT 'waiting',
  UNIQUE (phone, service)
);

-- A free place that was offered to one person of the waitlist.
CREATE TABLE offers (
  id INTEGER PRIMARY KEY,
  request TEXT NOT NULL DEFAULT '',
  slot_id INTEGER NOT NULL,
  waitlist_id INTEGER NOT NULL,
  phone TEXT NOT NULL,
  client TEXT NOT NULL,
  -- open, accepted, declined, expired (no answer in time) or taken
  status TEXT NOT NULL DEFAULT 'open',
  created_at TEXT NOT NULL,
  closed_at TEXT NOT NULL DEFAULT '',
  closed_request TEXT NOT NULL DEFAULT ''
);
CREATE INDEX offers_phone ON offers (phone, status);
CREATE INDEX offers_slot ON offers (slot_id, status);

-- Every message, in and out. state of a message out: draft (nothing sends
-- it: NOSHOW_SEND_WEBHOOK is not set), sent or failed.
CREATE TABLE messages (
  id INTEGER PRIMARY KEY,
  request TEXT NOT NULL DEFAULT '',
  at TEXT NOT NULL,
  direction TEXT NOT NULL CHECK (direction IN ('in', 'out')),
  phone TEXT NOT NULL,
  client TEXT NOT NULL DEFAULT '',
  -- out: reminder, last_call, confirmed, cancelled, move_options, moved, kept,
  --      slot_offer, slot_booked, slot_taken, on_waitlist, handoff, no_free_time
  -- in:  reply
  kind TEXT NOT NULL,
  slot_id INTEGER,
  body TEXT NOT NULL,
  state TEXT NOT NULL DEFAULT 'draft',
  -- in: what the agent understood, and who decided it (keyword, model or rules)
  understood TEXT NOT NULL DEFAULT '',
  decided_by TEXT NOT NULL DEFAULT '',
  -- in: 1 while a person of the team must read and answer it
  needs_person INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX messages_phone ON messages (phone, id);
CREATE INDEX messages_request ON messages (request);

-- What happened, for the report and for questions.
CREATE TABLE events (
  id INTEGER PRIMARY KEY,
  request TEXT NOT NULL DEFAULT '',
  at TEXT NOT NULL,
  -- reminded, confirmed, cancelled, late_cancel, move_asked, moved, kept,
  -- offered, filled, offer_declined, offer_expired, offer_taken, handoff,
  -- attended, no_show
  event TEXT NOT NULL,
  slot_id INTEGER,
  client TEXT NOT NULL DEFAULT '',
  phone TEXT NOT NULL DEFAULT '',
  service TEXT NOT NULL DEFAULT '',
  start_at TEXT NOT NULL DEFAULT '',
  value REAL NOT NULL DEFAULT 0,
  detail TEXT NOT NULL DEFAULT ''
);

-- The facts of one request, so that every statement of the request reads
-- the same time and the same decision.
CREATE TABLE req (
  request TEXT PRIMARY KEY,
  now TEXT NOT NULL,
  business TEXT NOT NULL DEFAULT '',
  remind_h INTEGER NOT NULL DEFAULT 48,
  last_h INTEGER NOT NULL DEFAULT 24,
  notice_h INTEGER NOT NULL DEFAULT 2,
  late_h INTEGER NOT NULL DEFAULT 24,
  offer_min INTEGER NOT NULL DEFAULT 30,
  phone TEXT NOT NULL DEFAULT '',
  said TEXT NOT NULL DEFAULT '',
  kind TEXT NOT NULL DEFAULT '',
  intent TEXT NOT NULL DEFAULT '',
  decided_by TEXT NOT NULL DEFAULT '',
  slot_id INTEGER NOT NULL DEFAULT 0,
  offer_id INTEGER NOT NULL DEFAULT 0,
  pick INTEGER NOT NULL DEFAULT 0,
  -- 1: the agent acted, and a person must read the message too (a question in it).
  flag INTEGER NOT NULL DEFAULT 0,
  -- The place that the client gets, when it is still free; else 0.
  target INTEGER NOT NULL DEFAULT 0,
  -- The place that becomes free by this request; else 0.
  released INTEGER NOT NULL DEFAULT 0
);

-- Rows of a request before they are checked.
CREATE TABLE incoming (
  id INTEGER PRIMARY KEY,
  request TEXT NOT NULL,
  ref TEXT, client TEXT, phone TEXT, service TEXT, provider TEXT,
  start_at TEXT, minutes INTEGER, value REAL, status TEXT,
  visits INTEGER, no_shows INTEGER, booked_at TEXT,
  from_day TEXT, to_day TEXT,
  problem TEXT NOT NULL DEFAULT ''
);
