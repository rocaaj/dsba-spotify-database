-- staging_table.sql
CREATE DATABASE IF NOT EXISTS spotify_project;
USE spotify_project;

-- artists.csv structure: id, followers, genres, name, popularity
CREATE TABLE staging_artists (
    id VARCHAR(50),
    followers DECIMAL(10,1),
    genres TEXT,
    name VARCHAR(255),
    popularity INT
);

-- tracks.csv structure: id, name, popularity, duration_ms, explicit, artists, id_artists, release_date, 
-- danceability, energy, key, loudness, mode, speechiness, acousticness, instrumentalness, liveness, valence, tempo, time_signature
CREATE TABLE staging_tracks (
    id VARCHAR(50),
    name VARCHAR(255),
    popularity INT,
    duration_ms INT,
    explicit INT,
    artists TEXT,
    id_artists TEXT,
    release_date VARCHAR(50),
    danceability DECIMAL(5,4),
    energy DECIMAL(5,4),
    `key` INT,
    loudness DECIMAL(6,2),
    mode INT,
    speechiness DECIMAL(5,4),
    acousticness DECIMAL(5,4),
    instrumentalness DECIMAL(7,6),
    liveness DECIMAL(5,4),
    valence DECIMAL(5,4),
    tempo DECIMAL(6,2),
    time_signature INT
);

-- Load artists.csv
-- Note: Run this script from the spotify-db directory, or adjust path accordingly
LOAD DATA LOCAL INFILE 'data/artists.csv'
INTO TABLE staging_artists
FIELDS TERMINATED BY ',' 
ENCLOSED BY '"' 
LINES TERMINATED BY '\n'
IGNORE 1 ROWS;

-- Load tracks.csv
-- Note: Run this script from the spotify-db directory, or adjust path accordingly
LOAD DATA LOCAL INFILE 'data/tracks.csv'
INTO TABLE staging_tracks
FIELDS TERMINATED BY ',' 
ENCLOSED BY '"' 
LINES TERMINATED BY '\n'
IGNORE 1 ROWS;

-- Create transformed staging views/tables for easier ETL
CREATE TABLE staging_artists_transformed AS
SELECT 
    id AS artist_id,
    name AS artist_name,
    popularity AS artist_popularity,
    CAST(followers AS UNSIGNED) AS followers,
    genres
FROM staging_artists;

-- Extract first artist_id from array format ['id'] -> id
CREATE TABLE staging_tracks_transformed AS
SELECT 
    id AS track_id,
    name AS track_name,
    NULL AS album_name,  -- Not available in CSV
    TRIM(BOTH "[]'" FROM SUBSTRING_INDEX(id_artists, ',', 1)) AS artist_id,
    CASE 
        WHEN release_date REGEXP '^[0-9]{4}$' THEN CAST(CONCAT(release_date, '-01-01') AS DATE)
        WHEN release_date REGEXP '^[0-9]{4}-[0-9]{2}$' THEN CAST(CONCAT(release_date, '-01') AS DATE)
        WHEN release_date REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN CAST(release_date AS DATE)
        ELSE NULL
    END AS release_date,
    duration_ms,
    CASE WHEN explicit = 1 THEN TRUE ELSE FALSE END AS explicit,
    danceability,
    energy,
    loudness,
    speechiness,
    acousticness,
    instrumentalness,
    liveness,
    valence,
    tempo,
    time_signature,
    CONCAT(`key`, '-', mode) AS key_mode,
    popularity
FROM staging_tracks;
