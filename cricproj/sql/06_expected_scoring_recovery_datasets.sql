USE psl_wicket_recovery;

-- Build expected-scoring benchmark
CREATE TABLE expected_scoring_benchmark AS
WITH benchmark_states AS (
SELECT
match_id,
ball,
wides,
noballs,
runs_off_bat,
extras,
-- Assign innings phases
CASE
WHEN FLOOR(ball) BETWEEN 0 AND 5 THEN 'launch'
WHEN FLOOR(ball) BETWEEN 6 AND 13 THEN 'consolidate'
WHEN FLOOR(ball) BETWEEN 14 AND 16 THEN 'accelerate'
WHEN FLOOR(ball) BETWEEN 17 AND 19 THEN 'finish'
END AS innings_phase,
player_dismissed,
-- Calculate wickets in hand before current delivery
10 - COALESCE(SUM(CASE WHEN player_dismissed IS NOT NULL AND wicket_type != 'retired hurt' THEN 1 ELSE 0 END) OVER (PARTITION BY match_id ORDER BY ball ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING), 0) AS wickets_in_hand
FROM deliveries_2nd_innings_2023_2025)

-- Calculate expected scoring by phase and batting resources
SELECT
innings_phase,
COUNT(*) AS delivery_records,
COUNT(DISTINCT match_id) AS matches,
SUM(CASE WHEN wides IS NULL AND noballs IS NULL THEN 1 ELSE 0 END) AS legal_deliveries,
CASE WHEN wickets_in_hand BETWEEN 1 AND 3 THEN 'low'
	 WHEN wickets_in_hand BETWEEN 4 AND 6 THEN 'medium'
	 WHEN wickets_in_hand BETWEEN 7 AND 10 THEN 'high'
END AS batting_resources,
-- Calculate average runs per legal delivery and expected runs over 12 balls
ROUND(SUM(runs_off_bat + extras) / SUM(CASE WHEN wides IS NULL AND noballs IS NULL THEN 1 ELSE 0 END), 2) AS avg_runs_per_legal_delivery,
ROUND(AVG(runs_off_bat + extras) * 12 / (SUM(CASE WHEN wides IS NULL AND noballs IS NULL THEN 1 ELSE 0 END) / COUNT(*)), 2) AS expected_runs_12_balls
FROM benchmark_states
GROUP BY innings_phase, batting_resources
ORDER BY
CASE innings_phase
WHEN 'launch' THEN 1
WHEN 'consolidate' THEN 2
WHEN 'accelerate' THEN 3
WHEN 'finish' THEN 4
END,
CASE batting_resources
WHEN 'low' THEN 1
WHEN 'medium' THEN 2
WHEN 'high' THEN 3
END;

-- Create immediate recovery dataset
CREATE TABLE immediate_recovery_analysis_2023_2025 AS
WITH event_context AS (
SELECT
w.*,
CASE
WHEN FLOOR(w.wicket_ball) BETWEEN 0 AND 5 THEN 'launch'
WHEN FLOOR(w.wicket_ball) BETWEEN 6 AND 13 THEN 'consolidate'
WHEN FLOOR(w.wicket_ball) BETWEEN 14 AND 16 THEN 'accelerate'
WHEN FLOOR(w.wicket_ball) BETWEEN 17 AND 19 THEN 'finish'
END AS innings_phase,
CASE
WHEN w.wickets_in_hand BETWEEN 1 AND 3 THEN 'low'
WHEN w.wickets_in_hand BETWEEN 4 AND 6 THEN 'medium'
WHEN w.wickets_in_hand BETWEEN 7 AND 10 THEN 'high'
END AS batting_resources
FROM wicket_recovery_analysis_2023_2025 w)

-- Compare immediate runs against expected benchmark
SELECT
e.match_id,
e.season,
e.wicket_ball,
e.player_dismissed,
e.wickets_in_hand,
e.innings_phase,
e.batting_resources,
e.immediate_runs,
b.expected_runs_12_balls AS expected_immediate_runs,
ROUND(e.immediate_runs - b.expected_runs_12_balls, 2) AS immediate_recovery_gap
FROM event_context e
INNER JOIN expected_scoring_benchmark b
ON e.innings_phase = b.innings_phase
AND e.batting_resources = b.batting_resources
WHERE e.wickets_in_hand > 0
AND e.immediate_complete = 1;

-- Create delayed recovery dataset
CREATE TABLE delayed_recovery_analysis_2023_2025 AS
WITH event_context AS (
SELECT
w.*,
CASE
WHEN FLOOR(w.wicket_ball) BETWEEN 0 AND 5 THEN 'launch'
WHEN FLOOR(w.wicket_ball) BETWEEN 6 AND 13 THEN 'consolidate'
WHEN FLOOR(w.wicket_ball) BETWEEN 14 AND 16 THEN 'accelerate'
WHEN FLOOR(w.wicket_ball) BETWEEN 17 AND 19 THEN 'finish'
END AS innings_phase,
CASE
WHEN w.wickets_in_hand BETWEEN 1 AND 3 THEN 'low'
WHEN w.wickets_in_hand BETWEEN 4 AND 6 THEN 'medium'
WHEN w.wickets_in_hand BETWEEN 7 AND 10 THEN 'high'
END AS batting_resources
FROM wicket_recovery_analysis_2023_2025 w)

-- Apply starting-state benchmark to following 12-ball period
SELECT
e.match_id,
e.season,
e.wicket_ball,
e.player_dismissed,
e.wickets_in_hand,
e.innings_phase,
e.batting_resources,
e.delayed_runs,
b.expected_runs_12_balls AS expected_delayed_runs,
ROUND(e.delayed_runs - b.expected_runs_12_balls, 2) AS delayed_recovery_gap
FROM event_context e
INNER JOIN expected_scoring_benchmark b
ON e.innings_phase = b.innings_phase
AND e.batting_resources = b.batting_resources
WHERE e.wickets_in_hand > 0
AND e.delayed_complete = 1;

-- Check immediate recovery window completeness
SELECT
immediate_complete,
COUNT(*) AS events
FROM wicket_recovery_analysis_2023_2025
WHERE wickets_in_hand > 0
GROUP BY immediate_complete;

-- Corrected innings end labels for matches ending with unavailable batters
UPDATE match_outcomes_2023_2025
SET innings_end_type = 'ended_unavailable_batter'
WHERE match_id IN ('1354949', '1354953')
AND innings_end_type = 'overs_exhausted';

-- Create complete 24-ball recovery dataset
CREATE TABLE sustained_recovery_analysis_2023_2025 AS
SELECT
i.match_id,
i.season,
i.wicket_ball,
i.player_dismissed,
i.wickets_in_hand,
i.innings_phase,
i.batting_resources,
i.immediate_runs,
i.expected_immediate_runs,
i.immediate_recovery_gap,
d.delayed_runs,
d.expected_delayed_runs,
d.delayed_recovery_gap,
i.immediate_runs + d.delayed_runs AS total_24_ball_runs,
i.expected_immediate_runs + d.expected_delayed_runs AS expected_24_ball_runs,
ROUND(i.immediate_recovery_gap + d.delayed_recovery_gap, 2) AS cumulative_24_ball_gap,
ROUND(d.delayed_recovery_gap - i.immediate_recovery_gap, 2) AS recovery_change
FROM immediate_recovery_analysis_2023_2025 i
INNER JOIN delayed_recovery_analysis_2023_2025 d
ON i.match_id = d.match_id
AND i.wicket_ball = d.wicket_ball
AND i.player_dismissed = d.player_dismissed;
