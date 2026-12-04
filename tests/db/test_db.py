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
        cur.execute("INSERT INTO vehicle(plate, height) VALUES ('G-123AB', '-100');")
        return False
    except errors.CheckViolation:
        return True

def test_positive_height(conn):
    cur = conn.cursor()
    try:
        cur.execute("INSERT INTO vehicle(plate, height) VALUES ('G-123AB, '3.5');")
        return True
    except errors.CheckViolation:
        return False

def test_select_height(conn):
    cur = conn.cursor()

    cur.execute("SELECT id, plate, height FROM vehicle WHERE height > 3;")
    output = cur.fetchall()
    print(" Output: ", output)


"""
Testing vehicle_width
"""

def test_negative_width(conn):
    cur = conn.cursor()
    try:
        cur.execute("INSERT INTO vehicle(plate, width) VALUES ('G-123AB', '-100');")
        return False
    except errors.CheckViolation:
        return True

def test_positive_width(conn):
    cur = conn.cursor()
    try:
        cur.execute("INSERT INTO vehicle(plate, width) VALUES ('G-123AB', '100');")
        return True
    except errors.CheckViolation:
        return False

def test_select_weight(conn):
    cur = conn.cursor()

    cur.execute("SELECT id, plate, weight FROM vehicle WHERE weight > 3;")
    output = cur.fetchall()
    print(" Output: ", output)

"""
Testing location_ids
"""

def test_not_ids_complete(conn):
    cur = conn.cursor()
    try:
        cur.execute("""
                    INSERT INTO location(way_osm_id, from_node_osm_id, to_node_osm_id)
                    VALUES ('12345', '34567', '1230098952');
                    """)
        return False
    except error.CheckViolation:
        return True


def test_ids_complete(conn):
    cur = conn.cursor()
    try:
        cur.execute("""
                    INSERT INTO location(way_osm_id, from_node_osm_id, to_node_osm_id, edge_fraction)
                    VALUES ('12345', '34567', '1230098952', '0.5');
                    """)
        return True
    except error.CheckViolation:
        return False

def test_select_ids(conn):
    cur = conn.cursor()

    cur.execute("""
                SELECT way_osm_id, from_node_osm_id, to_node_osm_id, edge_fraction
                FROM location
                LIMIT 10;
                """)
    output = cur.fetchall()
    print(" Output: ", output)


"""
Testing cargo volume
"""

def test_negative_volume(conn):
    cur = conn.cursor()

    try:
        cur.execute("INSERT INTO cargo(volume) INSERT('-10');")
        return False
    except error.CheckViolation:
        return True

