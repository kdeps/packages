-- A client of the firm. The email is the key: it is where the agent writes
-- and how it knows who wrote back.
CREATE TABLE clients (
  email TEXT PRIMARY KEY,
  name TEXT NOT NULL DEFAULT '',
  contact TEXT NOT NULL DEFAULT '',
  -- Messages of the agent with no answer since the client wrote last.
  chases INTEGER NOT NULL DEFAULT 0,
  -- The day of the last message of the agent, 'YYYY-MM-DD'.
  chased_at TEXT NOT NULL DEFAULT '',
  replied_at TEXT NOT NULL DEFAULT '',
  -- 1: the agent stopped writing (DOCCHASE_MAX_MESSAGES with no answer);
  -- a person of the team calls. An answer of the client sets it back to 0.
  call INTEGER NOT NULL DEFAULT 0,
  call_since TEXT NOT NULL DEFAULT ''
);

-- One row is one document that the firm needs from a client.
CREATE TABLE docs (
  id INTEGER PRIMARY KEY,
  -- email|document|period. A row that is sent again is not added again.
  ref TEXT NOT NULL UNIQUE,
  request TEXT NOT NULL DEFAULT '',
  email TEXT NOT NULL,
  document TEXT NOT NULL,
  -- What the document is for, in the words of the firm: 'November 2026', '2026', 'Q4 2026'.
  period TEXT NOT NULL DEFAULT '',
  -- 'YYYY-MM-DD' or ''
  due TEXT NOT NULL DEFAULT '',
  -- missing   the firm does not have it
  -- received  it arrived (the agent matched a file, or a person said so)
  -- waived    a person decided that it is not needed
  status TEXT NOT NULL DEFAULT 'missing',
  added_at TEXT NOT NULL DEFAULT '',
  first_asked TEXT NOT NULL DEFAULT '',
  times_asked INTEGER NOT NULL DEFAULT 0,
  -- The client said that it comes later: the agent does not ask before the day after this one.
  promised_until TEXT NOT NULL DEFAULT '',
  -- 'waive': the client says that there is no such document. Only a person can waive it.
  proposed TEXT NOT NULL DEFAULT '',
  -- A sentence for the client, in the next message: why a file was sent back.
  note TEXT NOT NULL DEFAULT '',
  file TEXT NOT NULL DEFAULT '',
  received_at TEXT NOT NULL DEFAULT '',
  -- file (the name of a file fits), model (the client says so and a file is there), or the name of a person
  received_by TEXT NOT NULL DEFAULT ''
);
CREATE INDEX docs_email ON docs (email, status);

-- Words that connect the name of a file with a document: a file with
-- 'amex' in its name fits a document with 'credit card' in its name. Add your own rows.
CREATE TABLE file_words (
  document_word TEXT NOT NULL,
  file_word TEXT NOT NULL,
  PRIMARY KEY (document_word, file_word)
);
INSERT INTO file_words (document_word, file_word) VALUES
  ('credit card', 'amex'), ('credit card', 'visa'), ('credit card', 'mastercard'), ('credit card', 'creditcard'), ('credit card', 'cc'),
  ('bank', 'bank'), ('checking', 'chk'), ('checking', 'checking'), ('savings', 'sav'),
  ('payroll', 'payroll'), ('payroll', 'gusto'), ('payroll', 'adp'), ('payroll', 'paychex'), ('payroll', 'wages'),
  ('sales', 'sales'), ('sales', 'pos'), ('sales', 'square'), ('sales', 'shopify'), ('sales', 'stripe'),
  ('loan', 'loan'), ('loan', 'mortgage'), ('lease', 'lease'),
  ('invoice', 'invoice'), ('invoice', 'inv'), ('receipt', 'receipt'),
  ('inventory', 'inventory'), ('inventory', 'stock'),
  ('tax', 'tax'), ('vat', 'vat'), ('insurance', 'insurance'), ('insurance', 'policy'),
  ('mileage', 'mileage'), ('mileage', 'miles'), ('1099', '1099'), ('w-2', 'w2');

