CREATE DATABASE IF NOT EXISTS psl_wicket_recovery;
USE psl_wicket_recovery;

-- Create table to hold the original ball-by-ball data
CREATE TABLE deliveries_raw (
match_id INT,
season INT,
start_date VARCHAR(100),
venue VARCHAR(100),
innings INT,
ball DECIMAL(5,2),
actual_delivery DECIMAL(5,2),
batting_team VARCHAR(100),
bowling_team VARCHAR(100),
striker VARCHAR(100),
bowler VARCHAR(100),
runs_off_bat INT,
extras INT,
wides INT,
noballs INT,
byes INT,
legbyes INT,
wicket_type VARCHAR(100),
player_dismissed VARCHAR(100));

-- Import CSV file into raw table

-- Replace the path below with the location of all_matches.csv on your computer
LOAD DATA LOCAL INFILE '/Users/mac1/Desktop/cricproj/csv/all_matches.csv'
INTO TABLE deliveries_raw
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ','
OPTIONALLY ENCLOSED BY '"'
ESCAPED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(
@match_id, @season, @start_date, @venue, @innings,
@ball, @actual_delivery, @batting_team, @bowling_team,
@striker, @non_striker, @bowler, @runs_off_bat, @extras,
@wides, @noballs, @byes, @legbyes, @penalty, @non_boundary,
@wicket_type, @player_dismissed, @other_wicket_type,
@other_player_dismissed, @fielder_1, @fielder_2, @fielder_3
)

SET
match_id = NULLIF(@match_id, ''),
season = NULLIF(@season, ''),
start_date = NULLIF(@start_date, ''),
venue = NULLIF(@venue, ''),
innings = NULLIF(@innings, ''),
ball = NULLIF(@ball, ''),
actual_delivery = NULLIF(@actual_delivery, ''),
batting_team = NULLIF(@batting_team, ''),
bowling_team = NULLIF(@bowling_team, ''),
striker = NULLIF(@striker, ''),
bowler = NULLIF(@bowler, ''),
runs_off_bat = NULLIF(@runs_off_bat, ''),
extras = NULLIF(@extras, ''),
wides = NULLIF(@wides, ''),
noballs = NULLIF(@noballs, ''),
byes = NULLIF(@byes, ''),
legbyes = NULLIF(@legbyes, ''),
wicket_type = NULLIF(@wicket_type, ''),
player_dismissed = NULLIF(@player_dismissed, '');

-- Check for missing values in key columns
SELECT
SUM(match_id IS NULL) AS missing_match_id,
SUM(season IS NULL) AS missing_season,
SUM(innings IS NULL) AS missing_innings,
SUM(batting_team IS NULL) AS missing_batting_team,
SUM(bowling_team IS NULL) AS missing_bowling_team,
SUM(runs_off_bat IS NULL) AS missing_runs,
SUM(extras IS NULL) AS missing_extras
FROM deliveries_raw;
USE psl_wicket_recovery;


-- Create a table for match-level metadata
CREATE TABLE match_info_raw (
field_1 VARCHAR(255), 
field_2 VARCHAR(255),
field_3 VARCHAR(255),
field_4 VARCHAR(255),
field_5 VARCHAR(255));

-- Import match metadata
-- Replace the path with the location of the CSV on your computer
LOAD DATA LOCAL INFILE '/Users/mac1/Desktop/cricproj/csv/psl_match_info_2023_2025.csv'
INTO TABLE match_info_raw
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ','
OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
(field_1, field_2, field_3, field_4, field_5);

-- Check number of matches by season
SELECT
field_3 AS metadata_season,
COUNT(*) AS match_count
FROM match_info_raw
WHERE field_1 = 'info'
AND field_2 = 'season'
GROUP BY field_3
ORDER BY field_3;

-- Check match ID records
SELECT
COUNT(*) AS no_of_matches,
COUNT(DISTINCT field_3 ) distinct_matches
FROM match_info_raw
WHERE field_2 = 'match_id' AND field_3 IS NOT NULL;

-- Check whether all delivery matches have metadata
SELECT 
deliveries_raw.match_id AS unmatched_match_id
FROM deliveries_raw
LEFT JOIN match_info_raw
ON deliveries_raw.match_id = match_info_raw.field_3
AND  match_info_raw.field_2 = 'match_id'
WHERE deliveries_raw.season BETWEEN 2023 AND 2025
AND match_info_raw.field_3 IS NULL;

-- Identify matches affected by DLS
SELECT
COUNT(*) cont,
field_3
FROM match_info_raw
WHERE field_1 = 'info' AND field_2 = 'method'
GROUP BY field_3;


-- Check coverage of selected seasons
SELECT
season,
COUNT(DISTINCT match_id) AS matches,
COUNT(*) AS delivery_rows,
MIN(STR_TO_DATE(start_date, '%d/%m/%y')) AS first_date,
MAX(STR_TO_DATE(start_date, '%d/%m/%y')) AS last_date
FROM deliveries_raw
WHERE season BETWEEN 2023 AND 2025
GROUP BY season
ORDER BY season;

-- Review dismissal types in raw data
SELECT
wicket_type,
COUNT(*) AS occurrences
FROM deliveries_raw
WHERE wicket_type IS NOT NULL
AND TRIM(wicket_type) != ''
AND season BETWEEN 2023 AND 2025
GROUP BY wicket_type
ORDER BY occurrences DESC;

-- Check wickets recorded on illegal deliveries
SELECT
season,
SUM(CASE WHEN wides > 0 THEN 1 ELSE 0 END) AS wides,
SUM(CASE WHEN noballs > 0 THEN 1 ELSE 0 END) AS no_balls,
SUM(CASE WHEN (wides > 0 OR noballs > 0) AND wicket_type IS NOT NULL AND TRIM(wicket_type) != '' THEN 1 ELSE 0 END) AS illegal_delivery_wicket
FROM deliveries_raw
WHERE season BETWEEN 2023 AND 2025
GROUP BY season
ORDER BY season;

-- Check for repeated delivery sequence values
SELECT
match_id,
innings,
ball,
COUNT(*) AS delivery_count
FROM deliveries_raw
WHERE season BETWEEN 2023 AND 2025
AND innings = 2
GROUP BY match_id, innings, ball
HAVING COUNT(*) > 1
ORDER BY match_id, innings, ball;