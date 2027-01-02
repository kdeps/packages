-- With docchase-agent next to the agency (BOOKS_DOCCHASE_URL), a bank line
-- that a person marks as a question becomes a document request there: that
-- agent writes to the client, reminds, and gives the answer back.

-- Where the document agent writes.
ALTER TABLE clients ADD COLUMN email TEXT NOT NULL DEFAULT '';
ALTER TABLE clients ADD COLUMN contact TEXT NOT NULL DEFAULT '';

-- The document request of a bank line. doc_state:
--   ''        nothing was asked (or the document agent does not know yet)
--   asked     the document agent asks the client
--   later     the client asked for time, until doc_until
--   received  a file came; doc_file is its name
--   answered  the client answered in words; doc_said has them
--   none      the client says that there is no document
--   closed    a person decided the line; the document agent stopped asking
ALTER TABLE transactions ADD COLUMN doc_state TEXT NOT NULL DEFAULT '';
ALTER TABLE transactions ADD COLUMN doc_file TEXT NOT NULL DEFAULT '';
ALTER TABLE transactions ADD COLUMN doc_said TEXT NOT NULL DEFAULT '';
ALTER TABLE transactions ADD COLUMN doc_until TEXT NOT NULL DEFAULT '';
ALTER TABLE transactions ADD COLUMN doc_at TEXT NOT NULL DEFAULT '';
-- The request that changed the document last.
ALTER TABLE transactions ADD COLUMN doc_request TEXT NOT NULL DEFAULT '';

CREATE TABLE month_names (m TEXT PRIMARY KEY, name TEXT NOT NULL);
INSERT INTO month_names VALUES ('01', 'January'), ('02', 'February'), ('03', 'March'), ('04', 'April'), ('05', 'May'), ('06', 'June'),
  ('07', 'July'), ('08', 'August'), ('09', 'September'), ('10', 'October'), ('11', 'November'), ('12', 'December');

DROP VIEW txn_docs;
CREATE VIEW txn_docs AS
SELECT t.id, t.client, t.month, t.status, t.date,
       json_object(
         'id', t.id, 'date', t.date, 'description', t.description, 'vendor', t.vendor, 'amount', t.amount,
         'status', t.status, 'account', t.account,
         'suggested', t.suggested, 'suggested_by', NULLIF(t.suggested_by, ''),
         'reasons', json(CASE WHEN t.reasons = '' THEN '[]' ELSE '["' || replace(replace(t.reasons, '"', ''), '; ', '","') || '"]' END),
         'decided_by', NULLIF(t.decided_by, ''), 'note', NULLIF(t.note, ''),
         'document', CASE WHEN t.doc_state = '' THEN NULL ELSE json_object(
           'state', t.doc_state, 'file', NULLIF(t.doc_file, ''), 'client_said', NULLIF(t.doc_said, ''),
           'until', NULLIF(t.doc_until, ''), 'at', NULLIF(t.doc_at, '')) END) AS doc
FROM transactions t;

-- What the document agent must hear, as the rows of its checklist: a line
-- that waits for the client and was not sent yet ('missing' there: ask for
-- it), and a line that a person decided while the agent still asks
-- ('waived' there: stop asking).
CREATE VIEW doc_sync AS
SELECT t.id, 'books:' || t.id AS ref, c.name AS client, c.contact, c.email,
       CASE WHEN t.amount < 0 THEN 'Receipt for ' ELSE 'Invoice or note for the money in from ' END
         || trim(t.description) || ', ' || printf('%.2f', abs(t.amount)) || ' on '
         || CAST(substr(t.date, 9, 2) AS INTEGER) || ' ' || coalesce((SELECT name FROM month_names WHERE m = substr(t.date, 6, 2)), '') AS document,
       coalesce((SELECT name FROM month_names WHERE m = substr(t.month, 6, 2)), '') || ' ' || substr(t.month, 1, 4) AS period,
       t.note,
       CASE WHEN t.status = 'waiting' THEN 'missing' ELSE 'waived' END AS status
FROM transactions t JOIN clients c ON c.key = t.client
WHERE c.email <> ''
  AND ((t.status = 'waiting' AND t.doc_state = '')
    OR (t.status IN ('reviewed', 'excluded') AND t.doc_state IN ('asked', 'later', 'answered', 'none')));
