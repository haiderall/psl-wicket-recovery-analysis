USE psl_wicket_recovery;

-- Check chase-pressure distribution in 446-event sample
SELECT
COUNT(*) AS total_events,
SUM(CASE WHEN w.rrr_gap < 0 THEN 1 ELSE 0 END) AS behind_required_rate,
SUM(CASE WHEN w.rrr_gap = 0 THEN 1 ELSE 0 END) AS level_with_required_rate,
SUM(CASE WHEN w.rrr_gap > 0 THEN 1 ELSE 0 END) AS ahead_of_required_rate,
ROUND(AVG(w.rrr_gap), 2) AS average_rrr_gap,
ROUND(MIN(w.rrr_gap), 2) AS minimum_rrr_gap,
ROUND(MAX(w.rrr_gap), 2) AS maximum_rrr_gap
FROM sustained_recovery_analysis_2023_2025 s
INNER JOIN wicket_recovery_analysis_2023_2025 w
ON s.match_id = w.match_id
AND s.wicket_ball = w.wicket_ball
AND s.player_dismissed = w.player_dismissed;

-- Create dataset for Stata
CREATE TABLE chase_pressure_analysis_2023_2025 AS
SELECT
s.match_id,
s.season,
s.wicket_ball,
s.player_dismissed,
s.innings_phase,
s.batting_resources,
w.legal_balls_remaining,
w.wickets_in_hand,
w.rrr_gap,
m.chase_result,
s.immediate_recovery_gap,
s.delayed_recovery_gap,
s.cumulative_24_ball_gap,
s.recovery_change
FROM sustained_recovery_analysis_2023_2025 s
INNER JOIN wicket_recovery_analysis_2023_2025 w
ON s.match_id = w.match_id
AND s.wicket_ball = w.wicket_ball
AND s.player_dismissed = w.player_dismissed
INNER JOIN match_outcomes_2023_2025 m
ON s.match_id = m.match_id;

-- Validate dataset
SELECT
COUNT(*) AS total_rows,
COUNT(DISTINCT CONCAT(match_id, '-', wicket_ball, '-', player_dismissed)) AS unique_events,
SUM(CASE WHEN chase_result IS NULL THEN 1 ELSE 0 END) AS missing_chase_results,
SUM(CASE WHEN legal_balls_remaining IS NULL THEN 1 ELSE 0 END) AS missing_balls_remaining,
SUM(CASE WHEN wickets_in_hand IS NULL THEN 1 ELSE 0 END) AS missing_wickets_in_hand,
SUM(CASE WHEN rrr_gap IS NULL THEN 1 ELSE 0 END) AS missing_rrr_gap
FROM chase_pressure_analysis_2023_2025;

-- Compare recovery performance by eventual chase outcome
SELECT
chase_result,
COUNT(*) AS total_events,
COUNT(DISTINCT match_id) AS matches,
ROUND(AVG(immediate_recovery_gap), 2) AS avg_immediate_gap,
ROUND(AVG(delayed_recovery_gap), 2) AS avg_delayed_gap,
ROUND(AVG(cumulative_24_ball_gap), 2) AS avg_24_ball_gap,
ROUND(AVG(recovery_change), 2) AS avg_recovery_change
FROM chase_pressure_analysis_2023_2025
GROUP BY chase_result;

-- Compare starting chase conditions by eventual outcome
SELECT
chase_result,
ROUND(AVG(legal_balls_remaining), 1) AS avg_balls_remaining,
ROUND(AVG(wickets_in_hand), 2) AS avg_wickets_in_hand,
ROUND(AVG(rrr_gap), 2) AS avg_rrr_gap,
COUNT(*) AS total_events
FROM chase_pressure_analysis_2023_2025
GROUP BY chase_result;
