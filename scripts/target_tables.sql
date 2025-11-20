-- target_tables.sql
USE spotify_project;

CREATE TABLE artist (
    artist_id VARCHAR(50) PRIMARY KEY,
    artist_name VARCHAR(255),
    artist_popularity INT,
    followers INT
);

CREATE TABLE genre (
    genre_id INT AUTO_INCREMENT PRIMARY KEY,
    genre_name VARCHAR(100) UNIQUE
);

CREATE TABLE artist_genre (
    artist_id VARCHAR(50),
    genre_id INT,
    PRIMARY KEY (artist_id, genre_id),
    FOREIGN KEY (artist_id) REFERENCES artist(artist_id),
    FOREIGN KEY (genre_id) REFERENCES genre(genre_id)
);

CREATE TABLE album (
    album_id INT AUTO_INCREMENT PRIMARY KEY,
    album_name VARCHAR(255),
    release_year INT,
    artist_id VARCHAR(50),
    FOREIGN KEY (artist_id) REFERENCES artist(artist_id)
);

CREATE TABLE track (
    track_id VARCHAR(50) PRIMARY KEY,
    track_name VARCHAR(255),
    album_id INT,
    release_date DATE,
    duration_ms INT,
    explicit BOOLEAN,
    popularity INT,
    FOREIGN KEY (album_id) REFERENCES album(album_id)
);

CREATE TABLE audio_feature (
    track_id VARCHAR(50) PRIMARY KEY,
    danceability DECIMAL(5,4),
    energy DECIMAL(5,4),
    loudness DECIMAL(6,2),
    speechiness DECIMAL(5,4),
    acousticness DECIMAL(5,4),
    instrumentalness DECIMAL(7,6),
    liveness DECIMAL(5,4),
    valence DECIMAL(5,4),
    tempo DECIMAL(6,2),
    time_signature INT,
    key_mode VARCHAR(10),
    FOREIGN KEY (track_id) REFERENCES track(track_id)
);
