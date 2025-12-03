#!/usr/bin/env python3
"""
Export Query Results to CSV
Executes queries from aroca_queries.sql and exports results to CSV files in the output folder.
"""

import os
import sys
import logging
import mysql.connector
from mysql.connector import Error
from pathlib import Path
import argparse
import csv
import re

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
OUTPUT_DIR = PROJECT_ROOT / 'output'


def ensure_output_dir():
    """Create output directory if it doesn't exist."""
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    logger.info(f"Output directory: {OUTPUT_DIR}")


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


def extract_queries(sql_content):
    """
    Extract individual queries from SQL file.
    Returns a list of tuples: (query_name, query_sql)
    """
    queries = []
    
    # Split by comment headers that indicate new queries
    # Look for patterns like "-- Q3:", "-- Q4:", "-- Additional analysis:", etc.
    sections = re.split(r'--\s*={50,}\s*\n--\s*(Q\d+|Additional)', sql_content)
    
    current_query = None
    current_sql = []
    in_query = False
    
    lines = sql_content.split('\n')
    i = 0
    
    while i < len(lines):
        line = lines[i]
        stripped = line.strip()
        
        # Skip USE statements and initial comments
        if stripped.startswith('USE ') or (stripped.startswith('--') and not in_query):
            i += 1
            continue
        
        # Check for query section headers
        if '-- Q3:' in line or '-- Q4:' in line or '-- Q5:' in line:
            # Save previous query if exists
            if current_query and current_sql:
                query_text = '\n'.join(current_sql).strip()
                if query_text and query_text.endswith(';'):
                    queries.append((current_query, query_text))
            
            # Start new query
            if 'Q3:' in line:
                if 'Additional' in lines[i+1] if i+1 < len(lines) else False:
                    current_query = 'Q3_feature_differences'
                else:
                    current_query = 'Q3_high_popularity_vs_all'
            elif 'Q4:' in line:
                if 'Additional' in lines[i+1] if i+1 < len(lines) else False:
                    current_query = 'Q4_artist_year_ranges'
                else:
                    current_query = 'Q4_new_vs_established'
            elif 'Q5:' in line:
                if 'Additional' in lines[i+1] if i+1 < len(lines) else False:
                    current_query = 'Q5_decade_summary'
                else:
                    current_query = 'Q5_tempo_by_decade_and_popularity'
            
            current_sql = []
            in_query = True
            i += 1
            continue
        
        # Check for "Additional analysis" or "Additional breakdown" headers
        if '-- Additional' in line and in_query:
            # Save previous query
            if current_query and current_sql:
                query_text = '\n'.join(current_sql).strip()
                if query_text and query_text.endswith(';'):
                    queries.append((current_query, query_text))
            
            # Determine which additional query this is
            if 'Q3' in queries[-1][0] if queries else False:
                current_query = 'Q3_feature_differences'
            elif 'Q4' in queries[-1][0] if queries else False:
                current_query = 'Q4_artist_year_ranges'
            elif 'Q5' in queries[-1][0] if queries else False:
                current_query = 'Q5_decade_summary'
            
            current_sql = []
            i += 1
            continue
        
        # Collect SQL lines
        if in_query:
            current_sql.append(line)
            # Check if this is the end of a query (semicolon on its own or at end of line)
            if stripped.endswith(';'):
                query_text = '\n'.join(current_sql).strip()
                if query_text:
                    queries.append((current_query, query_text))
                current_sql = []
                current_query = None
                in_query = False
        
        i += 1
    
    # Handle last query if file doesn't end with semicolon
    if current_query and current_sql:
        query_text = '\n'.join(current_sql).strip()
        if query_text:
            queries.append((current_query, query_text))
    
    return queries


