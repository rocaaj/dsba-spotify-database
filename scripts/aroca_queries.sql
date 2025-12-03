-- aroca_queries.sql
-- Research Questions Analysis
-- Using subqueries and CTEs to answer research questions about Spotify data

USE spotify_project;

-- ============================================================================
-- Q3: Which audio features are most associated with tracks in the >90th 
--     percentile popularity?
-- ============================================================================
-- This query uses a CTE to compute the 90th percentile popularity, then 
-- filters tracks above that cutoff and analyzes audio features.

WITH track_count AS (
    -- Calculate total count for percentile calculation
    SELECT COUNT(*) AS total_count,
           FLOOR(COUNT(*) * 0.90) AS offset_90
    FROM track
    WHERE popularity IS NOT NULL
),
popularity_percentiles AS (
    -- Calculate the 90th percentile using efficient method: find value where 90% of tracks are below it
    -- This uses a more efficient approach than correlated subqueries
    SELECT 
        t1.popularity AS p90_popularity
    FROM (
        -- Get distinct popularities sorted (much smaller set than all tracks)
        SELECT DISTINCT popularity
        FROM track 
        WHERE popularity IS NOT NULL
        ORDER BY popularity
    ) t1
    CROSS JOIN track_count tc
    WHERE (
        -- Count how many tracks have popularity <= this value
        SELECT COUNT(*) 
        FROM track t2 
        WHERE t2.popularity IS NOT NULL 
          AND t2.popularity <= t1.popularity
    ) >= tc.offset_90
    ORDER BY t1.popularity
    LIMIT 1
),
high_popularity_tracks AS (
    -- Get all tracks above the 90th percentile
    SELECT 
        t.track_id,
        t.popularity,
        af.danceability,
        af.energy,
        af.loudness,
        af.speechiness,
        af.acousticness,
        af.instrumentalness,
        af.liveness,
        af.valence,
        af.tempo
    FROM track t
    INNER JOIN audio_feature af ON t.track_id = af.track_id
    CROSS JOIN popularity_percentiles pp
    WHERE t.popularity > pp.p90_popularity
        AND t.popularity IS NOT NULL
),
all_tracks_features AS (
    -- Get all tracks for comparison
    SELECT 
        t.track_id,
        t.popularity,
        af.danceability,
        af.energy,
        af.loudness,
        af.speechiness,
        af.acousticness,
        af.instrumentalness,
        af.liveness,
        af.valence,
        af.tempo
    FROM track t
    INNER JOIN audio_feature af ON t.track_id = af.track_id
    WHERE t.popularity IS NOT NULL
)
SELECT 
    'High Popularity (>90th percentile)' AS track_group,
    COUNT(*) AS track_count,
    ROUND(AVG(danceability), 4) AS avg_danceability,
    ROUND(AVG(energy), 4) AS avg_energy,
    ROUND(AVG(loudness), 2) AS avg_loudness,
    ROUND(AVG(speechiness), 4) AS avg_speechiness,
    ROUND(AVG(acousticness), 4) AS avg_acousticness,
    ROUND(AVG(instrumentalness), 6) AS avg_instrumentalness,
    ROUND(AVG(liveness), 4) AS avg_liveness,
    ROUND(AVG(valence), 4) AS avg_valence,
    ROUND(AVG(tempo), 2) AS avg_tempo
FROM high_popularity_tracks

UNION ALL

SELECT 
    'All Tracks (for comparison)' AS track_group,
    COUNT(*) AS track_count,
    ROUND(AVG(danceability), 4) AS avg_danceability,
    ROUND(AVG(energy), 4) AS avg_energy,
    ROUND(AVG(loudness), 2) AS avg_loudness,
    ROUND(AVG(speechiness), 4) AS avg_speechiness,
    ROUND(AVG(acousticness), 4) AS avg_acousticness,
    ROUND(AVG(instrumentalness), 6) AS avg_instrumentalness,
    ROUND(AVG(liveness), 4) AS avg_liveness,
    ROUND(AVG(valence), 4) AS avg_valence,
    ROUND(AVG(tempo), 2) AS avg_tempo
FROM all_tracks_features;

