CREATE TABLE interviews (
  id INTEGER PRIMARY KEY,
  received_at TEXT NOT NULL,
  customer TEXT NOT NULL,
  segment TEXT NOT NULL,
  notes TEXT NOT NULL,
  summary TEXT NOT NULL
);

-- The empathy map: what the customer says, thinks, does and feels.
-- verbatim = 1 when the words of a "says" line are in the notes as written.
CREATE TABLE observations (
  id INTEGER PRIMARY KEY,
  interview_id INTEGER NOT NULL REFERENCES interviews(id),
  kind TEXT NOT NULL,
  text TEXT NOT NULL,
  verbatim INTEGER NOT NULL DEFAULT 0
);

-- quote = the words of the customer for this problem, only when they are in the notes.
CREATE TABLE problems (
  id INTEGER PRIMARY KEY,
  interview_id INTEGER NOT NULL REFERENCES interviews(id),
  theme TEXT NOT NULL,
  statement TEXT NOT NULL,
  quote TEXT NOT NULL DEFAULT ''
);

-- One 5 Whys chain. chain and questions are JSON lists.
CREATE TABLE analyses (
  id INTEGER PRIMARY KEY,
  created_at TEXT NOT NULL,
  interview_id INTEGER,
  theme TEXT NOT NULL DEFAULT '',
  problem TEXT NOT NULL,
  root_cause TEXT NOT NULL,
  chain TEXT NOT NULL,
  questions TEXT NOT NULL,
  proven INTEGER NOT NULL,
  steps INTEGER NOT NULL
);

CREATE INDEX problems_theme ON problems(theme);
