#!/usr/bin/env python3
"""
Lightweight Spotify Database ETL Pipeline
Executes SQL scripts in order to load CSV data into a 3NF normalized MySQL database.
"""

import os
import sys
import logging
import mysql.connector
from mysql.connector import Error
from pathlib import Path
import argparse

# Setup logging
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(levelname)s - %(message)s',
    datefmt='%Y-%m-%d %H:%M:%S'
)
logger = logging.getLogger(__name__)

# Get script directory and project root
SCRIPT_DIR = Path(__file__).parent.absolute()
PROJECT_ROOT = SCRIPT_DIR.parent


def read_sql_file(file_path):
    """Read SQL file and return its contents."""
    try:
        with open(file_path, 'r', encoding='utf-8') as f:
            return f.read()
    except FileNotFoundError:
        logger.error(f"SQL file not found: {file_path}")
        raise
    except Exception as e:
        logger.error(f"Error reading SQL file {file_path}: {e}")
        raise


def execute_sql_file(cursor, file_path, script_name):
    """Execute SQL file statement by statement."""
    try:
        sql_content = read_sql_file(file_path)
        
        # Split into statements (simple approach - split on semicolon)
        statements = []
        current = []
        
        for line in sql_content.split('\n'):
            stripped = line.strip()
            if not stripped or stripped.startswith('--'):
                continue
            current.append(line)
            if stripped.endswith(';'):
                stmt = '\n'.join(current).strip()
                if stmt:
                    statements.append(stmt)
                current = []
        
        if current:
            stmt = '\n'.join(current).strip()
            if stmt:
                statements.append(stmt)
        
        # Execute each statement
        for statement in statements:
            if statement:
                try:
                    cursor.execute(statement)
                except Error as e:
                    error_str = str(e).lower()
                    error_code = e.errno if hasattr(e, 'errno') else None
                    # Ignore harmless errors
                    ignore_patterns = [
                        'database exists', 'already exists', 'duplicate',
                        'unknown database',  # Some versions don't support IF EXISTS
                        'check that column/key exists'  # Index doesn't exist to drop
                    ]
                    # Error codes to ignore: 1051 (Unknown table), 1091 (Can't DROP), etc.
                    ignore_codes = [1051, 1091]  # Unknown table/index errors
                    
                    if (any(ignore in error_str for ignore in ignore_patterns) or 
                        error_code in ignore_codes):
                        logger.debug(f"Ignoring expected warning: {e}")
                    else:
                        logger.error(f"Error executing {script_name}: {e}")
                        return False
        
        logger.info(f"Successfully executed {script_name}")
        return True
        
    except Error as e:
        logger.error(f"Database error executing {script_name}: {e}")
        return False
    except Exception as e:
        logger.error(f"Error executing {script_name}: {e}")
        import traceback
        logger.error(traceback.format_exc())
        return False


def run_pipeline(host='localhost', user='root', password=None, port=3306):
    """Run the complete ETL pipeline."""
    
    # Change to project root for relative paths in SQL files
    original_dir = os.getcwd()
    os.chdir(PROJECT_ROOT)
    
    connection = None
    cursor = None
    
    try:
        # Connect to MySQL
        logger.info("Connecting to MySQL server...")
        connection = mysql.connector.connect(
            host=host,
            user=user,
            password=password,
            port=port,
            allow_local_infile=True,
            connection_timeout=10
        )
        
        if connection.is_connected():
            logger.info("Connected to MySQL server")
            cursor = connection.cursor()
            
            # Create database first if it doesn't exist
            logger.info("Creating database if it doesn't exist...")
            try:
                cursor.execute("CREATE DATABASE IF NOT EXISTS spotify_project")
                cursor.execute("USE spotify_project")
                connection.commit()
                logger.info("Database ready")
            except Error as e:
                logger.error(f"Failed to create/use database: {e}")
                raise
            
            # Step 1: Create target tables (3NF normalized schema)
            logger.info("=" * 60)
            logger.info("Step 1: Creating 3NF normalized tables")
            logger.info("=" * 60)
            target_tables_path = SCRIPT_DIR / 'target_tables.sql'
            if not execute_sql_file(cursor, target_tables_path, "target_tables.sql"):
                raise Exception("Failed to create target tables")
            connection.commit()
            
            # Step 2: Create staging tables and load CSV data
            logger.info("=" * 60)
            logger.info("Step 2: Creating staging tables and loading CSV data")
            logger.info("=" * 60)
            staging_path = SCRIPT_DIR / 'staging_table.sql'
            if not execute_sql_file(cursor, staging_path, "staging_table.sql"):
                raise Exception("Failed to create staging tables and load data")
            connection.commit()
            
            # Step 3: Run ETL to load data into 3NF tables
            logger.info("=" * 60)
            logger.info("Step 3: Running ETL to populate 3NF tables")
            logger.info("=" * 60)
            logger.info("This step may take several minutes for large datasets...")
            etl_path = SCRIPT_DIR / 'etl.sql'
            if not execute_sql_file(cursor, etl_path, "etl.sql"):
                raise Exception("Failed to run ETL")
            connection.commit()
            
            # Step 4: Verify data loaded
            logger.info("=" * 60)
            logger.info("Step 4: Verifying data load")
            logger.info("=" * 60)
            verification_queries = {
                "Artists": "SELECT COUNT(*) FROM artist",
                "Genres": "SELECT COUNT(*) FROM genre",
                "Artist-Genre Links": "SELECT COUNT(*) FROM artist_genre",
                "Albums": "SELECT COUNT(*) FROM album",
                "Tracks": "SELECT COUNT(*) FROM track",
                "Audio Features": "SELECT COUNT(*) FROM audio_feature"
            }
            
            for table_name, query in verification_queries.items():
                try:
                    cursor.execute(query)
                    count = cursor.fetchone()[0]
                    logger.info(f"  {table_name}: {count:,} records")
                except Error as e:
                    logger.warning(f"  Could not count {table_name}: {e}")
            
            logger.info("=" * 60)
            logger.info("Pipeline completed successfully!")
            logger.info("=" * 60)
            
    except KeyboardInterrupt:
        logger.warning("\nPipeline interrupted by user (Ctrl+C)")
        if connection and connection.is_connected():
            connection.rollback()
        sys.exit(130)
    except Error as e:
        logger.error(f"Database error: {e}")
        if connection and connection.is_connected():
            connection.rollback()
        sys.exit(1)
    except Exception as e:
        logger.error(f"Unexpected error: {e}")
        import traceback
        logger.error(traceback.format_exc())
        sys.exit(1)
    finally:
        if cursor:
            cursor.close()
        if connection and connection.is_connected():
            connection.close()
            logger.info("MySQL connection closed")
        os.chdir(original_dir)


def main():
    """Main entry point."""
    parser = argparse.ArgumentParser(
        description='Run Spotify database ETL pipeline',
        formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument('--host', default='localhost', help='MySQL host (default: localhost)')
    parser.add_argument('--user', default='root', help='MySQL user (default: root)')
    parser.add_argument('--password', help='MySQL password')
    parser.add_argument('--port', type=int, default=3306, help='MySQL port (default: 3306)')
    
    args = parser.parse_args()
    
    # Prompt for password if not provided
    password = args.password
    if password is None:
        try:
            import getpass
            password = getpass.getpass("Enter MySQL password (press Enter if none): ") or None
        except (EOFError, KeyboardInterrupt):
            password = input("Enter MySQL password (press Enter if none): ").strip() or None
    
    run_pipeline(
        host=args.host,
        user=args.user,
        password=password,
        port=args.port
    )


if __name__ == '__main__':
    main()