-- Additional analysis: Feature differences between high popularity and all tracks
WITH track_count AS (
    -- Calculate total count for percentile calculation
    SELECT COUNT(*) AS total_count,
           FLOOR(COUNT(*) * 0.90) AS offset_90
    FROM track
    WHERE popularity IS NOT NULL
),
popularity_percentiles AS (
    -- Calculate the 90th percentile using efficient method: find value where 90% of tracks are below it
    SELECT 
        t1.popularity AS p90_popularity
    FROM (
        -- Get distinct popularities sorted (much smaller set than all tracks)
        SELECT DISTINCT popularity
        FROM track 
        WHERE popularity IS NOT NULL
        ORDER BY popularity
    ) t1
    CROSS JOIN track_count tc
    WHERE (
        -- Count how many tracks have popularity <= this value
        SELECT COUNT(*) 
        FROM track t2 
        WHERE t2.popularity IS NOT NULL 
          AND t2.popularity <= t1.popularity
    ) >= tc.offset_90
    ORDER BY t1.popularity
    LIMIT 1
),
feature_comparison AS (
    SELECT 
        CASE 
            WHEN t.popularity > pp.p90_popularity THEN 'High Popularity'
            ELSE 'Below 90th Percentile'
        END AS popularity_group,
        af.danceability,
        af.energy,
        af.loudness,
        af.speechiness,
        af.acousticness,
        af.instrumentalness,
        af.liveness,
        af.valence,
        af.tempo
    FROM track t
    INNER JOIN audio_feature af ON t.track_id = af.track_id
    CROSS JOIN popularity_percentiles pp
    WHERE t.popularity IS NOT NULL
),
overall_averages AS (
    -- Pre-calculate overall averages to avoid multiple scans of feature_comparison
    SELECT 
        AVG(danceability) AS avg_danceability,
        AVG(energy) AS avg_energy,
        AVG(loudness) AS avg_loudness,
        AVG(speechiness) AS avg_speechiness,
        AVG(acousticness) AS avg_acousticness,
        AVG(instrumentalness) AS avg_instrumentalness,
        AVG(liveness) AS avg_liveness,
        AVG(valence) AS avg_valence,
        AVG(tempo) AS avg_tempo
    FROM feature_comparison
)
SELECT 
    fc.popularity_group,
    ROUND(AVG(fc.danceability) - (SELECT avg_danceability FROM overall_averages), 4) AS danceability_diff,
    ROUND(AVG(fc.energy) - (SELECT avg_energy FROM overall_averages), 4) AS energy_diff,
    ROUND(AVG(fc.loudness) - (SELECT avg_loudness FROM overall_averages), 2) AS loudness_diff,
    ROUND(AVG(fc.speechiness) - (SELECT avg_speechiness FROM overall_averages), 4) AS speechiness_diff,
    ROUND(AVG(fc.acousticness) - (SELECT avg_acousticness FROM overall_averages), 4) AS acousticness_diff,
    ROUND(AVG(fc.instrumentalness) - (SELECT avg_instrumentalness FROM overall_averages), 6) AS instrumentalness_diff,
    ROUND(AVG(fc.liveness) - (SELECT avg_liveness FROM overall_averages), 4) AS liveness_diff,
    ROUND(AVG(fc.valence) - (SELECT avg_valence FROM overall_averages), 4) AS valence_diff,
    ROUND(AVG(fc.tempo) - (SELECT avg_tempo FROM overall_averages), 2) AS tempo_diff
FROM feature_comparison fc
GROUP BY fc.popularity_group;

-- ============================================================================
-- Q4: New vs. established artists – do audio-feature profiles differ?
-- ============================================================================
-- This query uses CTEs to find each artist's first release year, classify 
-- them as new or established, then aggregate features by group.

