import os
import psycopg

from dotenv import load_dotenv

load_dotenv()

db_host = os.getenv("POSTGRES_DB")
db_user = os.getenv("POSTGRES_USER")
db_password = os.getenv("POSTGRES_PASSWORD")
db_port = os.getenv("POSTGRES_PORT")

print(db_host, db_password, db_port, db_user)
