USE psl_wicket_recovery;

-- Create structured match metadata
CREATE TABLE match_info_structured (
match_id VARCHAR(20),
field_1 VARCHAR(255),
field_2 VARCHAR(255),
field_3 VARCHAR(255),
field_4 VARCHAR(255),
field_5 VARCHAR(255));

-- Load match-level metadata
-- Replace path with the location of the CSV on your computer
LOAD DATA LOCAL INFILE '/Users/mac1/Desktop/cricproj/csv/psl_match_info_structured_2023_2025.csv'
INTO TABLE match_info_structured
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ','
OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(match_id, field_1, field_2, field_3, field_4, field_5);

-- Check metadata coverage
SELECT
COUNT(DISTINCT match_id) AS unique_matches,
COUNT(*) AS total_metadata_rows
FROM match_info_structured;

SELECT
field_3 AS metadata_season,
COUNT(DISTINCT match_id) AS matches
FROM match_info_structured
WHERE field_1 = 'info'
AND field_2 = 'season'
GROUP BY field_3
ORDER BY field_3;

-- Identify matches excluded from analysis
SELECT 
match_id,
field_2 AS metadata_key,
field_3 AS metadata_value
FROM match_info_structured
WHERE field_1 = 'info'
AND ((field_2 = 'method' AND field_3 = 'D/L')
OR (field_2 = 'outcome' AND field_3 = 'no result'));

-- Check target record uniqueness
SELECT
COUNT(DISTINCT match_id) AS matches_with_target,
COUNT(*) AS target_records
FROM match_info_structured
WHERE field_1 = 'info'
AND field_2 = 'target_runs'
AND field_3 = '2'
AND match_id NOT IN ('1475258', '1475261');

-- Check innings length metadata
SELECT
field_2 AS metadata_key,
field_3,
field_4,
COUNT(DISTINCT match_id) AS matches
FROM match_info_structured
WHERE field_1 = 'info'
AND field_2 IN ('overs', 'balls_per_over', 'target_overs')
GROUP BY field_2, field_3, field_4
ORDER BY metadata_key, field_3, field_4;

SELECT
match_id,
field_4 AS target_overs
FROM match_info_structured
WHERE field_1 = 'info'
AND field_2 = 'target_overs'
AND field_3 = '2'
AND field_4 <> '20';

-- Inspect shortened match
SELECT
field_2 AS metadata_key,
field_3,
field_4
FROM match_info_structured
WHERE match_id = '1475266'
AND field_1 = 'info'
AND field_2 IN (
'date', 'method', 'outcome',
'target_runs', 'target_overs', 'winner');

-- Check eligible match count
SELECT
season,
COUNT(DISTINCT match_id) AS eligible_matches
FROM deliveries_raw
WHERE season IN (2023, 2024, 2025)
AND innings = 2
AND match_id NOT IN ('1475258', '1475261', '1475266')
GROUP BY season
ORDER BY season;

-- Check dismissal counts across eligible chases
WITH wicket_counts AS (
SELECT
match_id,
COUNT(player_dismissed) AS dismissals
FROM deliveries_raw
WHERE season IN (2023, 2024, 2025)
AND innings = 2
AND match_id NOT IN ('1475258', '1475261', '1475266')
AND player_dismissed IS NOT NULL
AND wicket_type != 'retired hurt'
GROUP BY match_id)

SELECT
COALESCE(w.dismissals, 0) AS dismissals,
COUNT(*) AS matches
FROM (
SELECT DISTINCT match_id
FROM deliveries_raw
WHERE season IN (2023, 2024, 2025)
AND innings = 2
AND match_id NOT IN ('1475258', '1475261', '1475266')) AS eligible
LEFT JOIN wicket_counts w
ON eligible.match_id = w.match_id
GROUP BY dismissals
ORDER BY dismissals;

-- Create match-level outcome dataset
CREATE TABLE match_outcomes_2023_2025 AS
WITH chase_totals AS (
SELECT
d.match_id,
d.season,
m.field_4 AS target_runs,
SUM(d.runs_off_bat + d.extras) AS second_innings_runs
FROM deliveries_raw d
JOIN match_info_structured m
ON d.match_id = m.match_id
WHERE d.season IN (2023, 2024, 2025)
AND d.innings = 2
AND d.match_id NOT IN ('1475258', '1475261', '1475266')
AND m.field_1 = 'info'
AND m.field_2 = 'target_runs'
AND m.field_3 = '2'
GROUP BY d.match_id, m.field_4, d.season)

, wicket_counts AS (
SELECT
match_id,
COUNT(player_dismissed) AS dismissals
FROM deliveries_raw
WHERE season IN (2023, 2024, 2025)
AND innings = 2
AND match_id NOT IN ('1475258', '1475261', '1475266')
AND player_dismissed IS NOT NULL
AND wicket_type != 'retired hurt'
GROUP BY match_id)

, classification AS (
SELECT
c.match_id,
c.season,
c.target_runs,
c.second_innings_runs,
COALESCE(w.dismissals, 0) AS dismissals,
CASE WHEN c.second_innings_runs >= c.target_runs THEN 'win'
	 ELSE 'loss'
END chase_result,
CAST(
CASE WHEN c.second_innings_runs >= c.target_runs THEN 'target_reached'
	 WHEN dismissals = 10 THEN 'all_out'
	 ELSE 'overs_exhausted'
END AS CHAR(30)) innings_end_type
FROM chase_totals c
LEFT JOIN wicket_counts w
ON c.match_id = w.match_id)

SELECT * FROM classification;
