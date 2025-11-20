-- etl.sql
-- Optimized for large datasets (600k+ tracks, 1M+ artists)
USE spotify_project;

-- Disable foreign key checks and autocommit for faster bulk inserts
SET FOREIGN_KEY_CHECKS = 0;
SET autocommit = 0;

-- Add indexes to staging tables for faster joins
-- Drop existing indexes first (in case of rerun) - errors will be ignored if indexes don't exist
ALTER TABLE staging_artists_transformed DROP INDEX idx_artist_id;
ALTER TABLE staging_tracks_transformed DROP INDEX idx_track_artist_year;
ALTER TABLE staging_tracks_transformed DROP INDEX idx_track_id;
-- Specify key length for VARCHAR columns to avoid TEXT/BLOB index errors
CREATE INDEX idx_artist_id ON staging_artists_transformed(artist_id(50));
CREATE INDEX idx_track_artist_year ON staging_tracks_transformed(artist_id(50), release_date);
CREATE INDEX idx_track_id ON staging_tracks_transformed(track_id(50));

-- Step 1: Insert artists (fast - simple insert)
INSERT INTO artist (artist_id, artist_name, artist_popularity, followers)
SELECT DISTINCT artist_id, artist_name, artist_popularity, followers
FROM staging_artists_transformed
WHERE artist_id IS NOT NULL;
COMMIT;

-- Step 2: Parse genres more efficiently using a numbers table approach
-- Create a temporary numbers table (more efficient than UNION)
CREATE TEMPORARY TABLE IF NOT EXISTS numbers (n INT);
INSERT INTO numbers VALUES (1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),(12),(13),(14),(15),(16),(17),(18),(19),(20);

-- Step 3: Extract unique genres using more efficient string parsing
-- Use a temporary table to store parsed genres
CREATE TEMPORARY TABLE temp_genres AS
SELECT DISTINCT 
    TRIM(BOTH "[]' " FROM genre_value) AS genre_name
FROM (
    SELECT 
        SUBSTRING_INDEX(
            SUBSTRING_INDEX(
                REPLACE(REPLACE(REPLACE(genres, '[', ''), ']', ''), ' ', ''),
                ',',
                n.n
            ),
            ',',
            -1
        ) AS genre_value
    FROM staging_artists_transformed
    CROSS JOIN numbers n
    WHERE genres IS NOT NULL 
    AND genres != '[]'
    AND genres != ''
    AND CHAR_LENGTH(REPLACE(REPLACE(REPLACE(genres, '[', ''), ']', ''), ' ', '')) > 0
    AND n.n <= (CHAR_LENGTH(REPLACE(REPLACE(REPLACE(genres, '[', ''), ']', ''), ' ', '')) - 
                CHAR_LENGTH(REPLACE(REPLACE(REPLACE(REPLACE(genres, '[', ''), ']', ''), ' ', ''), ',', '')) + 1)
) AS genre_split
WHERE genre_value IS NOT NULL 
AND genre_value != ''
AND genre_value != '[]'
AND TRIM(genre_value) != '';

-- Insert unique genres
INSERT IGNORE INTO genre (genre_name)
SELECT genre_name FROM temp_genres;
COMMIT;

-- Step 4: Link artists to genres using a more efficient approach
-- Create a temporary table with normalized genre strings for faster matching
CREATE TEMPORARY TABLE temp_artist_genres AS
SELECT 
    artist_id,
    TRIM(BOTH "[]' " FROM SUBSTRING_INDEX(
        SUBSTRING_INDEX(
            REPLACE(REPLACE(REPLACE(genres, '[', ''), ']', ''), ' ', ''),
            ',',
            n.n
        ),
        ',',
        -1
    )) AS genre_name
FROM staging_artists_transformed
CROSS JOIN numbers n
WHERE genres IS NOT NULL 
AND genres != '[]'
AND genres != ''
AND n.n <= (CHAR_LENGTH(REPLACE(REPLACE(REPLACE(genres, '[', ''), ']', ''), ' ', '')) - 
            CHAR_LENGTH(REPLACE(REPLACE(REPLACE(REPLACE(genres, '[', ''), ']', ''), ' ', ''), ',', '')) + 1)
