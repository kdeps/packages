-- What the agent can do by itself. Change a rule here, then start again.
--   allow    the agent does it, and nothing is written to the audit log
--   log      the agent does it, and the audit log keeps a line
--   approve  a person must do it: the request names the approver
--   deny     nobody can do it through this agent
CREATE TABLE policy (
  action TEXT PRIMARY KEY,
  rule TEXT NOT NULL CHECK (rule IN ('allow', 'log', 'approve', 'deny')),
  description TEXT NOT NULL
);

INSERT INTO policy (action, rule, description) VALUES
  ('read_stock',   'allow',   'Read the stock counts and the price lists'),
  ('update_stock', 'log',     'Save a stock count or a price list'),
  ('draft_order',  'log',     'Compare the offers and write draft orders'),
  ('place_order',  'approve', 'Place an order with a supplier'),
  ('reject_order', 'approve', 'Reject a draft order');

-- One order as a document, with its lines, the checks for the approver and
-- the text of the order for the supplier.
CREATE VIEW line_docs AS
SELECT l.*,
       trim(
         CASE WHEN l.substitute = 1 THEN 'substitute for ' || l.wanted || '; ' ELSE '' END ||
         CASE WHEN l.price_change >= 10 THEN 'price up ' || CAST(round(l.price_change) AS INTEGER) || '% since the last list; ' ELSE '' END, '; ') AS flags,
       CASE WHEN l.dearest_total IS NOT NULL AND l.dearest_total > l.line_total
            THEN round(l.dearest_total - l.line_total, 2) ELSE 0 END AS saving
FROM order_lines l;

CREATE VIEW order_docs AS
SELECT o.id, o.status, o.supplier, o.created_at,
       json_object(
         'id', o.id, 'supplier', o.supplier, 'status', o.status, 'total', o.total,
         'created_at', o.created_at,
         'decided_by', o.decided_by, 'decided_at', o.decided_at, 'reason', o.reason,
         'saving', (SELECT round(coalesce(sum(saving), 0), 2) FROM line_docs l WHERE l.order_id = o.id),
         'checks', json(coalesce((
           SELECT json_group_array(c) FROM (
             SELECT l.label || ': ' || l.flags AS c FROM line_docs l WHERE l.order_id = o.id AND l.flags <> ''
             UNION ALL
             SELECT 'the total ' || printf('%.2f', o.total) || ' is below the minimum order of ' || o.supplier || ' (' || printf('%.2f', s.min_order) || ')'
             FROM suppliers s WHERE s.name = o.supplier AND s.min_order > o.total
           )), '[]')),
         'lines', json(coalesce((
           SELECT json_group_array(json_object(
             'item', l.label, 'for', l.wanted, 'need', l.need, 'unit', l.unit,
             'packs', l.packs, 'pack_qty', l.pack_qty, 'pack_price', l.pack_price,
             'line_total', l.line_total, 'offers_compared', l.offers, 'saving', l.saving, 'flags', l.flags))
           FROM line_docs l WHERE l.order_id = o.id), '[]')),
         'message',
           'Purchase order ' || o.id || ' for ' || o.supplier || char(10) ||
           coalesce((SELECT group_concat('- ' || l.packs || ' x ' || l.label || ' (pack of ' || (CASE WHEN l.pack_qty = CAST(l.pack_qty AS INTEGER) THEN CAST(CAST(l.pack_qty AS INTEGER) AS TEXT) ELSE CAST(l.pack_qty AS TEXT) END) ||
                              CASE WHEN l.unit <> '' THEN ' ' || l.unit ELSE '' END || ') at ' || printf('%.2f', l.pack_price) || ' = ' || printf('%.2f', l.line_total), char(10))
                     FROM order_lines l WHERE l.order_id = o.id), '') || char(10) ||
           'Total: ' || printf('%.2f', o.total)
       ) AS doc
FROM orders o;

-- Each item with every offer for it, the cheapest for one unit first.
CREATE VIEW offer_docs AS
SELECT i.name, i.label, i.category,
       json_object(
         'item', i.label, 'category', i.category, 'unit', i.unit,
         'on_hand', i.on_hand, 'par', i.par,
         'need', CASE WHEN i.on_hand < i.par THEN round(i.par - i.on_hand, 3) ELSE 0 END,
         'offers', json(coalesce((
           SELECT json_group_array(json_object(
             'supplier', supplier, 'item', label, 'pack_qty', pack_qty, 'pack_price', pack_price,
             'unit_price', round(pack_price / pack_qty, 4), 'lead_days', lead_days,
             'substitute', json(CASE WHEN sub = 1 THEN 'true' ELSE 'false' END),
             'price_change', CASE WHEN prev_price > 0 THEN round((pack_price - prev_price) * 100.0 / prev_price, 1) END))
           FROM (SELECT o.*, CASE WHEN o.item = i.name THEN 0 ELSE 1 END AS sub
                 FROM offers o
                 WHERE o.pack_qty > 0 AND (o.item = i.name OR o.item IN (SELECT substitute FROM substitutions s WHERE s.item = i.name))
                 ORDER BY sub, o.pack_price / o.pack_qty, o.lead_days, o.supplier)), '[]'))
       ) AS doc
FROM items i;

-- For questions: one row for each offer, with the price of one unit and its
-- place among the offers for the same item (1 is the cheapest).
CREATE VIEW prices AS
SELECT o.item, o.supplier, o.label AS product, o.pack_qty, o.pack_price,
       round(o.pack_price / o.pack_qty, 2) AS unit_price, o.lead_days,
       row_number() OVER (PARTITION BY o.item ORDER BY o.pack_price / o.pack_qty, o.lead_days, o.supplier) AS place
FROM offers o WHERE o.pack_qty > 0;