-- Every message, in and out. state of a message out: draft (nothing sends
-- it: DOCCHASE_SEND_WEBHOOK is not set), sent or failed.
CREATE TABLE messages (
  id INTEGER PRIMARY KEY,
  request TEXT NOT NULL DEFAULT '',
  at TEXT NOT NULL,
  direction TEXT NOT NULL CHECK (direction IN ('in', 'out')),
  email TEXT NOT NULL,
  client TEXT NOT NULL DEFAULT '',
  -- out: request, reminder, last_reminder, thanks
  -- in:  reply
  kind TEXT NOT NULL,
  subject TEXT NOT NULL DEFAULT '',
  body TEXT NOT NULL,
  -- in: the names of the files that came with it, as a JSON list
  files TEXT NOT NULL DEFAULT '[]',
  state TEXT NOT NULL DEFAULT 'draft',
  -- in: what the agent understood
  understood TEXT NOT NULL DEFAULT '',
  -- in: 1 while a person of the team must read it; why says what for
  needs_person INTEGER NOT NULL DEFAULT 0,
  why TEXT NOT NULL DEFAULT ''
);
CREATE INDEX messages_email ON messages (email, id);
CREATE INDEX messages_request ON messages (request);

-- What happened, for the report and for questions.
CREATE TABLE events (
  id INTEGER PRIMARY KEY,
  request TEXT NOT NULL DEFAULT '',
  at TEXT NOT NULL,
  -- asked, received, promised, no_file, waive_proposed, waived, sent_back,
  -- reopened, to_call, complete
  event TEXT NOT NULL,
  email TEXT NOT NULL DEFAULT '',
  client TEXT NOT NULL DEFAULT '',
  doc_id INTEGER NOT NULL DEFAULT 0,
  document TEXT NOT NULL DEFAULT '',
  by TEXT NOT NULL DEFAULT '',
  detail TEXT NOT NULL DEFAULT ''
);
CREATE INDEX events_request ON events (request);

-- The facts of one request, so that every statement of the request reads
-- the same time and the same settings.
CREATE TABLE req (
  request TEXT PRIMARY KEY,
  now TEXT NOT NULL,
  today TEXT NOT NULL,
  firm TEXT NOT NULL DEFAULT '',
  gap_days INTEGER NOT NULL DEFAULT 3,
  max_messages INTEGER NOT NULL DEFAULT 3,
  weekends INTEGER NOT NULL DEFAULT 0,
  promise_days INTEGER NOT NULL DEFAULT 3,
  email TEXT NOT NULL DEFAULT '',
  said TEXT NOT NULL DEFAULT '',
  files TEXT NOT NULL DEFAULT '[]',
  -- What the model wrote, as lines '1=SENT'.
  heard TEXT NOT NULL DEFAULT '',
  hint_sent INTEGER NOT NULL DEFAULT 0,
  hint_later INTEGER NOT NULL DEFAULT 0,
  hint_none INTEGER NOT NULL DEFAULT 0,
  -- The day until which the client asked for time.
  until TEXT NOT NULL DEFAULT ''
);

-- The open documents of the client of one reply, and what the agent decides for each.
CREATE TABLE marks (
  request TEXT NOT NULL,
  doc_id INTEGER NOT NULL,
  n INTEGER NOT NULL,
  -- sent, later, none or '': what the model chose
  model TEXT NOT NULL DEFAULT '',
  -- The file whose name fits this document best.
  file TEXT NOT NULL DEFAULT '',
  -- 1: a sentence with "we have no ..." names this document, and the model did not say so
  maybe_none INTEGER NOT NULL DEFAULT 0,
  -- received, no_file, later, propose_waive or ''
  verdict TEXT NOT NULL DEFAULT '',
  decided_by TEXT NOT NULL DEFAULT '',
  PRIMARY KEY (request, doc_id)
);

-- Rows of a request before they are checked.
CREATE TABLE incoming (
  id INTEGER PRIMARY KEY,
  request TEXT NOT NULL,
  client TEXT, contact TEXT, email TEXT, document TEXT, period TEXT, due TEXT, status TEXT,
  problem TEXT NOT NULL DEFAULT ''
);

CREATE TABLE months (m TEXT PRIMARY KEY, name TEXT NOT NULL);
INSERT INTO months VALUES ('01', 'January'), ('02', 'February'), ('03', 'March'), ('04', 'April'), ('05', 'May'), ('06', 'June'),
  ('07', 'July'), ('08', 'August'), ('09', 'September'), ('10', 'October'), ('11', 'November'), ('12', 'December');
