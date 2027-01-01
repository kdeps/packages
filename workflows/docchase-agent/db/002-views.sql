-- A document with its client and its state in one word.
--   waiting   the agent asks for it
--   promised  the client asked for time
--   decide    the client says there is none: a person decides
--   call      the agent stopped writing: a person calls
CREATE VIEW doc_view AS
SELECT d.id, d.email, c.name AS client, c.contact, d.document, d.period, d.due, d.status,
       CASE WHEN d.status <> 'missing' THEN d.status
            WHEN d.proposed = 'waive' THEN 'decide'
            WHEN c.call = 1 THEN 'call'
            WHEN d.promised_until <> '' THEN 'promised'
            ELSE 'waiting' END AS state,
       d.document || CASE WHEN d.period <> '' THEN ' (' || d.period || ')' ELSE '' END AS label,
       CASE WHEN d.due = '' THEN '' ELSE CAST(substr(d.due, 9, 2) AS INTEGER) || ' ' || coalesce((SELECT name FROM months WHERE m = substr(d.due, 6, 2)), '') END AS due_text,
       d.first_asked, d.times_asked, d.promised_until, d.proposed, d.note, d.file, d.received_at, d.received_by, d.added_at,
       CASE WHEN d.status = 'missing' AND d.due <> '' AND d.due < date('now', 'localtime')
            THEN CAST(julianday(date('now', 'localtime')) - julianday(d.due) AS INTEGER) ELSE 0 END AS days_late
FROM docs d JOIN clients c ON c.email = d.email;

-- One row for each client: how far the list is.
CREATE VIEW progress AS
SELECT c.email, c.name AS client, c.contact,
       count(d.id) AS asked,
       sum(d.status = 'received') AS received,
       sum(d.status = 'waived') AS waived,
       sum(d.status = 'missing') AS missing,
       CASE WHEN count(d.id) = 0 THEN 0 ELSE CAST(round(100.0 * sum(d.status <> 'missing') / count(d.id)) AS INTEGER) END AS percent,
       CASE WHEN count(d.id) > 0 AND sum(d.status = 'missing') = 0 THEN 'yes' ELSE 'no' END AS complete,
       c.chases AS messages_without_answer, c.chased_at AS last_message, c.replied_at AS last_answer,
       CASE WHEN c.call = 1 AND sum(d.status = 'missing') > 0 THEN 'yes' ELSE 'no' END AS to_call
FROM clients c LEFT JOIN docs d ON d.email = c.email
GROUP BY c.email;

-- For questions (POST /api/v1/ask): narrow views, each named for what it answers.
CREATE VIEW open_documents AS
SELECT client, document, period, due, days_late, state, times_asked, promised_until, note
FROM doc_view WHERE status = 'missing';

CREATE VIEW received_documents AS
SELECT client, document, period, file, received_at, received_by
FROM doc_view WHERE status = 'received';

CREATE VIEW clients_to_call AS
SELECT p.client, p.contact, p.email, p.missing AS missing_documents, p.last_message, p.messages_without_answer
FROM progress p WHERE p.to_call = 'yes';

CREATE VIEW for_a_person AS
SELECT m.id, m.at, m.client, m.email, m.body AS message, m.why
FROM messages m WHERE m.needs_person = 1;

-- What the agent may ask for now: missing, no time asked for, and no decision of a person open.
CREATE VIEW askable AS
SELECT * FROM doc_view WHERE status = 'missing' AND proposed = '' AND promised_until = '';
