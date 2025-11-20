# Spotify Database ETL Pipeline

This project contains scripts to load Spotify CSV data into a normalized 3NF MySQL database.

## Project Structure

```
spotify-db/
├── data/
│   ├── artists.csv      # Artist data
│   └── tracks.csv       # Track data
├── scripts/
│   ├── target_tables.sql    # Creates 3NF normalized tables
│   ├── staging_table.sql    # Creates staging tables and loads CSV data
│   └── etl.sql              # Transforms and loads data into 3NF tables
├── master_pipeline.py       # Python script to run entire pipeline
├── requirements.txt         # Python dependencies
└── README.md               # This file
```

## Prerequisites

1. **MySQL Server** installed and running
2. **Python 3.6+** installed
3. **MySQL Connector for Python**:
   ```bash
   pip install -r requirements.txt
   ```

## Database Schema

The pipeline creates a 3NF normalized database with the following tables:

- **artist** - Artist information (id, name, popularity, followers)
- **genre** - Music genres
- **artist_genre** - Many-to-many relationship between artists and genres
- **album** - Album information (grouped by artist and release year)
- **track** - Track information
- **audio_feature** - Audio features for each track (danceability, energy, etc.)

## Usage

### Option 1: Run the Master Pipeline Script (Recommended)

The `master_pipeline.py` script runs all SQL scripts in the correct order:

```bash
# From the spotify-db directory
python master_pipeline.py

# Or with command-line arguments
python master_pipeline.py --host localhost --user root --password yourpassword

# Or let it prompt for password
python master_pipeline.py --user myuser
```

The script will:
1. Create the 3NF normalized tables
2. Create staging tables and load CSV data
3. Transform and load data into the 3NF tables
4. Verify the data load with record counts

### Option 2: Run SQL Scripts Manually

If you prefer to run the SQL scripts manually:

```bash
# 1. Create target tables
mysql -u root -p < scripts/target_tables.sql

# 2. Create staging tables and load data (run from spotify-db directory)
mysql -u root -p < scripts/staging_table.sql

# 3. Run ETL
mysql -u root -p < scripts/etl.sql
```

**Important**: When running `staging_table.sql` manually, make sure you're in the `spotify-db` directory so the relative paths (`data/artists.csv`, `data/tracks.csv`) work correctly.

## Configuration

### MySQL Settings

The `LOAD DATA LOCAL INFILE` command requires:
- MySQL server configured to allow local file loading
- Client connection with `allow_local_infile=True` (handled automatically by the Python script)

If you encounter issues with `LOAD DATA LOCAL INFILE`, you may need to:
1. Enable it in MySQL server configuration
2. Or modify the scripts to use a different loading method

### File Paths

All paths in the scripts are relative to the `spotify-db` directory:
- CSV files: `data/artists.csv`, `data/tracks.csv`
- SQL scripts: `scripts/*.sql`

## Troubleshooting

### "File not found" errors
- Make sure you're running scripts from the `spotify-db` directory
- Verify that `data/artists.csv` and `data/tracks.csv` exist

### "Access denied" errors
- Check MySQL user permissions
- Ensure the user has CREATE, INSERT, and FILE privileges

### "LOAD DATA LOCAL INFILE" errors
- Verify MySQL server allows local file loading
- Check file permissions on the CSV files
- Ensure the MySQL user has FILE privilege

## Data Notes

- **Album names**: Since album names are not in the CSV, albums are created by grouping tracks by artist and release year with generic names like "Album - 2020"
- **Genres**: Parsed from array format in CSV (e.g., `['pop', 'rock']`)
- **Artist IDs**: Extracted from array format in tracks CSV (uses first artist if multiple)


