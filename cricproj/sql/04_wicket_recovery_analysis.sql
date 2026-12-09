USE psl_wicket_recovery;

CREATE TABLE wicket_recovery_analysis_2023_2025 AS
-- Calculate cumulative score and legal balls used
WITH cumulative_stats AS (
SELECT
match_id,
ball,
player_dismissed,
SUM(runs_off_bat + extras) OVER (PARTITION BY match_id ORDER BY ball ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS score,
SUM(CASE WHEN wides IS NULL AND noballs IS NULL THEN 1 ELSE 0 END) OVER (PARTITION BY match_id ORDER BY ball ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS legal_balls_used
FROM deliveries_2nd_innings_2023_2025)

-- Attach match state to each wicket
, wicket_instances AS (
SELECT
w.match_id,
w.ball,
w.actual_delivery,
c.score,
w.target_runs,
w.target_runs - c.score AS runs_remaining,
c.legal_balls_used,
120 - c.legal_balls_used AS legal_balls_remaining,
w.player_dismissed
FROM wicket_events_2023_2025 w
INNER JOIN cumulative_stats c
ON w.match_id = c.match_id
AND w.ball = c.ball
AND w.player_dismissed = c.player_dismissed)

-- Identify next wicket in each innings
, wicket_sequence AS (
SELECT
*,
LEAD(ball) OVER (PARTITION BY match_id ORDER BY ball) AS next_wicket_ball
FROM wicket_instances)

-- Calculate chase conditions immediately after each wicket
, starting_state AS (
SELECT
match_id,
ball,
actual_delivery,
legal_balls_used,
legal_balls_remaining,
player_dismissed,
next_wicket_ball,
10 - COUNT(player_dismissed) OVER (PARTITION BY match_id ORDER BY ball ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS wickets_in_hand,
score,
runs_remaining,
ROUND((score/NULLIF(legal_balls_used, 0)) * 6, 2) AS current_run_rate,
ROUND((runs_remaining/NULLIF(legal_balls_remaining, 0)) * 6, 2) AS required_run_rate
FROM wicket_sequence)

-- Calculate difference between current and required run rates
, summ AS (
SELECT
*,
current_run_rate - required_run_rate AS rrr_gap
FROM starting_state)

-- Collect deliveries bowled after each wicket
, delorder AS (
SELECT
w.match_id,
w.ball AS wicket_ball,
w.next_wicket_ball,
d.ball AS subsequent_ball,
d.actual_delivery,
d.runs_off_bat,
d.extras,
d.wides,
d.noballs,
w.player_dismissed AS player_dismissed,
d.player_dismissed AS subsequent_player_dismissed,
d.wicket_type AS subsequent_wicket_type
FROM wicket_sequence w
LEFT JOIN deliveries_2nd_innings_2023_2025 d
ON w.match_id = d.match_id
AND d.ball > w.ball)

-- Count legal deliveries after each wicket
, recovery_sequence AS (
SELECT
*,
SUM(CASE WHEN subsequent_ball IS NOT NULL AND wides IS NULL AND noballs IS NULL THEN 1 ELSE 0 END)
OVER (PARTITION BY match_id, wicket_ball ORDER BY subsequent_ball ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS legal_balls_after_wicket
FROM delorder)

-- Identify 12th and 24th legal deliveries
, recovery_cutoff AS (
SELECT
*,
MAX(CASE WHEN legal_balls_after_wicket = 12 AND wides IS NULL AND noballs IS NULL THEN subsequent_ball END) OVER (PARTITION BY match_id, wicket_ball) AS twelfth_legal_ball,
MAX(CASE WHEN legal_balls_after_wicket = 24 AND wides IS NULL AND noballs IS NULL THEN subsequent_ball END) OVER (PARTITION BY match_id, wicket_ball) AS twenty_fourth_legal_ball
FROM recovery_sequence)

-- Keep deliveries within 24-ball recovery window
, recovery_window AS (
SELECT *
FROM recovery_cutoff
WHERE subsequent_ball IS NOT NULL
AND (twenty_fourth_legal_ball IS NULL OR subsequent_ball <= twenty_fourth_legal_ball))

/*
, event_window_check AS (
SELECT
match_id,
wicket_ball,
MAX(legal_balls_after_wicket) AS max_legal_balls
FROM recovery_window
GROUP BY match_id, wicket_ball)

SELECT
COUNT(*) AS total_wicket_events,
SUM(CASE WHEN COALESCE(e.max_legal_balls, 0) >= 12 THEN 1 ELSE 0 END) AS complete_12_ball_windows,
SUM(CASE WHEN COALESCE(e.max_legal_balls, 0) >= 24 THEN 1 ELSE 0 END) AS complete_24_ball_windows,
SUM(CASE WHEN COALESCE(e.max_legal_balls, 0) >= 12 AND COALESCE(e.max_legal_balls, 0) < 24 THEN 1 ELSE 0 END) AS complete_12_incomplete_24,
SUM(CASE WHEN COALESCE(e.max_legal_balls, 0) < 12 THEN 1 ELSE 0 END) AS incomplete_12_ball_windows,
MAX(COALESCE(e.max_legal_balls, 0)) AS highest_legal_ball_count
FROM wicket_events_2023_2025 w
LEFT JOIN event_window_check e
ON w.match_id = e.match_id
AND w.ball = e.wicket_ball;
*/

-- Split recovery period into immediate and delayed segments
, recovery_segments AS (
SELECT
*,
CASE
WHEN twelfth_legal_ball IS NULL OR subsequent_ball <= twelfth_legal_ball THEN 'immediate'
ELSE 'delayed'
END AS recovery_segment
FROM recovery_window
WHERE legal_balls_after_wicket >= 1)

-- SELECT * FROM recovery_segments ORDER BY match_id, wicket_ball, subsequent_ball;

-- Aggregate runs and dismissals in each recovery segment
, recovery_aggregates AS (
SELECT
match_id,
wicket_ball,
player_dismissed,
recovery_segment,
SUM(runs_off_bat + extras) AS recovery_runs,
COUNT(subsequent_player_dismissed) AS additional_wickets,
MAX(legal_balls_after_wicket) AS legal_balls_completed
FROM recovery_segments
GROUP BY match_id, wicket_ball, player_dismissed, recovery_segment)

-- validate segment coverage
/*
SELECT
recovery_segment,
COUNT(*) AS segment_records,
COUNT(DISTINCT CONCAT(match_id, '-', wicket_ball)) AS unique_wicket_events,
SUM(recovery_runs) AS total_runs,
SUM(additional_wickets) AS total_additional_wickets
FROM recovery_aggregates
GROUP BY recovery_segment
*/

-- Combine immediate and delayed metrics into one row per wicket event
, event_recovery_pivot AS (
SELECT
match_id,
wicket_ball,
player_dismissed,
MAX(CASE WHEN recovery_segment = 'immediate' THEN recovery_runs END) AS immediate_runs,
MAX(CASE WHEN recovery_segment = 'immediate' THEN additional_wickets END) AS immediate_additional_wickets,
MAX(CASE WHEN recovery_segment = 'immediate' THEN legal_balls_completed END) AS immediate_legal_balls_completed,
MAX(CASE WHEN recovery_segment = 'immediate' AND legal_balls_completed >= 12 THEN 1 ELSE 0 END) AS immediate_complete,
MAX(CASE WHEN recovery_segment = 'delayed' THEN recovery_runs END) AS delayed_runs,
MAX(CASE WHEN recovery_segment = 'delayed' THEN additional_wickets END) AS delayed_additional_wickets,
MAX(CASE WHEN recovery_segment = 'delayed' THEN legal_balls_completed - 12 END) AS delayed_legal_balls_completed,
MAX(CASE WHEN recovery_segment = 'delayed' AND legal_balls_completed >= 24 THEN 1 ELSE 0 END) AS delayed_complete
FROM recovery_aggregates
GROUP BY match_id, wicket_ball, player_dismissed)

/* SELECT
w.match_id,
w.season,
w.ball AS wicket_ball,
w.player_dismissed,
p.immediate_runs,
p.immediate_additional_wickets,
p.immediate_legal_balls_completed,
COALESCE(p.immediate_complete, 0) AS immediate_complete,
p.delayed_runs,
p.delayed_additional_wickets,
p.delayed_legal_balls_completed,
COALESCE(p.delayed_complete, 0) AS delayed_complete
FROM wicket_events_2023_2025 w
LEFT JOIN event_recovery_pivot p
ON w.match_id = p.match_id
AND w.ball = p.wicket_ball
AND w.player_dismissed = p.player_dismissed
ORDER BY w.match_id, w.ball; */

-- Create final event-level dataset
SELECT
w.match_id,
w.season,
w.ball AS wicket_ball,
w.player_dismissed,
s.score,
s.runs_remaining,
s.legal_balls_remaining,
s.wickets_in_hand,
s.current_run_rate,
s.required_run_rate,
s.rrr_gap,
p.immediate_runs,
p.immediate_additional_wickets,
p.immediate_legal_balls_completed,
p.immediate_complete,
p.delayed_runs,
p.delayed_additional_wickets,
p.delayed_legal_balls_completed,
p.delayed_complete
FROM wicket_events_2023_2025 w
LEFT JOIN summ s
ON w.match_id = s.match_id
AND w.ball = s.ball
AND w.player_dismissed = s.player_dismissed
LEFT JOIN event_recovery_pivot p
ON w.match_id = p.match_id
AND w.ball = p.wicket_ball
AND w.player_dismissed = p.player_dismissed
ORDER BY w.match_id, w.ball;
