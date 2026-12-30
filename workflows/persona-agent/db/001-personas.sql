-- One row of a survey or a CRM export. The text columns keep the answer as
-- it was sent. The columns below "segment" are worked out when the row is
-- saved, by SQL and not by a model.
CREATE TABLE records (
  id INTEGER PRIMARY KEY,
  received_at TEXT NOT NULL,
  -- The id of the request that sent the row.
  batch TEXT NOT NULL DEFAULT '',
  source TEXT NOT NULL DEFAULT '',
  title TEXT NOT NULL DEFAULT '',
  department TEXT NOT NULL DEFAULT '',
  company_size TEXT NOT NULL DEFAULT '',
  industry TEXT NOT NULL DEFAULT '',
  tools TEXT NOT NULL DEFAULT '',
  challenges TEXT NOT NULL DEFAULT '',
  wants TEXT NOT NULL DEFAULT '',
  decision TEXT NOT NULL DEFAULT '',
  budget TEXT NOT NULL DEFAULT '',
  status TEXT NOT NULL DEFAULT '',
  amount TEXT NOT NULL DEFAULT '',
  segment TEXT NOT NULL DEFAULT '',
  seniority TEXT NOT NULL DEFAULT '',
  buying_role TEXT NOT NULL DEFAULT '',
  size_band TEXT NOT NULL DEFAULT '',
  budget_low REAL,
  budget_high REAL,
  outcome TEXT NOT NULL DEFAULT '',
  amount_value REAL,
  decision_norm TEXT NOT NULL DEFAULT ''
);

CREATE INDEX records_segment ON records(segment);

-- The names that a column of the file can have. The name is compared in
-- lowercase, with "_" and "-" as a space. Add your own names here.
CREATE TABLE column_aliases (
  alias TEXT PRIMARY KEY,
  field TEXT NOT NULL
);

-- A segment is the group of buyers that one persona stands for. A record
-- goes to the segment of the first keyword (lowest position) that starts a
-- word of its department, else of its job title. A keyword that ends with a
-- space must be the whole word.
CREATE TABLE segment_rules (
  position INTEGER PRIMARY KEY,
  keyword TEXT NOT NULL,
  segment TEXT NOT NULL
);

-- One persona for each segment. goals, pains and questions are JSON lists.
CREATE TABLE personas (
  id INTEGER PRIMARY KEY,
  segment TEXT NOT NULL UNIQUE,
  built_at TEXT NOT NULL,
  -- The id of the request that built the persona.
  run TEXT NOT NULL DEFAULT '',
  records INTEGER NOT NULL,
  name TEXT NOT NULL,
  summary TEXT NOT NULL,
  goals TEXT NOT NULL,
  pains TEXT NOT NULL,
  objection TEXT NOT NULL,
  pitch TEXT NOT NULL,
  questions TEXT NOT NULL
);

