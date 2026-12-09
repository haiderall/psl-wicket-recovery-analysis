USE psl_wicket_recovery;

-- Recalculate recovery runs from underlying deliveries
WITH delivery_sequence AS (
SELECT
w.match_id,
w.wicket_ball,
w.player_dismissed,
d.ball,
d.runs_off_bat + d.extras AS total_runs,
d.wides,
d.noballs,
SUM(CASE WHEN d.wides IS NULL AND d.noballs IS NULL THEN 1 ELSE 0 END) OVER (PARTITION BY w.match_id, w.wicket_ball, w.player_dismissed ORDER BY d.ball ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS legal_balls_after
FROM wicket_recovery_analysis_2023_2025 w
INNER JOIN deliveries_2nd_innings_2023_2025 d
ON w.match_id = d.match_id
AND d.ball > w.wicket_ball)

-- Identify 12th and 24th legal-ball boundaries
, event_cutoffs AS (
SELECT
match_id,
wicket_ball,
player_dismissed,
MAX(CASE WHEN legal_balls_after = 12 AND wides IS NULL AND noballs IS NULL THEN ball END) AS twelfth_legal_ball,
MAX(CASE WHEN legal_balls_after = 24 AND wides IS NULL AND noballs IS NULL THEN ball END) AS twenty_fourth_legal_ball
FROM delivery_sequence
GROUP BY match_id, wicket_ball, player_dismissed)

-- Recalculate runs in both recovery periods
, recalculated AS (
SELECT
d.match_id,
d.wicket_ball,
d.player_dismissed,
SUM(CASE WHEN d.legal_balls_after >= 1 AND (c.twelfth_legal_ball IS NULL OR d.ball <= c.twelfth_legal_ball) THEN d.total_runs END) AS recalculated_immediate_runs,
SUM(CASE WHEN c.twelfth_legal_ball IS NOT NULL AND d.ball > c.twelfth_legal_ball
AND (c.twenty_fourth_legal_ball IS NULL OR d.ball <= c.twenty_fourth_legal_ball) THEN d.total_runs END) AS recalculated_delayed_runs
FROM delivery_sequence d
INNER JOIN event_cutoffs c
ON d.match_id = c.match_id
AND d.wicket_ball = c.wicket_ball
AND d.player_dismissed = c.player_dismissed
GROUP BY d.match_id, d.wicket_ball, d.player_dismissed)

-- Compare recalculated runs with the final dataset
SELECT
COUNT(*) AS total_events,
SUM(CASE WHEN NOT (w.immediate_runs <=> r.recalculated_immediate_runs) THEN 1 ELSE 0 END) AS immediate_mismatches,
SUM(CASE WHEN NOT (w.delayed_runs <=> r.recalculated_delayed_runs) THEN 1 ELSE 0 END) AS delayed_mismatches
FROM wicket_recovery_analysis_2023_2025 w
LEFT JOIN recalculated r
ON w.match_id = r.match_id
AND w.wicket_ball = r.wicket_ball
AND w.player_dismissed = r.player_dismissed;

-- Recalculate additional dismissals in both recovery periods
WITH delivery_sequence AS (
SELECT
w.match_id,
w.wicket_ball,
w.player_dismissed AS original_dismissed,
d.ball,
d.player_dismissed AS subsequent_dismissed,
d.wicket_type,
d.wides,
d.noballs,
SUM(CASE WHEN d.wides IS NULL AND d.noballs IS NULL THEN 1 ELSE 0 END) OVER (PARTITION BY w.match_id, w.wicket_ball, w.player_dismissed ORDER BY d.ball ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS legal_balls_after
FROM wicket_recovery_analysis_2023_2025 w
INNER JOIN deliveries_2nd_innings_2023_2025 d
ON w.match_id = d.match_id
AND d.ball > w.wicket_ball)

-- Identify recovery-period boundaries
, event_cutoffs AS (
SELECT
match_id,
wicket_ball,
original_dismissed,
MAX(CASE WHEN legal_balls_after = 12 AND wides IS NULL AND noballs IS NULL THEN ball END) AS twelfth_legal_ball,
MAX(CASE WHEN legal_balls_after = 24 AND wides IS NULL AND noballs IS NULL THEN ball END) AS twenty_fourth_legal_ball
FROM delivery_sequence
GROUP BY match_id, wicket_ball, original_dismissed)

-- Recalculate additional dismissal counts
, recalculated AS (
SELECT
d.match_id,
d.wicket_ball,
d.original_dismissed,
SUM(CASE WHEN d.legal_balls_after >= 1 AND (c.twelfth_legal_ball IS NULL OR d.ball <= c.twelfth_legal_ball)
THEN CASE WHEN d.subsequent_dismissed IS NOT NULL THEN 1 ELSE 0 END END) AS recalculated_immediate_wickets,
SUM(CASE WHEN c.twelfth_legal_ball IS NOT NULL AND d.ball > c.twelfth_legal_ball AND (c.twenty_fourth_legal_ball IS NULL OR d.ball <= c.twenty_fourth_legal_ball)
THEN CASE WHEN d.subsequent_dismissed IS NOT NULL THEN 1 ELSE 0 END END ) AS recalculated_delayed_wickets
FROM delivery_sequence d
INNER JOIN event_cutoffs c
ON d.match_id = c.match_id
AND d.wicket_ball = c.wicket_ball
AND d.original_dismissed = c.original_dismissed
GROUP BY d.match_id, d.wicket_ball, d.original_dismissed)

-- Compare dismissal counts with final dataset
SELECT
COUNT(*) AS total_events,
SUM(CASE WHEN NOT (w.immediate_additional_wickets <=> r.recalculated_immediate_wickets) THEN 1 ELSE 0 END) AS immediate_mismatches,
SUM(CASE WHEN NOT (w.delayed_additional_wickets <=> r.recalculated_delayed_wickets) THEN 1 ELSE 0 END) AS delayed_mismatches
FROM wicket_recovery_analysis_2023_2025 w
LEFT JOIN recalculated r
ON w.match_id = r.match_id
AND w.wicket_ball = r.wicket_ball
AND w.player_dismissed = r.original_dismissed;

-- Validate wickets in hand after each dismissal
WITH wicket_counts AS (
SELECT
w.match_id,
w.wicket_ball,
w.player_dismissed,
COUNT(d.player_dismissed) AS dismissals_so_far
FROM wicket_recovery_analysis_2023_2025 w
INNER JOIN deliveries_2nd_innings_2023_2025 d
ON w.match_id = d.match_id
AND d.ball <= w.wicket_ball
AND d.player_dismissed IS NOT NULL
AND d.wicket_type != 'retired hurt'
GROUP BY w.match_id, w.wicket_ball, w.player_dismissed)

SELECT
w.match_id,
w.wicket_ball,
w.player_dismissed,
w.wickets_in_hand,
10 - c.dismissals_so_far AS recalculated_wickets_in_hand,
c.dismissals_so_far
FROM wicket_recovery_analysis_2023_2025 w
LEFT JOIN wicket_counts c
ON w.match_id = c.match_id
AND w.wicket_ball = c.wicket_ball
AND w.player_dismissed = c.player_dismissed
WHERE w.wickets_in_hand != 10 - c.dismissals_so_far
ORDER BY w.match_id, w.wicket_ball;

-- Validate cumulative score at each dismissal
WITH score_check AS (
SELECT
w.match_id,
w.wicket_ball,
w.player_dismissed,
SUM(d.runs_off_bat + d.extras) AS recalculated_score
FROM wicket_recovery_analysis_2023_2025 w
INNER JOIN deliveries_2nd_innings_2023_2025 d
ON w.match_id = d.match_id
AND d.ball <= w.wicket_ball
GROUP BY w.match_id, w.wicket_ball, w.player_dismissed)

SELECT
COUNT(*) AS total_events,
SUM(CASE WHEN w.score != s.recalculated_score THEN 1 ELSE 0 END) AS mismatches
FROM wicket_recovery_analysis_2023_2025 w
LEFT JOIN score_check s
ON w.match_id = s.match_id
AND w.wicket_ball = s.wicket_ball
AND w.player_dismissed = s.player_dismissed;

-- Validate runs remaining at each dismissal
WITH runs_remaining_check AS (
SELECT
w.match_id,
w.wicket_ball,
w.player_dismissed,
m.target_runs - w.score AS recalculated_runs_remaining
FROM wicket_recovery_analysis_2023_2025 w
INNER JOIN match_outcomes_2023_2025 m
ON w.match_id = m.match_id)

SELECT
COUNT(*) AS total_events,
SUM(CASE WHEN w.runs_remaining != r.recalculated_runs_remaining THEN 1 ELSE 0 END) AS mismatches
FROM wicket_recovery_analysis_2023_2025 w
LEFT JOIN runs_remaining_check r
ON w.match_id = r.match_id
AND w.wicket_ball = r.wicket_ball
AND w.player_dismissed = r.player_dismissed;

-- Validate legal balls remaining at each dismissal
WITH legal_balls_check AS (
SELECT
w.match_id,
w.wicket_ball,
w.player_dismissed,
120 - SUM(CASE WHEN d.wides IS NULL AND d.noballs IS NULL THEN 1 ELSE 0 END) AS recalculated_legal_balls_remaining
FROM wicket_recovery_analysis_2023_2025 w
INNER JOIN deliveries_2nd_innings_2023_2025 d
ON w.match_id = d.match_id
AND d.ball <= w.wicket_ball
GROUP BY w.match_id, w.wicket_ball, w.player_dismissed)

SELECT
COUNT(*) AS total_events,
SUM(CASE WHEN w.legal_balls_remaining != l.recalculated_legal_balls_remaining THEN 1 ELSE 0 END) AS mismatches
FROM wicket_recovery_analysis_2023_2025 w
LEFT JOIN legal_balls_check l
ON w.match_id = l.match_id
AND w.wicket_ball = l.wicket_ball
AND w.player_dismissed = l.player_dismissed;

-- Validate current run rate
WITH crr_check AS (
SELECT
w.match_id,
w.wicket_ball,
w.player_dismissed,
ROUND((w.score / (120 - w.legal_balls_remaining)) * 6, 2) AS recalculated_crr
FROM wicket_recovery_analysis_2023_2025 w)

SELECT
COUNT(*) AS total_events,
SUM(CASE WHEN ABS(w.current_run_rate - c.recalculated_crr) > 0.001 THEN 1 ELSE 0 END) AS mismatches
FROM wicket_recovery_analysis_2023_2025 w
LEFT JOIN crr_check c
ON w.match_id = c.match_id
AND w.wicket_ball = c.wicket_ball
AND w.player_dismissed = c.player_dismissed;

-- Validate required run rate and RRR gap
WITH rrr_check AS (
SELECT
match_id,
wicket_ball,
player_dismissed,
ROUND((runs_remaining / NULLIF(legal_balls_remaining, 0)) * 6, 2) AS recalculated_rrr,
ROUND(current_run_rate - ROUND((runs_remaining / NULLIF(legal_balls_remaining, 0)) * 6, 2), 2) AS recalculated_rrr_gap
FROM wicket_recovery_analysis_2023_2025)

SELECT
COUNT(*) AS total_events,
SUM(CASE WHEN ABS(w.required_run_rate - r.recalculated_rrr) > 0.001 THEN 1 ELSE 0 END) AS rrr_mismatches,
SUM(CASE WHEN ABS(w.rrr_gap - r.recalculated_rrr_gap) > 0.001 THEN 1 ELSE 0 END) AS gap_mismatches
FROM wicket_recovery_analysis_2023_2025 w
LEFT JOIN rrr_check r
ON w.match_id = r.match_id
AND w.wicket_ball = r.wicket_ball
AND w.player_dismissed = r.player_dismissed;