import os
import psycopg

from dotenv import load_dotenv
from psycopg.rows import dict_row

load_dotenv()

def connect():
    """Open a connection to the DB container (port is published on localhost)."""
    conn = psycopg.connect(
        host=os.getenv("POSTGRES_HOST"),
        dbname=os.getenv("POSTGRES_DB"),
        user=os.getenv("POSTGRES_USER"),
        password=os.getenv("POSTGRES_PASSWORD"),
        port=os.getenv("POSTGRES_PORT"),
        row_factory=dict_row,
    )
    return conn

with connect().cursor() as cur:
    cur.execute("SELECT version();")
    print(cur.fetchone())