WITH artist_first_release AS (
    -- Find the first release year for each artist (starting from tracks to ensure we only get artists with tracks)
    SELECT 
        al.artist_id,
        MIN(YEAR(t.release_date)) AS first_release_year
    FROM track t
    INNER JOIN album al ON t.album_id = al.album_id
    WHERE t.release_date IS NOT NULL
        AND YEAR(t.release_date) IS NOT NULL
    GROUP BY al.artist_id
),
artist_classification AS (
    -- Classify artists as "New" (first release >= 2015) or "Established" (first release < 2015)
    SELECT 
        afr.artist_id,
        afr.first_release_year,
        CASE 
            WHEN afr.first_release_year >= 2015 THEN 'New Artist'
            ELSE 'Established Artist'
        END AS artist_type
    FROM artist_first_release afr
),
track_audio_features AS (
    -- Get all tracks with their audio features and artist classification
    SELECT 
        ac.artist_type,
        af.danceability,
        af.energy,
        af.loudness,
        af.speechiness,
        af.acousticness,
        af.instrumentalness,
        af.liveness,
        af.valence,
        af.tempo
    FROM track t
    INNER JOIN album al ON t.album_id = al.album_id
    INNER JOIN artist_classification ac ON al.artist_id = ac.artist_id
    INNER JOIN audio_feature af ON t.track_id = af.track_id
)
SELECT 
    artist_type,
    COUNT(*) AS track_count,
    ROUND(AVG(danceability), 4) AS avg_danceability,
    ROUND(AVG(energy), 4) AS avg_energy,
    ROUND(AVG(loudness), 2) AS avg_loudness,
    ROUND(AVG(speechiness), 4) AS avg_speechiness,
    ROUND(AVG(acousticness), 4) AS avg_acousticness,
    ROUND(AVG(instrumentalness), 6) AS avg_instrumentalness,
    ROUND(AVG(liveness), 4) AS avg_liveness,
    ROUND(AVG(valence), 4) AS avg_valence,
    ROUND(AVG(tempo), 2) AS avg_tempo,
    ROUND(STDDEV(danceability), 4) AS std_danceability,
    ROUND(STDDEV(energy), 4) AS std_energy,
    ROUND(STDDEV(tempo), 2) AS std_tempo
FROM track_audio_features
GROUP BY artist_type
ORDER BY artist_type;

-- Additional breakdown by first release year ranges
WITH artist_first_release AS (
    -- Find the first release year for each artist (starting from tracks to ensure we only get artists with tracks)
    SELECT 
        al.artist_id,
        MIN(YEAR(t.release_date)) AS first_release_year
    FROM track t
    INNER JOIN album al ON t.album_id = al.album_id
    WHERE t.release_date IS NOT NULL
        AND YEAR(t.release_date) IS NOT NULL
    GROUP BY al.artist_id
),
artist_classification AS (
    SELECT 
        afr.artist_id,
        afr.first_release_year,
        CASE 
            WHEN afr.first_release_year >= 2015 THEN 'New Artist (2015+)'
            WHEN afr.first_release_year >= 2000 THEN 'Modern Artist (2000-2014)'
            WHEN afr.first_release_year >= 1980 THEN 'Classic Artist (1980-1999)'
            ELSE 'Vintage Artist (Pre-1980)'
        END AS artist_type
    FROM artist_first_release afr
),
track_audio_features AS (
    SELECT 
        ac.artist_type,
        ac.first_release_year,
        af.danceability,
        af.energy,
        af.loudness,
        af.speechiness,
        af.acousticness,
        af.instrumentalness,
        af.liveness,
        af.valence,
        af.tempo
    FROM track t
    INNER JOIN album al ON t.album_id = al.album_id
    INNER JOIN artist_classification ac ON al.artist_id = ac.artist_id
    INNER JOIN audio_feature af ON t.track_id = af.track_id
)
SELECT 
    artist_type,
    COUNT(*) AS track_count,
    ROUND(AVG(danceability), 4) AS avg_danceability,
    ROUND(AVG(energy), 4) AS avg_energy,
    ROUND(AVG(loudness), 2) AS avg_loudness,
    ROUND(AVG(speechiness), 4) AS avg_speechiness,
    ROUND(AVG(acousticness), 4) AS avg_acousticness,
    ROUND(AVG(instrumentalness), 6) AS avg_instrumentalness,
    ROUND(AVG(liveness), 4) AS avg_liveness,
    ROUND(AVG(valence), 4) AS avg_valence,
    ROUND(AVG(tempo), 2) AS avg_tempo
FROM track_audio_features
GROUP BY artist_type
ORDER BY MIN(first_release_year) DESC;

-- ============================================================================
-- Q5: How does tempo distribution behave across decades and popularity tiers?
-- ============================================================================
-- This query uses CTEs to assign popularity tiers (low/med/high based on 
-- quantiles) and then summarizes tempo by decade × tier.

