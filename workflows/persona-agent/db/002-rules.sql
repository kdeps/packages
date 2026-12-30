INSERT INTO column_aliases (alias, field) VALUES
  ('title', 'title'), ('job title', 'title'), ('jobtitle', 'title'), ('role', 'title'), ('position', 'title'), ('job role', 'title'),
  ('department', 'department'), ('function', 'department'), ('team', 'department'), ('job function', 'department'),
  ('company size', 'company_size'), ('employees', 'company_size'), ('number of employees', 'company_size'), ('headcount', 'company_size'), ('size', 'company_size'),
  ('industry', 'industry'), ('sector', 'industry'), ('vertical', 'industry'),
  ('tools', 'tools'), ('current tools', 'tools'), ('tools currently used', 'tools'), ('tools used', 'tools'), ('tech stack', 'tools'), ('current solution', 'tools'),
  ('challenges', 'challenges'), ('challenges faced', 'challenges'), ('biggest challenges', 'challenges'), ('biggest challenge', 'challenges'), ('pain points', 'challenges'), ('pains', 'challenges'), ('problems', 'challenges'), ('frustrations', 'challenges'),
  ('wants', 'wants'), ('what they want', 'wants'), ('desired features', 'wants'), ('desired features in solution', 'wants'), ('goals', 'wants'), ('needs', 'wants'), ('requirements', 'wants'), ('must haves', 'wants'),
  ('decision', 'decision'), ('how they buy', 'decision'), ('decision making process', 'decision'), ('decision process', 'decision'), ('buying process', 'decision'), ('approval process', 'decision'),
  ('budget', 'budget'), ('budget range', 'budget'), ('annual budget', 'budget'),
  ('status', 'status'), ('stage', 'status'), ('deal stage', 'status'), ('outcome', 'status'), ('lifecycle stage', 'status'),
  ('amount', 'amount'), ('deal size', 'amount'), ('deal value', 'amount'), ('deal amount', 'amount'), ('contract value', 'amount'),
  ('segment', 'segment'), ('persona', 'segment');

INSERT INTO segment_rules (position, keyword, segment) VALUES
  (20, 'account exec', 'sales'), (21, 'account manager', 'sales'), (22, 'sales', 'sales'), (23, 'revenue', 'sales'), (24, 'business development', 'sales'), (25, 'cro ', 'sales'),
  (40, 'it ', 'technology'), (41, 'information tech', 'technology'), (42, 'technology', 'technology'), (43, 'cto ', 'technology'), (44, 'cio ', 'technology'), (45, 'ciso ', 'technology'), (46, 'security', 'technology'), (47, 'engineer', 'technology'), (48, 'developer', 'technology'), (49, 'devops', 'technology'), (50, 'infrastructure', 'technology'), (51, 'systems ', 'technology'),
  (60, 'finance', 'finance'), (61, 'financial', 'finance'), (62, 'cfo ', 'finance'), (63, 'accounting', 'finance'), (64, 'accounts ', 'finance'), (65, 'accountant', 'finance'), (66, 'controller', 'finance'), (67, 'procurement', 'finance'), (68, 'purchasing', 'finance'), (69, 'treasur', 'finance'),
  (80, 'marketing', 'marketing'), (81, 'cmo ', 'marketing'), (82, 'brand ', 'marketing'), (83, 'demand gen', 'marketing'), (84, 'communications', 'marketing'),
  (100, 'hr ', 'people'), (101, 'human resources', 'people'), (102, 'people op', 'people'), (103, 'people and culture', 'people'), (104, 'talent', 'people'), (105, 'recruit', 'people'), (106, 'chro ', 'people'),
  (120, 'customer support', 'customer support'), (121, 'customer success', 'customer support'), (122, 'customer service', 'customer support'), (123, 'service desk', 'customer support'), (124, 'help desk', 'customer support'), (125, 'technical support', 'customer support'), (126, 'head of support', 'customer support'), (127, 'director of support', 'customer support'), (128, 'support manager', 'customer support'), (129, 'support lead', 'customer support'),
  (140, 'legal', 'legal'), (141, 'counsel', 'legal'), (142, 'compliance', 'legal'),
  (160, 'product manage', 'product'), (161, 'product owner', 'product'), (162, 'product lead', 'product'), (163, 'head of product', 'product'), (164, 'director of product', 'product'), (165, 'vp product', 'product'), (166, 'vp of product', 'product'), (167, 'cpo ', 'product'),
  (180, 'operations', 'operations'), (181, 'coo ', 'operations'), (182, 'supply chain', 'operations'), (183, 'logistics', 'operations'), (184, 'facilities', 'operations'), (185, 'fleet', 'operations'),
  (200, 'ceo ', 'executive'), (201, 'chief executive', 'executive'), (202, 'founder', 'executive'), (203, 'business owner', 'executive'), (204, 'managing director', 'executive'), (205, 'c suite', 'executive'), (206, 'the board', 'executive'), (207, 'board of', 'executive'), (208, 'president', 'executive');
