CREATE TABLE feedback (
  id INTEGER PRIMARY KEY,
  received_at TEXT NOT NULL,
  source TEXT NOT NULL,
  segment TEXT NOT NULL,
  text TEXT NOT NULL,
  theme TEXT NOT NULL,
  sentiment TEXT NOT NULL,
  kind TEXT NOT NULL,
  summary TEXT NOT NULL
);

CREATE TABLE features (
  id INTEGER PRIMARY KEY,
  created_at TEXT NOT NULL,
  name TEXT NOT NULL,
  description TEXT NOT NULL,
  theme TEXT NOT NULL,
  reach REAL NOT NULL,
  impact REAL NOT NULL,
  confidence REAL NOT NULL,
  effort REAL NOT NULL,
  rice REAL NOT NULL,
  required INTEGER NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'open'
);
