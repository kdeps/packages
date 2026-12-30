-- The chart of accounts. kind: 'income' and 'expense' are in the profit and
-- loss; 'other' is money that moves and is not a profit or a loss. The hint
-- tells the coder agent when the account fits.
CREATE TABLE accounts (
  name TEXT PRIMARY KEY,
  key TEXT NOT NULL UNIQUE,
  kind TEXT NOT NULL CHECK (kind IN ('income', 'expense', 'other')),
  hint TEXT NOT NULL DEFAULT '',
  sort INTEGER NOT NULL DEFAULT 0
);

-- A rule books a bank line by itself: when the words of "pattern" are in the
-- text of the bank line, the line goes to "account". client '' is a rule for
-- every client. A person makes a rule for one client in the review.
CREATE TABLE rules (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  client TEXT NOT NULL DEFAULT '',
  pattern TEXT NOT NULL,
  direction TEXT NOT NULL DEFAULT 'any' CHECK (direction IN ('any', 'in', 'out')),
  account TEXT NOT NULL REFERENCES accounts(name),
  source TEXT NOT NULL DEFAULT 'default',
  created_by TEXT NOT NULL DEFAULT '',
  created_at TEXT NOT NULL DEFAULT '',
  UNIQUE (client, pattern, direction)
);

CREATE TABLE clients (
  key TEXT PRIMARY KEY,
  name TEXT NOT NULL
);

-- One month of one client. A closed month does not change.
CREATE TABLE months (
  client TEXT NOT NULL,
  month TEXT NOT NULL,
  opening REAL,
  closing REAL,
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'closed')),
  closed_by TEXT NOT NULL DEFAULT '',
  closed_at TEXT NOT NULL DEFAULT '',
  PRIMARY KEY (client, month)
);

-- One line of the bank statement. amount: money in is above 0, money out is
-- below 0. vendor: the text of the line in lowercase with no digits and no
-- signs, so that "SQ *MILLSTONE 0412" and "SQ *MILLSTONE 0419" are the same.
-- status:
--   auto      a rule booked it and nothing was unusual
--   review    an exception: it waits for a person
--   waiting   a person asked the client about it
--   reviewed  a person booked it
--   excluded  a person said that it is not a real line (a duplicate)
CREATE TABLE transactions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  client TEXT NOT NULL,
  month TEXT NOT NULL,
  date TEXT NOT NULL,
  description TEXT NOT NULL,
  vendor TEXT NOT NULL,
  amount REAL NOT NULL,
  seq INTEGER NOT NULL DEFAULT 1,
  account TEXT,
  suggested TEXT,
  suggested_by TEXT NOT NULL DEFAULT '',
  reasons TEXT NOT NULL DEFAULT '',
  status TEXT NOT NULL DEFAULT 'review' CHECK (status IN ('auto', 'review', 'waiting', 'reviewed', 'excluded')),
  decided_by TEXT NOT NULL DEFAULT '',
  decided_at TEXT NOT NULL DEFAULT '',
  note TEXT NOT NULL DEFAULT '',
  request TEXT NOT NULL DEFAULT '',
  UNIQUE (client, date, description, amount, seq)
);
CREATE INDEX transactions_month ON transactions (client, month, status);
CREATE INDEX transactions_vendor ON transactions (client, vendor);

-- The time that a person spent on each decision.
CREATE TABLE reviews (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  txn INTEGER NOT NULL,
  client TEXT NOT NULL,
  month TEXT NOT NULL,
  reviewer TEXT NOT NULL,
  decision TEXT NOT NULL,
  seconds REAL NOT NULL DEFAULT 0,
  at TEXT NOT NULL
);

CREATE TABLE audit (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  at TEXT NOT NULL,
  actor TEXT NOT NULL,
  action TEXT NOT NULL,
  outcome TEXT NOT NULL,
  detail TEXT NOT NULL DEFAULT ''
);

