-- A document can come from another system, such as a bank line of
-- bookkeeping-agency. "source" is the name of the document there
-- ('books:14'). When its state changes, the agent tells that system
-- (DOCCHASE_BOOKS_URL); "notify" is 1 until it knows.
ALTER TABLE docs ADD COLUMN source TEXT NOT NULL DEFAULT '';
ALTER TABLE docs ADD COLUMN notify INTEGER NOT NULL DEFAULT 0;
-- The sentences of the client about this document.
ALTER TABLE docs ADD COLUMN said TEXT NOT NULL DEFAULT '';
CREATE INDEX docs_source ON docs (source);

ALTER TABLE incoming ADD COLUMN source TEXT NOT NULL DEFAULT '';
ALTER TABLE incoming ADD COLUMN note TEXT NOT NULL DEFAULT '';

ALTER TABLE marks ADD COLUMN said TEXT NOT NULL DEFAULT '';
ALTER TABLE marks ADD COLUMN source TEXT NOT NULL DEFAULT '';

-- 1: DOCCHASE_BOOKS_URL is set, so the other system gets the answers.
ALTER TABLE req ADD COLUMN linked INTEGER NOT NULL DEFAULT 0;

-- docs.proposed can now also be 'answer': the client answered in words
-- about a document of another system, and sent no file. The agent stops
-- asking, and a person decides (there, or here).
DROP VIEW doc_view;
CREATE VIEW doc_view AS
SELECT d.id, d.email, c.name AS client, c.contact, d.document, d.period, d.due, d.status,
       CASE WHEN d.status <> 'missing' THEN d.status
            WHEN d.proposed <> '' THEN 'decide'
            WHEN c.call = 1 THEN 'call'
            WHEN d.promised_until <> '' THEN 'promised'
            ELSE 'waiting' END AS state,
       d.document || CASE WHEN d.period <> '' THEN ' (' || d.period || ')' ELSE '' END AS label,
       CASE WHEN d.due = '' THEN '' ELSE CAST(substr(d.due, 9, 2) AS INTEGER) || ' ' || coalesce((SELECT name FROM months WHERE m = substr(d.due, 6, 2)), '') END AS due_text,
       d.first_asked, d.times_asked, d.promised_until, d.proposed, d.note, d.file, d.received_at, d.received_by, d.added_at,
       CASE WHEN d.status = 'missing' AND d.due <> '' AND d.due < date('now', 'localtime')
            THEN CAST(julianday(date('now', 'localtime')) - julianday(d.due) AS INTEGER) ELSE 0 END AS days_late,
       d.source, d.said
FROM docs d JOIN clients c ON c.email = d.email;

-- What another system must hear: one row for each document of it whose
-- state changed.
--   asked     the agent asks for it (again)
--   later     the client asked for time
--   received  a file is there
--   answered  the client answered in words, with no file
--   none      the client says that there is none, or a person here waived it
CREATE VIEW to_tell AS
SELECT d.id, d.source AS ref,
       CASE WHEN d.status = 'received' THEN 'received'
            WHEN d.status = 'waived' THEN 'none'
            WHEN d.proposed = 'waive' THEN 'none'
            WHEN d.proposed = 'answer' THEN 'answered'
            WHEN d.promised_until <> '' THEN 'later'
            ELSE 'asked' END AS state,
       d.file, d.said, d.promised_until AS until, d.received_by AS by,
       d.document || CASE WHEN d.period <> '' THEN ' (' || d.period || ')' ELSE '' END AS document
FROM docs d WHERE d.source <> '' AND d.notify = 1;

-- The short names of a bank statement, and what a client writes.
INSERT OR IGNORE INTO file_words (document_word, file_word) VALUES
  ('amzn', 'amazon'), ('atm', 'cash'), ('atm', 'withdrawal'), ('pypl', 'paypal'), ('sq *', 'square'), ('goog', 'google'), ('msft', 'microsoft');
