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
def clear_crew_members(conn):
    """Delete all crew members from the DB."""
    sql = "TRUNCATE TABLE crew_member RESTART IDENTITY CASCADE"
    conn.execute(sql)

@connect_db
def crew_member(conn):
    """Generate a random crew member and insert it into the DB."""
    clear_crew_members()

    for i in range(10):
        name = fake.first_name()
        last_name = fake.last_name()
        phone = fake.phone_number()
        service_number = fake.random_number(digits=6, fix_len=True)

        sql = """
        INSERT INTO crew_member (name, last_name, phone, service_number)
        VALUES (%s, %s, %s, %s)
        """

        cur = conn.execute(sql, (name, last_name, phone, service_number))

@connect_db
def select_crew_members(conn):
    """Select all crew member from the DB."""
    sql = "SELECT * FROM crew_member"
    cur = conn.execute(sql)
    return cur.fetchall()

if __name__ == "__main__":
    crew_member()
    for i in select_crew_members():
        print(i)


