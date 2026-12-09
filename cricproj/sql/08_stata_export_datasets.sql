USE psl_wicket_recovery;

-- Export 546-event immediate dataset for Stata
WITH batting_patterns AS (
SELECT
i.match_id,
i.season,
i.wicket_ball,
i.player_dismissed,
w.rrr_gap,
w.wickets_in_hand,
w.legal_balls_remaining,
i.immediate_runs,
i.expected_immediate_runs,
i.immediate_recovery_gap,
w.immediate_additional_wickets,
m.chase_result,
CASE
WHEN i.immediate_recovery_gap >= 0 AND w.immediate_additional_wickets > 0 THEN 1
WHEN i.immediate_recovery_gap < 0 AND w.immediate_additional_wickets = 0 THEN 2
WHEN i.immediate_recovery_gap >= 0 AND w.immediate_additional_wickets = 0 THEN 3
WHEN i.immediate_recovery_gap < 0 AND w.immediate_additional_wickets > 0 THEN 4
END AS pattern_id,
CASE
WHEN i.immediate_recovery_gap >= 0 AND w.immediate_additional_wickets > 0 THEN 'Scoring maintained, additional dismissals'
WHEN i.immediate_recovery_gap < 0 AND w.immediate_additional_wickets = 0 THEN 'Consolidation, no additional dismissals'
WHEN i.immediate_recovery_gap >= 0 AND w.immediate_additional_wickets = 0 THEN 'Scoring maintained, no additional dismissals'
WHEN i.immediate_recovery_gap < 0 AND w.immediate_additional_wickets > 0 THEN 'Below expectation, additional dismissals'
END AS batting_pattern,
CASE WHEN m.chase_result = 'win' THEN 1 ELSE 0 END AS chase_win
FROM immediate_recovery_analysis_2023_2025 i
INNER JOIN wicket_recovery_analysis_2023_2025 w
ON i.match_id = w.match_id
AND i.wicket_ball = w.wicket_ball
AND i.player_dismissed = w.player_dismissed
INNER JOIN match_outcomes_2023_2025 m
ON i.match_id = m.match_id)


SELECT *
FROM batting_patterns
ORDER BY match_id, wicket_ball;

-- Export 446-event 24-ball dataset for Stata
WITH recovery_446 AS (
SELECT
s.match_id,
s.season,
s.wicket_ball,
s.player_dismissed,
w.rrr_gap,
w.wickets_in_hand,
w.legal_balls_remaining,
s.immediate_recovery_gap,
w.immediate_additional_wickets,
s.delayed_recovery_gap,
w.delayed_additional_wickets,
s.cumulative_24_ball_gap,
m.chase_result,
CASE WHEN m.chase_result = 'win' THEN 1 ELSE 0 END AS chase_win,
CASE
WHEN s.immediate_recovery_gap >= 0 AND w.immediate_additional_wickets > 0 THEN 1
WHEN s.immediate_recovery_gap < 0 AND w.immediate_additional_wickets = 0 THEN 2
WHEN s.immediate_recovery_gap >= 0 AND w.immediate_additional_wickets = 0 THEN 3
WHEN s.immediate_recovery_gap < 0 AND w.immediate_additional_wickets > 0 THEN 4
END AS pattern_id
FROM sustained_recovery_analysis_2023_2025 s
INNER JOIN wicket_recovery_analysis_2023_2025 w
ON s.match_id = w.match_id
AND s.wicket_ball = w.wicket_ball
AND s.player_dismissed = w.player_dismissed
INNER JOIN match_outcomes_2023_2025 m
ON s.match_id = m.match_id)

SELECT *
FROM recovery_446
ORDER BY match_id, wicket_ball;

-- Prepare consolidation scoring-composition dataset for Stata
WITH pattern2_events AS (
SELECT
s.*, w.rrr_gap,w.legal_balls_remaining, w.delayed_additional_wickets, m.chase_result,
CASE WHEN m.chase_result = 'win' THEN 1 ELSE 0 END AS chase_win
FROM sustained_recovery_analysis_2023_2025 s
INNER JOIN wicket_recovery_analysis_2023_2025 w
ON s.match_id = w.match_id AND s.wicket_ball = w.wicket_ball AND s.player_dismissed = w.player_dismissed
INNER JOIN match_outcomes_2023_2025 m
ON s.match_id = m.match_id
WHERE s.immediate_recovery_gap < 0 AND w.immediate_additional_wickets = 0)

, delivery_sequence AS (
SELECT
e.match_id, e.wicket_ball, e.player_dismissed, d.ball,
d.actual_delivery, d.wides, d.noballs,
CASE WHEN d.wides IS NULL AND d.noballs IS NULL THEN 1 ELSE 0 END AS is_legal,
COALESCE(d.runs_off_bat,0) AS runs_off_bat,
COALESCE(d.extras,0) AS extras,
COALESCE(d.runs_off_bat,0) + COALESCE(d.extras,0) AS total_runs,
SUM(CASE WHEN d.wides IS NULL AND d.noballs IS NULL THEN 1 ELSE 0 END)
OVER (PARTITION BY e.match_id, e.wicket_ball, e.player_dismissed ORDER BY d.ball ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS legal_ball_seq
FROM pattern2_events e
INNER JOIN deliveries_2nd_innings_2023_2025 d
ON e.match_id = d.match_id AND d.ball > e.wicket_ball)

-- Select next 12 legal balls
, immediate_window AS (
SELECT
*
FROM delivery_sequence
WHERE (legal_ball_seq BETWEEN 1 AND 11) OR (legal_ball_seq = 12 AND is_legal = 1))

-- Calculate scoring composition of immediate window
, scoring_composition AS (
SELECT
match_id, wicket_ball, player_dismissed,
SUM(CASE WHEN is_legal = 1 THEN 1 ELSE 0 END) AS legal_balls,
SUM(CASE WHEN is_legal = 1 AND total_runs = 0 THEN 1 ELSE 0 END) AS dot_balls,
SUM(CASE WHEN is_legal = 1 AND runs_off_bat IN (4,6) THEN 1 ELSE 0 END) AS boundary_balls,
SUM(CASE WHEN is_legal = 1 AND total_runs > 0 AND runs_off_bat NOT IN (4,6) THEN 1 ELSE 0 END) AS non_boundary_scoring_balls,
SUM(CASE WHEN is_legal = 0 THEN total_runs ELSE 0 END) AS illegal_delivery_runs,
SUM(total_runs) AS window_runs
FROM immediate_window
GROUP BY match_id, wicket_ball, player_dismissed)

SELECT
p.match_id, p.season, p.wicket_ball, p.rrr_gap, p.wickets_in_hand, p.legal_balls_remaining, p.immediate_runs,
c.window_runs, c.legal_balls, c.dot_balls,
ROUND(100 * c.dot_balls / c.legal_balls,1) AS dot_ball_pct,
c.boundary_balls,
ROUND(100 * c.boundary_balls / c.legal_balls,1) AS boundary_ball_pct,
c.non_boundary_scoring_balls,
ROUND(100 * c.non_boundary_scoring_balls / c.legal_balls,1) AS non_boundary_scoring_pct,
c.illegal_delivery_runs,
p.delayed_recovery_gap, p.delayed_additional_wickets, p.cumulative_24_ball_gap, p.chase_win
FROM pattern2_events p
INNER JOIN scoring_composition c
ON p.match_id = c.match_id AND p.wicket_ball = c.wicket_ball AND p.player_dismissed = c.player_dismissed
ORDER BY p.match_id, p.wicket_ball;