def extract_queries_manual(sql_content):
    """
    Extract queries by parsing the SQL file line by line.
    Identifies queries by their comment headers.
    """
    queries = []
    lines = sql_content.split('\n')
    
    current_query_name = None
    current_query_lines = []
    in_query = False
    current_section = None
    
    i = 0
    while i < len(lines):
        line = lines[i]
        stripped = line.strip()
        
        # Skip USE statement
        if stripped.startswith('USE '):
            i += 1
            continue
        
        # Detect section headers
        if '-- Q3:' in line:
            # Save previous query if exists
            if current_query_name and current_query_lines:
                query_sql = '\n'.join(current_query_lines).strip()
                if query_sql:
                    queries.append((current_query_name, query_sql))
            
            current_section = 'Q3'
            current_query_name = 'Q3_high_popularity_vs_all'
            current_query_lines = []
            in_query = False
            i += 1
            continue
        
        if '-- Additional analysis:' in line and current_section == 'Q3':
            # Save previous query
            if current_query_name and current_query_lines:
                query_sql = '\n'.join(current_query_lines).strip()
                if query_sql:
                    queries.append((current_query_name, query_sql))
            
            current_query_name = 'Q3_feature_differences'
            current_query_lines = []
            in_query = False
            i += 1
            continue
        
        if '-- Q4:' in line:
            # Save previous query
            if current_query_name and current_query_lines:
                query_sql = '\n'.join(current_query_lines).strip()
                if query_sql:
                    queries.append((current_query_name, query_sql))
            
            current_section = 'Q4'
            current_query_name = 'Q4_new_vs_established'
            current_query_lines = []
            in_query = False
            i += 1
            continue
        
        if '-- Additional breakdown' in line and current_section == 'Q4':
            # Save previous query
            if current_query_name and current_query_lines:
                query_sql = '\n'.join(current_query_lines).strip()
                if query_sql:
                    queries.append((current_query_name, query_sql))
            
            current_query_name = 'Q4_artist_year_ranges'
            current_query_lines = []
            in_query = False
            i += 1
            continue
        
        if '-- Q5:' in line:
            # Save previous query
            if current_query_name and current_query_lines:
                query_sql = '\n'.join(current_query_lines).strip()
                if query_sql:
                    queries.append((current_query_name, query_sql))
            
            current_section = 'Q5'
            current_query_name = 'Q5_tempo_by_decade_and_popularity'
            current_query_lines = []
            in_query = False
            i += 1
            continue
        
        if '-- Additional analysis:' in line and current_section == 'Q5':
            # Save previous query
            if current_query_name and current_query_lines:
                query_sql = '\n'.join(current_query_lines).strip()
                if query_sql:
                    queries.append((current_query_name, query_sql))
            
            current_query_name = 'Q5_decade_summary'
            current_query_lines = []
            in_query = False
            i += 1
            continue
        
        # Collect SQL lines (skip comment-only lines and empty lines at start)
        if current_query_name:
            # Start collecting when we see WITH or SELECT
            if not in_query and (stripped.startswith('WITH') or stripped.startswith('SELECT')):
                in_query = True
            
            if in_query:
                current_query_lines.append(line)
                # Stop if we hit a semicolon (end of query)
                if stripped.endswith(';'):
                    query_sql = '\n'.join(current_query_lines).strip()
                    if query_sql:
                        queries.append((current_query_name, query_sql))
                    current_query_lines = []
                    in_query = False
                    # Keep current_query_name in case there's another query in same section
        
        i += 1
    
    # Handle last query if file doesn't end properly
    if current_query_name and current_query_lines:
        query_sql = '\n'.join(current_query_lines).strip()
        if query_sql:
            queries.append((current_query_name, query_sql))
    
    return queries


def execute_query_and_export(cursor, query_name, query_sql, output_file):
    """Execute a query and export results to CSV."""
    try:
        logger.info(f"Executing query: {query_name}")
        cursor.execute(query_sql)
        
        # Get column names
        columns = [desc[0] for desc in cursor.description]
        
        # Fetch all results
        results = cursor.fetchall()
        
        # Write to CSV
        with open(output_file, 'w', newline='', encoding='utf-8') as csvfile:
            writer = csv.writer(csvfile)
            # Write header
            writer.writerow(columns)
            # Write data
            writer.writerows(results)
        
        logger.info(f"  Exported {len(results)} rows to {output_file.name}")
        return True
        
    except Error as e:
        logger.error(f"Error executing query {query_name}: {e}")
        return False
    except Exception as e:
        logger.error(f"Unexpected error with query {query_name}: {e}")
        import traceback
        logger.error(traceback.format_exc())
        return False


def run_queries(host='localhost', user='root', password=None, port=3306):
    """Run queries and export results to CSV."""
    
    ensure_output_dir()
    
    # Change to project root for relative paths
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
            
            # Use the database
            cursor.execute("USE spotify_project")
            logger.info("Using database: spotify_project")
            
            # Read SQL file
            sql_file = SCRIPT_DIR / 'aroca_queries.sql'
            logger.info(f"Reading SQL file: {sql_file}")
            sql_content = read_sql_file(sql_file)
            
            # Extract queries
            logger.info("Extracting queries from SQL file...")
            queries = extract_queries_manual(sql_content)
            
            if not queries:
                logger.warning("No queries found in SQL file. Trying alternative extraction method...")
                queries = extract_queries(sql_content)
            
            if not queries:
                logger.error("Failed to extract any queries from SQL file")
                return False
            
            logger.info(f"Found {len(queries)} queries to execute")
            
            # Execute each query and export to CSV
            logger.info("=" * 60)
            logger.info("Executing queries and exporting results...")
            logger.info("=" * 60)
            
            success_count = 0
            for query_name, query_sql in queries:
                # Create output filename
                output_filename = f"{query_name}.csv"
                output_file = OUTPUT_DIR / output_filename
                
                if execute_query_and_export(cursor, query_name, query_sql, output_file):
                    success_count += 1
            
            logger.info("=" * 60)
            logger.info(f"Successfully exported {success_count}/{len(queries)} queries")
            logger.info(f"Results saved to: {OUTPUT_DIR}")
            logger.info("=" * 60)
            
            return success_count == len(queries)
            
    except KeyboardInterrupt:
        logger.warning("\nProcess interrupted by user (Ctrl+C)")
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
        description='Export query results from aroca_queries.sql to CSV files',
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
    
    run_queries(
        host=args.host,
        user=args.user,
        password=password,
        port=args.port
    )


if __name__ == '__main__':
    main()

