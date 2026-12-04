import psycopg
import os
from psycopg import errors
from dotenv import load_dotenv

load_dotenv()

def connect():
    """Open a connection to the DB container (port is published on localhost)."""
    conn = psycopg.connect(
        host=os.getenv("POSTGRES_HOST"),
        dbname=os.getenv("POSTGRES_DB"),
        user=os.getenv("POSTGRES_USER"),
        password=os.getenv("POSTGRES_PASSWORD"),
        port=os.getenv("POSTGRES_PORT"),
    )
    return conn

conn = connect()

def check_validation(conn, name, output):
    conn.rollback()
    if output:
        print("OK ", name)
        return 1
    else:
        print("FEHLER ", name)
        return 0

"""
Testing vehicle_height
"""

def test_negative_height(conn):
    cur = conn.cursor()
    try:
        cur.execute("INSERT INTO vehicle(plate, height, width, weight) VALUES ('G-123AB', '-1', '3.7', '7.5');")
        return False
    except errors.CheckViolation:
        return True

def test_positive_height(conn):
    cur = conn.cursor()
    try:
        cur.execute("INSERT INTO vehicle(plate, height, width, weight) VALUES ('G-123AB', '3.5', '3.7', '7.5');")
        return True
    except errors.CheckViolation:
        return False

def test_select_height(conn):
    cur = conn.cursor()

    cur.execute("SELECT id, plate, height FROM vehicle WHERE height > 3;")
    output = cur.fetchall()
    print(" Output: ", output)

    for row in output:
        if row[2] <= 3:
            return False
    return True


"""
Testing vehicle_width
"""

def test_negative_width(conn):
    cur = conn.cursor()
    try:
        cur.execute("INSERT INTO vehicle(plate, height, width, weight) VALUES ('G-123AB','3.5', '-1', '7.5');")
        return False
    except errors.CheckViolation:
        return True

def test_positive_width(conn):
    cur = conn.cursor()
    try:
        cur.execute("INSERT INTO vehicle(plate, height, width, weight) VALUES ('G-123AB', '3.5', '3.7', '7.5');")
        return True
    except errors.CheckViolation:
        return False

def test_select_width(conn):
    cur = conn.cursor()

    cur.execute("SELECT id, plate, width FROM vehicle WHERE width > 0 LIMIT 10;")
    output = cur.fetchall()
    print(" Output: ", output)

    for row in output:
        if row[2] <= 0:
            return False
    return True



"""
Testing location_ids
"""

def test_not_ids_complete(conn):
    cur = conn.cursor()
    try:
        cur.execute("""
                    INSERT INTO location(geom, street, zip, city, label,
                                         way_osm_id, from_node_osm_id, to_node_osm_id)
                    VALUES (ST_SetSRID(ST_MakePoint(15.4395, 47.0707), 4326),
                            'Herrengasse', '8010', 'Graz', 'TEST-LOCATION',
                            12345, 34567, 1230098952);
                    """)
        return False
    except errors.CheckViolation:
        return True


def test_ids_complete(conn):
    cur = conn.cursor()
    try:
        cur.execute("""
                    INSERT INTO location(geom, street, zip, city, label,
                                         way_osm_id, from_node_osm_id, to_node_osm_id, edge_fraction)
                    VALUES (ST_SetSRID(ST_MakePoint(15.4395, 47.0707), 4326),
                            'Herrengasse', '8010', 'Graz', 'TEST-LOCATION',
                            12345, 34567, 1230098952, 0.5);
                    """)
        return True
    except errors.CheckViolation:
        return False

def test_select_ids(conn):
    cur = conn.cursor()

    cur.execute("""
                INSERT INTO location(geom, street, zip, city, label,
                                     way_osm_id, from_node_osm_id, to_node_osm_id, edge_fraction)
                VALUES (ST_SetSRID(ST_MakePoint(15.4395, 47.0707), 4326),
                        'Herrengasse', '8010', 'Graz', 'TEST-LOCATION',
                        12345, 34567, 1230098952, 0.5);
                """)

    cur.execute("""
                SELECT way_osm_id, from_node_osm_id, to_node_osm_id, edge_fraction
                FROM location
                WHERE label = 'TEST-LOCATION';
                """)

    output = cur.fetchall()
    print(" Output: ", output)

    return output == [(12345, 34567, 1230098952, 0.5)]

"""
Testing cargo volume
"""

def test_negative_volume(conn):
    cur = conn.cursor()

    cur.execute("INSERT INTO client(name) VALUES ('Test Client') RETURNING id;")
    client_id = cur.fetchone()[0]

    cur.execute("""
                INSERT INTO location(geom, street, zip, city, label)
                VALUES (ST_SetSRID(ST_MakePoint(15.4395, 47.0707), 4326),
                        'Herrengasse', '8010', 'Graz', 'TEST-CARGO')
                RETURNING id;
                """)
    location_id = cur.fetchone()[0]

    try:
        cur.execute("""
                    INSERT INTO cargo(client_id, location_id, typ, volume)
                    VALUES (%s, %s, 'paper', -10);
                    """, (client_id, location_id))
        return False
    except errors.CheckViolation:
        return True

"""
Testing joins (who drives a tour, who is the client of a stop)
"""

def test_seed_driver_of_tour(conn):
    cur = conn.cursor()

    # way 1: simple queries, no join. All crew members of tour 1.
    cur.execute("SELECT crew_id FROM tour_crew WHERE tour_id = 1;")
    rows = cur.fetchall()

    crew_ids = []
    for row in rows:
        crew_ids.append(row[0])

    expected = []
    for crew_id in crew_ids:
        cur.execute("SELECT last_name FROM crew_member WHERE id = %s;", (crew_id,))
        row = cur.fetchone()
        expected.append(row[0])

    # way 2: the join
    cur.execute("""
                SELECT c.last_name
                FROM tour t
                JOIN tour_crew tc ON tc.tour_id = t.id
                JOIN crew_member c ON c.id = tc.crew_id
                WHERE t.id = 1;
                """)
    rows = cur.fetchall()

    output = []
    for row in rows:
        output.append(row[0])
    print(" Output: ", output)

    # the join does not promise an order, so sort both lists before comparing
    expected.sort()
    output.sort()

    if len(output) == 0:
        return False   # a tour without a driver is an error
    return output == expected

accepted = 0

#vehicle_height
accepted += check_validation(conn, "Negative height denied", test_negative_height(conn))
accepted += check_validation(conn, "Positive height accepted", test_positive_height(conn))
accepted += check_validation(conn, "SELECT vehicle height ", test_select_height(conn))

#vehicle_width
accepted += check_validation(conn, "Negative width denied", test_negative_width(conn))
accepted += check_validation(conn, "Positive width accepted", test_positive_width(conn))
accepted += check_validation(conn, "SELECT vehicle width ", test_select_width(conn))

#location_ids
accepted += check_validation(conn, "Incomplete IDs! -- rejected", test_not_ids_complete(conn))
accepted += check_validation(conn, "Complete IDs! -- accepted", test_ids_complete(conn))
accepted += check_validation(conn, "SELECT location ids ", test_select_ids(conn))

#cargo_volume
accepted += check_validation(conn, "Negative volume denied", test_negative_volume(conn))

#joins
accepted += check_validation(conn, "Driver of a tour (JOIN)", test_seed_driver_of_tour(conn))


print(f"\n{accepted} / 11 Tests accepted")
conn.close()
