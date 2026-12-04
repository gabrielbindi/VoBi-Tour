import os
import psycopg

from dotenv import load_dotenv
from psycopg.rows import dict_row
from functools import wraps
from faker import Faker

fake = Faker("de_AT")
Faker.seed(42)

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

def connect_db(func):
    """Decorator: gives the function an open connection as first argument.

    "with connect() as conn" commits when the block ends without an error,
    rolls back when an exception happens, and closes the connection.
    """
    @wraps(func)
    def wrapper(*args, **kwargs):
        with connect() as conn:
            return func(conn, *args, **kwargs)
    return wrapper

@connect_db
def version(conn):
    sql = "SELECT version() AS version"

    cur = conn.execute(sql)
    return cur.fetchone()

if __name__ == "__main__":
    print(version())