AND TRIM(BOTH "[]' " FROM SUBSTRING_INDEX(
    SUBSTRING_INDEX(
        REPLACE(REPLACE(REPLACE(genres, '[', ''), ']', ''), ' ', ''),
        ',',
        n.n
    ),
    ',',
    -1
)) != '';

-- Drop existing indexes if they exist (for reruns) - errors will be ignored if indexes don't exist
ALTER TABLE temp_artist_genres DROP INDEX idx_temp_genre_name;
ALTER TABLE temp_artist_genres DROP INDEX idx_temp_artist_id;
CREATE INDEX idx_temp_genre_name ON temp_artist_genres(genre_name(100));
CREATE INDEX idx_temp_artist_id ON temp_artist_genres(artist_id(50));

-- Link artists to genres using indexed joins (much faster than FIND_IN_SET)
INSERT IGNORE INTO artist_genre (artist_id, genre_id)
SELECT DISTINCT tag.artist_id, g.genre_id
FROM temp_artist_genres tag
INNER JOIN genre g ON tag.genre_name = g.genre_name;
COMMIT;

DROP TEMPORARY TABLE IF EXISTS temp_genres;
DROP TEMPORARY TABLE IF EXISTS temp_artist_genres;
DROP TEMPORARY TABLE IF EXISTS numbers;

-- Step 5: Insert albums (optimized with pre-computed year)
-- Since album_name is not in CSV, create albums grouped by artist and release year
CREATE TEMPORARY TABLE temp_albums AS
SELECT DISTINCT 
    t.artist_id,
    COALESCE(YEAR(t.release_date), 1900) AS release_year,
    CASE 
        WHEN YEAR(t.release_date) IS NOT NULL THEN CONCAT('Album - ', YEAR(t.release_date))
        ELSE 'Unknown Album'
    END AS album_name
FROM staging_tracks_transformed t
WHERE t.artist_id IS NOT NULL;

ALTER TABLE temp_albums DROP INDEX idx_temp_album_lookup;
CREATE INDEX idx_temp_album_lookup ON temp_albums(artist_id(50), release_year);

INSERT INTO album (album_name, release_year, artist_id)
SELECT album_name, release_year, artist_id
FROM temp_albums;
COMMIT;

-- Add index to album for faster track joins
-- Drop existing index if it exists (errors will be ignored if it doesn't exist)
ALTER TABLE album DROP INDEX idx_album_artist_year;
CREATE INDEX idx_album_artist_year ON album(artist_id(50), release_year);

-- Step 6: Insert tracks (optimized with pre-computed year)
INSERT INTO track (track_id, track_name, album_id, release_date, duration_ms, explicit, popularity)
SELECT 
    t.track_id, 
    t.track_name, 
    al.album_id, 
    t.release_date, 
    t.duration_ms, 
    t.explicit, 
    t.popularity
FROM staging_tracks_transformed t
INNER JOIN temp_albums ta ON t.artist_id = ta.artist_id 
    AND COALESCE(YEAR(t.release_date), 1900) = ta.release_year
INNER JOIN album al ON ta.artist_id = al.artist_id 
    AND ta.release_year = al.release_year
WHERE t.track_id IS NOT NULL;
COMMIT;

DROP TEMPORARY TABLE IF EXISTS temp_albums;

-- Step 7: Insert audio features (fast - simple insert)
INSERT INTO audio_feature (track_id, danceability, energy, loudness, speechiness,
                           acousticness, instrumentalness, liveness, valence, tempo, time_signature, key_mode)
SELECT 
    track_id, 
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
    key_mode
FROM staging_tracks_transformed
WHERE track_id IS NOT NULL;
COMMIT;

-- Re-enable foreign key checks
SET FOREIGN_KEY_CHECKS = 1;
SET autocommit = 1;

-- Drop staging indexes (optional - can keep for debugging)
-- DROP INDEX idx_artist_id ON staging_artists_transformed;
-- DROP INDEX idx_track_artist_year ON staging_tracks_transformed;
-- DROP INDEX idx_track_id ON staging_tracks_transformed;
