import os
import psycopg

from dotenv import load_dotenv

load_dotenv()

def connect():
    conn = psycopg.connect(
        host=os.getenv("POSTGRES_HOST"),
        dbname=os.getenv("POSTGRES_DB"),
        user=os.getenv("POSTGRES_USER"),
        password=os.getenv("POSTGRES_PASSWORD"),
        port=os.getenv("POSTGRES_PORT")
    )
    return conn

with connect().cursor() as cur:
    cur.execute("SELECT version();")
    print(cur.fetchone())
