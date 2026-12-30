-- One bank line as a document.
CREATE VIEW txn_docs AS
SELECT t.id, t.client, t.month, t.status, t.date,
       json_object(
         'id', t.id, 'date', t.date, 'description', t.description, 'vendor', t.vendor, 'amount', t.amount,
         'status', t.status, 'account', t.account,
         'suggested', t.suggested, 'suggested_by', NULLIF(t.suggested_by, ''),
         'reasons', json(CASE WHEN t.reasons = '' THEN '[]' ELSE '["' || replace(replace(t.reasons, '"', ''), '; ', '","') || '"]' END),
         'decided_by', NULLIF(t.decided_by, ''), 'note', NULLIF(t.note, '')) AS doc
FROM transactions t;

-- The numbers of one month: how much the agents booked by themselves, how
-- much is left for a person, and how long the person needed.
CREATE VIEW month_stats AS
SELECT m.client, c.name AS client_name, m.month, m.status, m.opening, m.closing, m.closed_by, m.closed_at,
       (SELECT count(*) FROM transactions t WHERE t.client = m.client AND t.month = m.month) AS transactions,
       (SELECT count(*) FROM transactions t WHERE t.client = m.client AND t.month = m.month AND t.status = 'auto') AS automatic,
       (SELECT count(*) FROM transactions t WHERE t.client = m.client AND t.month = m.month AND t.status = 'review') AS to_review,
       (SELECT count(*) FROM transactions t WHERE t.client = m.client AND t.month = m.month AND t.status = 'waiting') AS waiting,
       (SELECT count(*) FROM transactions t WHERE t.client = m.client AND t.month = m.month AND t.status = 'reviewed') AS reviewed,
       (SELECT count(*) FROM transactions t WHERE t.client = m.client AND t.month = m.month AND t.status = 'excluded') AS excluded,
       (SELECT round(coalesce(sum(t.amount), 0), 2) FROM transactions t WHERE t.client = m.client AND t.month = m.month AND t.status <> 'excluded') AS movement,
       (SELECT round(coalesce(sum(r.seconds), 0), 0) FROM reviews r WHERE r.client = m.client AND r.month = m.month) AS review_seconds,
       (SELECT count(*) FROM reviews r WHERE r.client = m.client AND r.month = m.month) AS decisions
FROM months m JOIN clients c ON c.key = m.client;

-- The profit and loss of one month: one row for each account that has lines.
-- total is above 0 for income and for an expense; a refund lowers the expense.
CREATE VIEW pl AS
SELECT t.client, t.month, a.name AS account, a.kind, a.sort,
       count(*) AS lines,
       round(sum(CASE WHEN a.kind = 'expense' THEN -t.amount ELSE t.amount END), 2) AS total
FROM transactions t JOIN accounts a ON a.name = t.account
WHERE t.status IN ('auto', 'reviewed')
GROUP BY t.client, t.month, a.name;

-- The books of one month as a document.
CREATE VIEW month_docs AS
SELECT s.client, s.month,
       json_object(
         'client', s.client_name, 'month', s.month, 'status', s.status,
         'closed_by', NULLIF(s.closed_by, ''), 'closed_at', NULLIF(s.closed_at, ''),
         'transactions', s.transactions, 'booked_by_rule', s.automatic, 'booked_by_a_person', s.reviewed,
         'to_review', s.to_review, 'waiting_for_client', s.waiting, 'excluded', s.excluded,
         'automatic_percent', CASE WHEN s.transactions > 0 THEN round(s.automatic * 100.0 / s.transactions, 0) ELSE 0 END,
         'review_minutes', round(s.review_seconds / 60.0, 1),
         'income', json(coalesce((SELECT json_group_array(json_object('account', account, 'lines', lines, 'total', total)) FROM (SELECT * FROM pl p WHERE p.client = s.client AND p.month = s.month AND p.kind = 'income' ORDER BY p.sort)), '[]')),
         'expenses', json(coalesce((SELECT json_group_array(json_object('account', account, 'lines', lines, 'total', total)) FROM (SELECT * FROM pl p WHERE p.client = s.client AND p.month = s.month AND p.kind = 'expense' ORDER BY p.total DESC, p.sort)), '[]')),
         'not_in_profit_and_loss', json(coalesce((SELECT json_group_array(json_object('account', account, 'lines', lines, 'total', total)) FROM (SELECT * FROM pl p WHERE p.client = s.client AND p.month = s.month AND p.kind = 'other' ORDER BY p.sort)), '[]')),
         'total_income', (SELECT round(coalesce(sum(total), 0), 2) FROM pl p WHERE p.client = s.client AND p.month = s.month AND p.kind = 'income'),
         'total_expenses', (SELECT round(coalesce(sum(total), 0), 2) FROM pl p WHERE p.client = s.client AND p.month = s.month AND p.kind = 'expense'),
         'net_profit', (SELECT round(coalesce(sum(CASE WHEN p.kind = 'income' THEN total WHEN p.kind = 'expense' THEN -total ELSE 0 END), 0), 2) FROM pl p WHERE p.client = s.client AND p.month = s.month),
         'bank', json_object(
           'opening', s.opening, 'movement', s.movement,
           'expected_closing', CASE WHEN s.opening IS NOT NULL THEN round(s.opening + s.movement, 2) END,
           'closing', s.closing,
           'difference', CASE WHEN s.opening IS NOT NULL AND s.closing IS NOT NULL THEN round(s.closing - s.opening - s.movement, 2) END,
           'reconciled', CASE WHEN s.opening IS NULL OR s.closing IS NULL THEN NULL
                              WHEN abs(s.closing - s.opening - s.movement) < 0.005 THEN json('true') ELSE json('false') END),
         'blockers', json((SELECT json_group_array(b) FROM (
             SELECT s.to_review || ' lines wait for a review' AS b WHERE s.to_review > 0
             UNION ALL SELECT s.waiting || ' lines wait for an answer of the client' WHERE s.waiting > 0
             UNION ALL SELECT 'the bank balance differs by ' || printf('%.2f', s.closing - s.opening - s.movement) || ': a line is missing, or one is there twice'
                       WHERE s.opening IS NOT NULL AND s.closing IS NOT NULL AND abs(s.closing - s.opening - s.movement) >= 0.005
             UNION ALL SELECT 'the month has no lines' WHERE s.transactions = 0)))
       ) AS doc
FROM month_stats s;
