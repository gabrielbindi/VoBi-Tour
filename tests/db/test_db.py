import psycopg
from psycopg import errors

DB_URL = "postgresql://vobi:vobi@localhost:5433/vobi_test"
conn = psycopg.connect(DB_URL)


"""
Testing vehicle_height
"""

def test_negative_height(conn):
    cur = conn.cursor()
    try:
        cur.execute("INSERT INTO vehicle(plate, height) VALUES ('G-123AB', '-100')")
        return false
    except errors.CheckViolation:
        return true

def test_positive_height(conn):
    cur = conn.cursor()
    try:
        cur.execute("INSERT INTO vehicle(plate, height) VALUES ('G-123AB, '3.5')")
        return true
    except errors.CheckViolation:
        return false

"""
Testing vehicle_width
"""

def test_negative_width(conn):
    cur = conn.cursor()
    try:
        cur.execute("INSERT INTO vehicle(plate, width) VALUES ('G-123AB', '-100')")
        return false
    except errors.CheckViolation:
        return true

def test_positive_width(conn):
    cur = conn.cursor()
    try:
        cur.execute("INSERT INTO vehicle(plate, width) VALUES ('G-123AB', '-100')")
        return false
    except errors.CheckViolation:
        return true

def test_select_height(conn):
    cur = conn.cursor()

    cur.execute("SELECT id, plate, height FROM vehicle WHERE height > 3")
    output = cur.fetchall()
    print(" Output: ", output)

"""
Testing vehicle_weight
"""





