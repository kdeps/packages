-- What the kitchen keeps. "name" is the item in lowercase; "label" is the
-- name as it was sent. An item is needed when on_hand is below par.
CREATE TABLE items (
  name TEXT PRIMARY KEY,
  label TEXT NOT NULL,
  category TEXT NOT NULL DEFAULT '',
  unit TEXT NOT NULL DEFAULT '',
  on_hand REAL NOT NULL DEFAULT 0,
  par REAL NOT NULL DEFAULT 0,
  counted_at TEXT NOT NULL DEFAULT '',
  counted_by TEXT NOT NULL DEFAULT ''
);

CREATE TABLE suppliers (
  name TEXT PRIMARY KEY,
  -- The smallest order, in money, that the supplier delivers.
  min_order REAL NOT NULL DEFAULT 0
);

-- One line of the price list of a supplier: a pack of pack_qty units of the
-- item for pack_price. prev_price is the price before the last change.
CREATE TABLE offers (
  supplier TEXT NOT NULL,
  item TEXT NOT NULL,
  label TEXT NOT NULL,
  pack_qty REAL NOT NULL DEFAULT 1,
  pack_price REAL NOT NULL,
  prev_price REAL,
  lead_days INTEGER NOT NULL DEFAULT 1,
  updated_at TEXT NOT NULL DEFAULT '',
  PRIMARY KEY (supplier, item)
);

-- The substitutions that the kitchen permits: when no supplier offers "item"
-- in time, the agent can order "substitute". No other substitution is made.
CREATE TABLE substitutions (
  item TEXT NOT NULL,
  substitute TEXT NOT NULL,
  PRIMARY KEY (item, substitute)
);

CREATE TABLE orders (
  id INTEGER PRIMARY KEY,
  request TEXT NOT NULL DEFAULT '',
  supplier TEXT NOT NULL,
  -- draft, placed, rejected or received
  status TEXT NOT NULL DEFAULT 'draft',
  total REAL NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL,
  decided_by TEXT NOT NULL DEFAULT '',
  decided_at TEXT NOT NULL DEFAULT '',
  reason TEXT NOT NULL DEFAULT ''
);

CREATE TABLE order_lines (
  id INTEGER PRIMARY KEY,
  order_id INTEGER,
  request TEXT NOT NULL DEFAULT '',
  supplier TEXT NOT NULL,
  -- item is what is ordered; wanted is what the kitchen needs. They differ
  -- when the line is a permitted substitution.
  item TEXT NOT NULL,
  wanted TEXT NOT NULL,
  label TEXT NOT NULL,
  unit TEXT NOT NULL DEFAULT '',
  need REAL NOT NULL,
  packs INTEGER NOT NULL,
  pack_qty REAL NOT NULL,
  pack_price REAL NOT NULL,
  line_total REAL NOT NULL,
  substitute INTEGER NOT NULL DEFAULT 0,
  -- The change of the price since the list before, in percent, or NULL.
  price_change REAL,
  -- The number of offers that were compared, and what the dearest costs
  -- for the same quantity.
  offers INTEGER NOT NULL DEFAULT 1,
  dearest_total REAL
);

-- Every action that changes something or that is refused, with the rule of
-- the policy that applied.
CREATE TABLE audit (
  id INTEGER PRIMARY KEY,
  at TEXT NOT NULL,
  actor TEXT NOT NULL,
  action TEXT NOT NULL,
  rule TEXT NOT NULL DEFAULT '',
  outcome TEXT NOT NULL,
  detail TEXT NOT NULL DEFAULT ''
);

-- The rows of one request, before they are checked and saved. "problem"
-- says why a row is not used.
CREATE TABLE incoming (
  id INTEGER PRIMARY KEY,
  request TEXT NOT NULL,
  source TEXT NOT NULL,
  label TEXT,
  category TEXT,
  unit TEXT,
  on_hand REAL,
  par REAL,
  problem TEXT NOT NULL DEFAULT ''
);

CREATE TABLE incoming_offers (
  id INTEGER PRIMARY KEY,
  request TEXT NOT NULL,
  supplier TEXT NOT NULL,
  item TEXT NOT NULL,
  label TEXT NOT NULL,
  pack_qty REAL NOT NULL,
  pack_price REAL NOT NULL,
  lead_days INTEGER NOT NULL,
  min_order REAL,
  substitute_for TEXT NOT NULL DEFAULT ''
);
