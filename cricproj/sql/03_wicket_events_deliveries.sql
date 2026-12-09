USE psl_wicket_recovery;

-- Count qualifying wicket events by season
SELECT
d.season,
COUNT(*) AS total_wicket_events
FROM deliveries_raw d
INNER JOIN match_outcomes_2023_2025 m
ON d.match_id = m.match_id
WHERE d.season in (2023, 2024, 2025)
AND d.innings = '2'
AND d.player_dismissed IS NOT NULL
AND d.wicket_type != 'retired hurt'
GROUP BY d.season;

-- Create wicket-event table
CREATE TABLE wicket_events_2023_2025 AS
SELECT
d.match_id,
d.season,
d.ball,
d.actual_delivery,
d.player_dismissed,
d.wicket_type,
m.target_runs,
m.second_innings_runs,
m.dismissals,
m.chase_result,
m.innings_end_type
FROM deliveries_raw d
INNER JOIN match_outcomes_2023_2025 m
ON d.match_id = m.match_id
WHERE d.season in (2023, 2024, 2025)
AND d.innings = '2'
AND d.player_dismissed IS NOT NULL
AND d.wicket_type != 'retired hurt';

-- Check event table coverage
SELECT
COUNT(*) AS total_events,
COUNT(DISTINCT match_id) AS matches,
COUNT(DISTINCT season) AS seasons
FROM wicket_events_2023_2025;

-- Create eligible second-innings delivery table
CREATE TABLE deliveries_2nd_innings_2023_2025 AS 
SELECT
d.*
FROM deliveries_raw d
INNER JOIN match_outcomes_2023_2025 m
ON d.match_id = m.match_id
WHERE d.innings = '2'
AND d.season IN (2023, 2024, 2025);

-- Check delivery counts
SELECT
COUNT(*) AS total_rows,
COUNT(DISTINCT match_id) AS unique_matches,
COUNT(DISTINCT season) AS seasons
FROM deliveries_2nd_innings_2023_2025;

-- Check legal and illegal deliveries
SELECT
COUNT(*) AS total_deliveries,
SUM(CASE WHEN wides IS NOT NULL OR noballs IS NOT NULL THEN 1 ELSE 0 END) AS illegal_deliveries,
SUM(CASE WHEN wides IS NULL AND noballs IS NULL THEN 1 ELSE 0 END) AS legal_deliveries
FROM deliveries_2nd_innings_2023_2025
WHERE season IN (2023, 2024, 2025)
AND innings = 2
AND match_id NOT IN ('1475258', '1475261', '1475266');

-- Confirm wicket events match delivery records
SELECT
COUNT(*) AS total_wicket_events,
COUNT(d.match_id) AS matched_events,
SUM(CASE WHEN d.match_id IS NULL THEN 1 ELSE 0 END) AS unmatched_events
FROM wicket_events_2023_2025 w
LEFT JOIN deliveries_2nd_innings_2023_2025 d
ON w.match_id = d.match_id
AND w.ball = d.ball
AND w.player_dismissed = d.player_dismissed;