-- Work tables of one request.
CREATE TABLE imports (
  request TEXT PRIMARY KEY,
  client TEXT NOT NULL,
  month TEXT NOT NULL,
  closed INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE incoming (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  request TEXT NOT NULL,
  n INTEGER NOT NULL,
  date TEXT NOT NULL DEFAULT '',
  description TEXT NOT NULL DEFAULT '',
  vendor TEXT NOT NULL DEFAULT '',
  amount REAL,
  problem TEXT NOT NULL DEFAULT ''
);
CREATE INDEX incoming_request ON incoming (request);

-- The bank lines that the coder agent gets: one for each vendor with no rule.
CREATE TABLE to_code (
  request TEXT NOT NULL,
  n INTEGER NOT NULL,
  vendor TEXT NOT NULL,
  line TEXT NOT NULL,
  PRIMARY KEY (request, n)
);

INSERT INTO accounts (name, key, kind, hint, sort) VALUES
  ('Sales',              'sales',              'income',  'money in from customers, card payouts, deposits of the till', 1),
  ('Interest income',    'interest income',    'income',  'interest that the bank paid', 2),
  ('Other income',       'other income',       'income',  'money in that is not a sale: a refund of a tax, a grant', 3),
  ('Cost of goods sold', 'cost of goods sold', 'expense', 'ingredients, stock, materials and packaging that go into what is sold', 10),
  ('Advertising',        'advertising',        'expense', 'ads, print, signs, sponsoring', 11),
  ('Bank fees',          'bank fees',          'expense', 'fees of the bank and of the card processor', 12),
  ('Contractors',        'contractors',        'expense', 'people and firms paid for work, with no payroll: cleaning, repairs, freelancers', 13),
  ('Insurance',          'insurance',          'expense', 'insurance premiums', 14),
  ('Meals',              'meals',              'expense', 'restaurants, cafes and food for a business meeting', 15),
  ('Office supplies',    'office supplies',    'expense', 'paper, ink, small things for the office or the shop', 16),
  ('Payroll',            'payroll',            'expense', 'wages and payroll taxes', 17),
  ('Professional fees',  'professional fees',  'expense', 'accountant, lawyer, consultant', 18),
  ('Rent',               'rent',               'expense', 'rent of the shop or the office', 19),
  ('Software',           'software',           'expense', 'software and online subscriptions', 20),
  ('Taxes and licenses', 'taxes and licenses', 'expense', 'permits, licenses, taxes paid to a city or a state', 21),
  ('Travel',             'travel',             'expense', 'flights, hotels, taxis, parking', 22),
  ('Utilities',          'utilities',          'expense', 'electricity, gas, water, phone, internet, waste', 23),
  ('Vehicle',            'vehicle',            'expense', 'fuel and repairs of a vehicle', 24),
  ('Equipment',          'equipment',          'other',   'a machine or a device that will be used for years', 30),
  ('Loan payment',       'loan payment',       'other',   'a payment on a loan or a lease', 31),
  ('Owner draw',         'owner draw',         'other',   'money that the owner took out, and private spending', 32),
  ('Sales tax payable',  'sales tax payable',  'other',   'sales tax sent to the state', 33),
  ('Transfer',           'transfer',           'other',   'money moved between two accounts of the business', 34);

-- Rules for every client. The pattern is one or more whole words.
INSERT INTO rules (client, pattern, direction, account) VALUES
  ('', 'stripe', 'in', 'Sales'),
  ('', 'square', 'in', 'Sales'),
  ('', 'card settlement', 'in', 'Sales'),
  ('', 'cash deposit', 'in', 'Sales'),
  ('', 'interest paid', 'in', 'Interest income'),
  ('', 'payroll', 'out', 'Payroll'),
  ('', 'gusto', 'out', 'Payroll'),
  ('', 'adp', 'out', 'Payroll'),
  ('', 'rent', 'out', 'Rent'),
  ('', 'insurance', 'out', 'Insurance'),
  ('', 'service fee', 'out', 'Bank fees'),
  ('', 'monthly fee', 'out', 'Bank fees'),
  ('', 'overdraft', 'out', 'Bank fees'),
  ('', 'wire fee', 'out', 'Bank fees'),
  ('', 'google ads', 'out', 'Advertising'),
  ('', 'facebk', 'out', 'Advertising'),
  ('', 'meta ads', 'out', 'Advertising'),
  ('', 'electric', 'out', 'Utilities'),
  ('', 'water', 'out', 'Utilities'),
  ('', 'gas co', 'out', 'Utilities'),
  ('', 'comcast', 'out', 'Utilities'),
  ('', 'verizon', 'out', 'Utilities'),
  ('', 'adobe', 'out', 'Software'),
  ('', 'google workspace', 'out', 'Software'),
  ('', 'microsoft', 'out', 'Software'),
  ('', 'quickbooks', 'out', 'Software'),
  ('', 'slack', 'out', 'Software'),
  ('', 'zoom', 'out', 'Software'),
  ('', 'staples', 'out', 'Office supplies'),
  ('', 'office depot', 'out', 'Office supplies'),
  ('', 'shell', 'out', 'Vehicle'),
  ('', 'chevron', 'out', 'Vehicle'),
  ('', 'uber', 'out', 'Travel'),
  ('', 'lyft', 'out', 'Travel'),
  ('', 'airlines', 'out', 'Travel'),
  ('', 'sales tax', 'out', 'Sales tax payable'),
  ('', 'loan pmt', 'out', 'Loan payment'),
  ('', 'loan payment', 'out', 'Loan payment'),
  ('', 'transfer', 'any', 'Transfer');