WITH track_count_q5 AS (
    -- Calculate total count for percentile calculation
    SELECT COUNT(*) AS total_count,
           FLOOR(COUNT(*) * 0.33) AS offset_33,
           FLOOR(COUNT(*) * 0.67) AS offset_67
    FROM track 
    WHERE popularity IS NOT NULL
),
popularity_quantiles AS (
    -- Calculate 33rd and 67th percentiles efficiently using distinct values
    SELECT 
        (SELECT t1.popularity
         FROM (
             -- Get distinct popularities sorted (much smaller set than all tracks)
             SELECT DISTINCT popularity
             FROM track
             WHERE popularity IS NOT NULL
             ORDER BY popularity
         ) t1
         CROSS JOIN track_count_q5 tc
         WHERE (
             -- Count how many tracks have popularity <= this value
             SELECT COUNT(*) 
             FROM track t2 
             WHERE t2.popularity IS NOT NULL 
               AND t2.popularity <= t1.popularity
         ) >= tc.offset_33
         ORDER BY t1.popularity
         LIMIT 1) AS p33_popularity,
        (SELECT t1.popularity
         FROM (
             -- Get distinct popularities sorted (much smaller set than all tracks)
             SELECT DISTINCT popularity
             FROM track
             WHERE popularity IS NOT NULL
             ORDER BY popularity
         ) t1
         CROSS JOIN track_count_q5 tc
         WHERE (
             -- Count how many tracks have popularity <= this value
             SELECT COUNT(*) 
             FROM track t2 
             WHERE t2.popularity IS NOT NULL 
               AND t2.popularity <= t1.popularity
         ) >= tc.offset_67
         ORDER BY t1.popularity
         LIMIT 1) AS p67_popularity
),
track_with_tiers AS (
    -- Assign popularity tiers to each track
    SELECT 
        t.track_id,
        t.popularity,
        YEAR(t.release_date) AS release_year,
        CASE 
            WHEN YEAR(t.release_date) IS NOT NULL 
            THEN CONCAT(FLOOR(YEAR(t.release_date) / 10) * 10, 's')
            ELSE 'Unknown'
        END AS decade,
        CASE 
            WHEN t.popularity <= pq.p33_popularity THEN 'Low Popularity'
            WHEN t.popularity <= pq.p67_popularity THEN 'Medium Popularity'
            ELSE 'High Popularity'
        END AS popularity_tier,
        af.tempo
    FROM track t
    CROSS JOIN popularity_quantiles pq
    INNER JOIN audio_feature af ON t.track_id = af.track_id
    WHERE t.popularity IS NOT NULL
        AND af.tempo IS NOT NULL
        AND YEAR(t.release_date) IS NOT NULL
)
SELECT 
    decade,
    popularity_tier,
    COUNT(*) AS track_count,
    ROUND(AVG(tempo), 2) AS avg_tempo,
    ROUND(MIN(tempo), 2) AS min_tempo,
    ROUND(MAX(tempo), 2) AS max_tempo,
    ROUND(STDDEV(tempo), 2) AS std_tempo
FROM track_with_tiers
GROUP BY decade, popularity_tier
ORDER BY decade DESC, 
    CASE popularity_tier 
        WHEN 'High Popularity' THEN 1
        WHEN 'Medium Popularity' THEN 2
        WHEN 'Low Popularity' THEN 3
    END;

-- Additional analysis: Summary by decade (aggregated across all popularity tiers)
WITH track_decades AS (
    SELECT 
        t.track_id,
        CASE 
            WHEN YEAR(t.release_date) IS NOT NULL 
            THEN CONCAT(FLOOR(YEAR(t.release_date) / 10) * 10, 's')
            ELSE 'Unknown'
        END AS decade,
        af.tempo
    FROM track t
    INNER JOIN audio_feature af ON t.track_id = af.track_id
    WHERE af.tempo IS NOT NULL
        AND YEAR(t.release_date) IS NOT NULL
)
SELECT 
    decade,
    COUNT(*) AS total_tracks,
    ROUND(AVG(tempo), 2) AS avg_tempo,
    ROUND(STDDEV(tempo), 2) AS std_tempo,
    ROUND(MIN(tempo), 2) AS min_tempo,
    ROUND(MAX(tempo), 2) AS max_tempo
FROM track_decades
WHERE decade != 'Unknown'
GROUP BY decade
ORDER BY decade DESC;

