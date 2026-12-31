-- A place with its time in words ("Tue 5 Jan at 14:30") and the first name
-- of the client, for the messages.
CREATE VIEW slot_view AS
SELECT s.*,
       substr('SunMonTueWedThuFriSat', 1 + 3 * CAST(strftime('%w', s.start_at) AS INTEGER), 3) || ' ' ||
       CAST(strftime('%d', s.start_at) AS INTEGER) || ' ' ||
       substr('JanFebMarAprMayJunJulAugSepOctNovDec', 1 + 3 * (CAST(strftime('%m', s.start_at) AS INTEGER) - 1), 3) ||
       ' at ' || strftime('%H:%M', s.start_at) AS when_text,
       CASE WHEN instr(trim(s.client), ' ') > 0 THEN substr(trim(s.client), 1, instr(trim(s.client), ' ') - 1) ELSE trim(s.client) END AS first_name,
       coalesce(c.visits, 0) AS visits,
       coalesce(c.no_shows, 0) AS no_shows,
       coalesce(c.late_cancels, 0) AS late_cancels,
       CASE WHEN s.booked_at <> '' THEN CAST(julianday(s.start_at) - julianday(s.booked_at) AS INTEGER) ELSE 0 END AS lead_days
FROM slots s LEFT JOIN clients c ON c.phone = s.phone AND s.phone <> '';

-- The risk that the client does not come. Points, so that a person can see
-- why. Change the numbers here, then start again.
--   25 for each no-show before (at most 50)     15 for a first visit
--   10 for a late cancellation before           10 when booked more than 21 days ahead
--   15 for no answer to a reminder              -20 when the client confirmed
-- 40 points or more is high, 20 or more is medium.
CREATE VIEW slot_risk AS
SELECT v.*,
       max(0,
         min(50, v.no_shows * 25) +
         CASE WHEN v.visits = 0 AND v.no_shows = 0 THEN 15 ELSE 0 END +
         CASE WHEN v.late_cancels > 0 THEN 10 ELSE 0 END +
         CASE WHEN v.lead_days > 21 THEN 10 ELSE 0 END +
         CASE WHEN v.status = 'booked' AND v.reminders > 0 THEN 15 ELSE 0 END -
         CASE WHEN v.status = 'confirmed' THEN 20 ELSE 0 END) AS points,
       trim(
         CASE WHEN v.no_shows = 1 THEN 'missed 1 visit before; ' WHEN v.no_shows > 1 THEN 'missed ' || v.no_shows || ' visits before; ' ELSE '' END ||
         CASE WHEN v.visits = 0 AND v.no_shows = 0 THEN 'first visit; ' ELSE '' END ||
         CASE WHEN v.late_cancels > 0 THEN 'cancelled late before; ' ELSE '' END ||
         CASE WHEN v.lead_days > 21 THEN 'booked ' || v.lead_days || ' days ahead; ' ELSE '' END ||
         CASE WHEN v.status = 'booked' AND v.reminders > 0 THEN 'no answer to the reminder; ' ELSE '' END ||
         CASE WHEN v.status = 'confirmed' THEN 'confirmed; ' ELSE '' END, '; ') AS reasons
FROM slot_view v
WHERE v.status IN ('booked', 'confirmed', 'moving');

-- One place as a document.
CREATE VIEW slot_docs AS
SELECT v.id, v.status, v.start_at, v.phone,
       json_object(
         'id', v.id, 'when', v.when_text, 'start', v.start_at, 'service', v.service, 'provider', v.provider,
         'status', v.status, 'client', v.client, 'phone', v.phone, 'value', v.value,
         'risk', CASE WHEN r.id IS NULL THEN '' WHEN r.points >= 40 THEN 'high' WHEN r.points >= 20 THEN 'medium' ELSE 'low' END,
         'risk_points', r.points,
         'why', coalesce(r.reasons, ''),
         'reminders', v.reminders,
         'filled_from', v.filled_from) AS doc
FROM slot_view v LEFT JOIN slot_risk r ON r.id = v.id;

-- For questions: one row for each place that a client has or had.
CREATE VIEW appointments AS
SELECT v.id, v.client, v.phone, v.service, v.provider, v.start_at, v.when_text, v.status, v.value,
       coalesce(r.points, 0) AS risk_points,
       CASE WHEN r.id IS NULL THEN '' WHEN r.points >= 40 THEN 'high' WHEN r.points >= 20 THEN 'medium' ELSE 'low' END AS risk,
       coalesce(r.reasons, '') AS risk_reasons, v.reminders, v.filled_from
FROM slot_view v LEFT JOIN slot_risk r ON r.id = v.id
WHERE v.status <> 'open';

CREATE VIEW free_places AS
SELECT id, service, provider, start_at, when_text, value FROM slot_view WHERE status = 'open';

-- Clients who got a reminder and did not answer.
CREATE VIEW no_answer AS
SELECT client, phone, service, provider, start_at, when_text, reminders, risk, risk_reasons, value
FROM appointments WHERE status = 'booked' AND reminders > 0;

-- Messages that a person of the team must answer.
CREATE VIEW for_a_person AS
SELECT id, at, client, phone, body AS message FROM messages WHERE needs_person = 1;