-- Each answer with "," or ";" in it is a list: one row for each part.
CREATE VIEW phrases AS
SELECT r.id AS record_id, r.segment, f.field, lower(trim(j.value)) AS phrase
FROM records r,
     (SELECT 'tools' AS field UNION ALL SELECT 'challenges' UNION ALL SELECT 'wants') f,
     json_each('["' || replace(replace(replace(replace(replace(replace(
        CASE f.field WHEN 'tools' THEN r.tools WHEN 'challenges' THEN r.challenges ELSE r.wants END,
        '\', ' '), '"', ''), char(10), ' '), char(13), ' '), ';', ','), ',', '","') || '"]') j
WHERE trim(j.value) != '';

-- Who else is named in the answers about how a segment buys: the other
-- segments whose keywords are in the text.
CREATE VIEW committee AS
SELECT r.segment, s.segment AS involves, count(DISTINCT r.id) AS records
FROM records r JOIN segment_rules s
  ON r.decision_norm LIKE '% ' || s.keyword || '%'
WHERE s.segment != r.segment
GROUP BY r.segment, s.segment;

-- The numbers of each segment. No model makes these.
CREATE VIEW segment_profiles AS
SELECT g.segment,
       g.records,
       round(100.0 * g.records / (SELECT count(*) FROM records)) AS share,
       (SELECT json_group_array(title) FROM (
          SELECT min(title) AS title FROM records r WHERE r.segment = g.segment AND title != ''
          GROUP BY lower(title) ORDER BY count(*) DESC, min(id) LIMIT 6)) AS titles,
       (SELECT seniority FROM records r WHERE r.segment = g.segment
          GROUP BY seniority ORDER BY count(*) DESC, min(id) LIMIT 1) AS seniority,
       (SELECT buying_role FROM records r WHERE r.segment = g.segment
          GROUP BY buying_role ORDER BY count(*) DESC, min(id) LIMIT 1) AS buying_role,
       (SELECT json_group_object(buying_role, n) FROM (
          SELECT buying_role, count(*) AS n FROM records r WHERE r.segment = g.segment
          GROUP BY buying_role ORDER BY n DESC)) AS buying_roles,
       coalesce((SELECT size_band FROM records r WHERE r.segment = g.segment AND size_band != ''
          GROUP BY size_band ORDER BY count(*) DESC, min(id) LIMIT 1), '') AS company_size,
       (SELECT json_group_array(industry) FROM (
          SELECT min(industry) AS industry FROM records r WHERE r.segment = g.segment AND industry != ''
          GROUP BY lower(industry) ORDER BY count(*) DESC, min(id) LIMIT 3)) AS industries,
       (SELECT json_group_array(json_object('text', phrase, 'records', n)) FROM (
          SELECT phrase, count(DISTINCT record_id) AS n FROM phrases p
          WHERE p.segment = g.segment AND p.field = 'tools'
          GROUP BY phrase ORDER BY n DESC, phrase LIMIT 6)) AS tools,
       (SELECT json_group_array(json_object('text', phrase, 'records', n)) FROM (
          SELECT phrase, count(DISTINCT record_id) AS n FROM phrases p
          WHERE p.segment = g.segment AND p.field = 'challenges'
          GROUP BY phrase ORDER BY n DESC, phrase LIMIT 8)) AS challenges,
       (SELECT json_group_array(json_object('text', phrase, 'records', n)) FROM (
          SELECT phrase, count(DISTINCT record_id) AS n FROM phrases p
          WHERE p.segment = g.segment AND p.field = 'wants'
          GROUP BY phrase ORDER BY n DESC, phrase LIMIT 8)) AS wants,
       (SELECT json_group_array(json_object('segment', involves, 'records', records)) FROM (
          SELECT involves, records FROM committee c WHERE c.segment = g.segment
          ORDER BY records DESC, involves LIMIT 5)) AS decides_with,
       g.budget_low, g.budget_high, g.budget_records,
       g.won, g.lost,
       CASE WHEN g.won + g.lost > 0 THEN round(100.0 * g.won / (g.won + g.lost)) END AS win_rate,
       g.average_deal
FROM (
  SELECT segment, count(*) AS records,
         min(budget_low) AS budget_low,
         max(coalesce(budget_high, budget_low)) AS budget_high,
         count(budget_low) AS budget_records,
         sum(outcome = 'won') AS won, sum(outcome = 'lost') AS lost,
         round(avg(CASE WHEN outcome = 'won' THEN amount_value END)) AS average_deal
  FROM records GROUP BY segment
) g;

-- A segment as one JSON document, for the API.
CREATE VIEW segment_docs AS
SELECT segment, records,
       json_object(
         'segment', segment, 'records', records, 'share', share,
         'titles', json(titles), 'seniority', seniority,
         'buying_role', buying_role, 'buying_roles', json(buying_roles),
         'company_size', company_size, 'industries', json(industries),
         'tools', json(tools), 'challenges', json(challenges), 'wants', json(wants),
         'decides_with', json(decides_with),
         'budget', CASE WHEN budget_records > 0
                        THEN json_object('low', budget_low, 'high', budget_high, 'records', budget_records) END,
         'deals', CASE WHEN won + lost > 0
                       THEN json_object('won', won, 'lost', lost, 'win_rate', win_rate, 'average_won', average_deal) END
       ) AS doc
FROM segment_profiles;

-- What the model reads about a segment (brief), and the text in which a
-- quote must be found (corpus).
CREATE VIEW segment_briefs AS
SELECT p.segment, p.records,
       'Group of buyers: ' || p.segment || char(10) ||
       'Records in this group: ' || p.records || char(10) ||
       'Job titles: ' || (SELECT group_concat(value, ', ') FROM json_each(p.titles)) || char(10) ||
       'Most common level: ' || p.seniority || ' (' || p.buying_role || ')' || char(10) ||
       CASE WHEN p.company_size != '' THEN 'Company size: ' || p.company_size || char(10) ELSE '' END ||
       CASE WHEN json_array_length(p.industries) > 0
            THEN 'Industries: ' || (SELECT group_concat(value, ', ') FROM json_each(p.industries)) || char(10) ELSE '' END ||
       CASE WHEN json_array_length(p.tools) > 0
            THEN 'Tools in use: ' || (SELECT group_concat(json_extract(value, '$.text'), ', ') FROM json_each(p.tools)) || char(10) ELSE '' END ||
       CASE WHEN p.budget_records > 0
            THEN 'Budget: ' || printf('%,d', p.budget_low) || ' to ' || printf('%,d', p.budget_high) || char(10) ELSE '' END ||
       CASE WHEN json_array_length(p.decides_with) > 0
            THEN 'Other teams named in the decision: ' || (SELECT group_concat(json_extract(value, '$.segment'), ', ') FROM json_each(p.decides_with)) || char(10) ELSE '' END ||
       coalesce(char(10) || 'Answers about their challenges:' || char(10) ||
         (SELECT group_concat('- ' || substr(challenges, 1, 300), char(10)) FROM (
            SELECT challenges FROM records r WHERE r.segment = p.segment AND challenges != '' ORDER BY id LIMIT 15)) || char(10), '') ||
       coalesce(char(10) || 'Answers about what they want:' || char(10) ||
         (SELECT group_concat('- ' || substr(wants, 1, 300), char(10)) FROM (
            SELECT wants FROM records r WHERE r.segment = p.segment AND wants != '' ORDER BY id LIMIT 15)) || char(10), '') ||
       coalesce(char(10) || 'Answers about how they buy:' || char(10) ||
         (SELECT group_concat('- ' || substr(decision, 1, 300), char(10)) FROM (
            SELECT decision FROM records r WHERE r.segment = p.segment AND decision != '' ORDER BY id LIMIT 15)), '') AS brief
FROM segment_profiles p;

-- A persona with the numbers of its segment, as one JSON document.
-- current = false when records came in after the persona was built.
CREATE VIEW persona_docs AS
SELECT pe.id, pe.segment, pe.records,
       json_object(
         'id', pe.id, 'segment', pe.segment, 'name', pe.name, 'summary', pe.summary,
         'goals', json(pe.goals), 'pains', json(pe.pains),
         'objection', pe.objection, 'pitch', pe.pitch, 'questions', json(pe.questions),
         'built_at', pe.built_at, 'built_from', pe.records,
         'current', json(CASE WHEN coalesce(s.records, 0) = pe.records THEN 'true' ELSE 'false' END),
         'profile', json(coalesce(s.doc, '{}'))
       ) AS doc
FROM personas pe LEFT JOIN segment_docs s ON s.segment = pe.segment;

-- A persona as a one-page card in Markdown.
CREATE VIEW persona_cards AS
SELECT pe.id, pe.segment, pe.records,
       '## ' || pe.name || char(10) || char(10) ||
       '**' || upper(substr(pe.segment, 1, 1)) || substr(pe.segment, 2) || '** · ' || p.buying_role ||
       ' · ' || p.records || ' records (' || CAST(p.share AS INTEGER) || '% of the data)' || char(10) || char(10) ||
       CASE WHEN pe.summary != '' THEN pe.summary || char(10) || char(10) ELSE '' END ||
       '| Profile | Counted in the data |' || char(10) || '|---|---|' || char(10) ||
       '| Job titles | ' || (SELECT group_concat(value, ', ') FROM json_each(p.titles)) || ' |' || char(10) ||
       CASE WHEN p.company_size != '' THEN '| Company size | ' || p.company_size || ' |' || char(10) ELSE '' END ||
       CASE WHEN json_array_length(p.industries) > 0
            THEN '| Industries | ' || (SELECT group_concat(value, ', ') FROM json_each(p.industries)) || ' |' || char(10) ELSE '' END ||
       CASE WHEN json_array_length(p.tools) > 0
            THEN '| Tools in use | ' || (SELECT group_concat(json_extract(value, '$.text') || ' (' || json_extract(value, '$.records') || ')', ', ') FROM json_each(p.tools)) || ' |' || char(10) ELSE '' END ||
       CASE WHEN p.budget_records > 0
            THEN '| Budget | ' || printf('%,d', p.budget_low) || ' to ' || printf('%,d', p.budget_high) || ' (' || p.budget_records || ' records) |' || char(10) ELSE '' END ||
       CASE WHEN json_array_length(p.decides_with) > 0
            THEN '| Decides with | ' || (SELECT group_concat(json_extract(value, '$.segment') || ' (' || json_extract(value, '$.records') || ')', ', ') FROM json_each(p.decides_with)) || ' |' || char(10) ELSE '' END ||
       CASE WHEN p.won + p.lost > 0
            THEN '| Deals | ' || p.won || ' won, ' || p.lost || ' lost (' || CAST(p.win_rate AS INTEGER) || '% won)' ||
                 CASE WHEN p.average_deal IS NOT NULL THEN ', average won deal ' || printf('%,d', p.average_deal) ELSE '' END || ' |' || char(10) ELSE '' END ||
       CASE WHEN json_array_length(pe.goals) > 0
            THEN char(10) || '### Goals' || char(10) || char(10) ||
                 (SELECT group_concat('- ' || value, char(10)) FROM json_each(pe.goals)) || char(10) ELSE '' END ||
       CASE WHEN json_array_length(pe.pains) > 0
            THEN char(10) || '### Pains' || char(10) || char(10) ||
                 (SELECT group_concat('- ' || json_extract(value, '$.text') ||
                    CASE WHEN json_extract(value, '$.quote') != ''
                         THEN ' *"' || json_extract(value, '$.quote') || '" (' || json_extract(value, '$.records') || ' of ' || pe.records || ' records)*'
                         ELSE ' *(no words in the data behind this)*' END, char(10))
                  FROM json_each(pe.pains)) || char(10) ELSE '' END ||
       CASE WHEN pe.objection != '' THEN char(10) || '### What can stop the purchase' || char(10) || char(10) || pe.objection || char(10) ELSE '' END ||
       CASE WHEN pe.pitch != '' THEN char(10) || '### What to say' || char(10) || char(10) || '> ' || pe.pitch || char(10) ELSE '' END ||
       CASE WHEN json_array_length(pe.questions) > 0
            THEN char(10) || '### Questions for the first call' || char(10) || char(10) ||
                 (SELECT group_concat('- ' || value, char(10)) FROM json_each(pe.questions)) || char(10) ELSE '' END
       AS markdown
FROM personas pe JOIN segment_profiles p ON p.segment = pe.segment;
