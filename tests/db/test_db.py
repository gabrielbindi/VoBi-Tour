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

total = 0

def check_validation(conn, name, output):
    global total
    total += 1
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
The trigger trg_location_snap overwrites the snap fields on INSERT and on
UPDATE OF geom. To test the CHECK constraint itself, we UPDATE only the snap
fields of an existing location (geom unchanged -> trigger does not fire).
"""

def test_not_ids_complete(conn):
    cur = conn.cursor()
    try:
        cur.execute("""
                    UPDATE location
                    SET way_osm_id = 12345, from_node_osm_id = 34567, to_node_osm_id = 1230098952,
                        edge_fraction = NULL, side = NULL
                    WHERE id = 1;
                    """)
        return False
    except errors.CheckViolation:
        return True


def test_ids_without_side(conn):
    cur = conn.cursor()
    try:
        cur.execute("""
                    UPDATE location
                    SET way_osm_id = 12345, from_node_osm_id = 34567, to_node_osm_id = 1230098952,
                        edge_fraction = 0.5, side = NULL
                    WHERE id = 1;
                    """)
        return False
    except errors.CheckViolation:
        return True


def test_ids_complete(conn):
    cur = conn.cursor()
    try:
        cur.execute("""
                    UPDATE location
                    SET way_osm_id = 12345, from_node_osm_id = 34567, to_node_osm_id = 1230098952,
                        edge_fraction = 0.5, side = 'left'
                    WHERE id = 1;
                    """)
        return True
    except errors.CheckViolation:
        return False

def test_select_ids(conn):
    cur = conn.cursor()

    try:
        cur.execute("""
                    UPDATE location
                    SET way_osm_id = 12345, from_node_osm_id = 34567, to_node_osm_id = 1230098952,
                        edge_fraction = 0.5, side = 'left'
                    WHERE id = 1;
                    """)
    except errors.CheckViolation:
        return False

    cur.execute("""
                SELECT way_osm_id, from_node_osm_id, to_node_osm_id, edge_fraction, side
                FROM location
                WHERE id = 1;
                """)

    output = cur.fetchall()
    print(" Output: ", output)

    return output == [(12345, 34567, 1230098952, 0.5, 'left')]


"""
Testing snapping trigger (trg_location_snap)
"""

def test_trigger_insert_snaps(conn):
    cur = conn.cursor()

    # new location on the same pin as location 1, WITHOUT snap fields
    cur.execute("""
                INSERT INTO location(geom, street, zip, city, label)
                SELECT geom, street, zip, city, 'TEST-TRIGGER' FROM location WHERE id = 1
                RETURNING way_osm_id, from_node_osm_id, to_node_osm_id, edge_fraction, side;
                """)
    output = cur.fetchone()

    cur.execute("""
                SELECT way_osm_id, from_node_osm_id, to_node_osm_id, edge_fraction, side
                FROM location WHERE id = 1;
                """)
    expected = cur.fetchone()
    print(" Output: ", output)

    return output[0] is not None and output == expected

def test_trigger_moved_pin(conn):
    cur = conn.cursor()

    # move the pin of location 1 onto the pin of location 2
    cur.execute("""
                UPDATE location
                SET geom = (SELECT geom FROM location WHERE id = 2)
                WHERE id = 1
                RETURNING way_osm_id, from_node_osm_id, to_node_osm_id, edge_fraction, side;
                """)
    output = cur.fetchone()

    cur.execute("""
                SELECT way_osm_id, from_node_osm_id, to_node_osm_id, edge_fraction, side
                FROM location WHERE id = 2;
                """)
    expected = cur.fetchone()

    return output[0] is not None and output == expected

def test_trigger_far_away(conn):
    cur = conn.cursor()

    # Herrengasse (city centre) is outside the imported road network -> no segment within 100 m
    cur.execute("""
                INSERT INTO location(geom, street, zip, city, label)
                VALUES (ST_SetSRID(ST_MakePoint(15.4395, 47.0707), 4326),
                        'Herrengasse', '8010', 'Graz', 'TEST-TRIGGER-FAR')
                RETURNING way_osm_id, from_node_osm_id, to_node_osm_id, edge_fraction, side;
                """)
    output = cur.fetchone()
    print(" Output: ", output)

    return output == (None, None, None, None, None)


"""
Testing stop side (NULL = use location.side, 'any' no longer allowed)
"""

def test_stop_side_any(conn):
    cur = conn.cursor()
    try:
        cur.execute("""
                    INSERT INTO stop(tour_id, location_id, side)
                    VALUES (1, (SELECT id FROM location WHERE is_depot), 'any');
                    """)
        return False
    except errors.CheckViolation:
        return True

def test_stop_side_null(conn):
    cur = conn.cursor()
    try:
        cur.execute("""
                    INSERT INTO stop(tour_id, location_id)
                    VALUES (1, (SELECT id FROM location WHERE is_depot))
                    RETURNING side;
                    """)
        return cur.fetchone()[0] is None
    except (errors.CheckViolation, errors.NotNullViolation):
        return False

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

    expected.sort()
    output.sort()

    if len(output) == 0:
        return False
    return output == expected

def test_seed_client_of_stop(conn):
    cur = conn.cursor()

    # way 1: simple queries, no join
    cur.execute("SELECT cargo_type FROM tour WHERE id = 1;")
    cargo_type = cur.fetchone()[0]

    cur.execute("SELECT id, location_id FROM stop WHERE tour_id = 1 AND special_type IS NULL;")
    stops = cur.fetchall()

    expected = []
    for stop in stops:
        stop_id = stop[0]
        location_id = stop[1]

        cur.execute("SELECT client_id FROM cargo WHERE location_id = %s AND typ = %s;",
                    (location_id, cargo_type))
        cargo_rows = cur.fetchall()

        for cargo_row in cargo_rows:
            cur.execute("SELECT name FROM client WHERE id = %s;", (cargo_row[0],))
            client_name = cur.fetchone()[0]
            expected.append((stop_id, client_name))

    # way 2: the join
    cur.execute("""
                SELECT s.id, cl.name
                FROM stop s
                JOIN tour t     ON t.id = s.tour_id
                JOIN cargo ca   ON ca.location_id = s.location_id AND ca.typ = t.cargo_type
                JOIN client cl  ON cl.id = ca.client_id
                WHERE s.tour_id = 1 AND s.special_type IS NULL;
                """)
    output = cur.fetchall()
    print(" Rows: ", len(output), "of", len(stops), "stops")

    expected.sort()
    output.sort()

    if len(output) != len(stops):
        return False
    return output == expected

def test_seed_tour_structure(conn):
    cur = conn.cursor()

    expected_counts = {1: 20, 2: 100, 3: 400}

    cur.execute("SELECT id FROM location WHERE is_depot;")
    depot_rows = cur.fetchall()
    if len(depot_rows) != 1:
        print(" Depots:", len(depot_rows))
        return False
    depot_id = depot_rows[0][0]

    for tour_id in expected_counts:
        cur.execute("SELECT count(*) FROM stop WHERE tour_id = %s AND special_type IS NULL;",
                    (tour_id,))
        customer_stops = cur.fetchone()[0]

        cur.execute("SELECT location_id FROM stop WHERE tour_id = %s AND special_type = 'start';",
                    (tour_id,))
        starts = cur.fetchall()

        cur.execute("SELECT location_id FROM stop WHERE tour_id = %s AND special_type = 'end';",
                    (tour_id,))
        ends = cur.fetchall()

        print(" Tour", tour_id, ":", customer_stops, "customer stops,",
              len(starts), "start,", len(ends), "end")

        if customer_stops != expected_counts[tour_id]:
            return False
        if len(starts) != 1 or starts[0][0] != depot_id:
            return False
        if len(ends) != 1 or ends[0][0] != depot_id:
            return False

    return True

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
accepted += check_validation(conn, "IDs without side! -- rejected", test_ids_without_side(conn))
accepted += check_validation(conn, "Complete IDs! -- accepted", test_ids_complete(conn))
accepted += check_validation(conn, "SELECT location ids ", test_select_ids(conn))

#snapping_trigger
accepted += check_validation(conn, "Trigger snaps new location", test_trigger_insert_snaps(conn))
accepted += check_validation(conn, "Trigger re-snaps moved pin", test_trigger_moved_pin(conn))
accepted += check_validation(conn, "Trigger: nothing within 100 m -- all NULL", test_trigger_far_away(conn))

#stop_side
accepted += check_validation(conn, "Stop side 'any' -- rejected", test_stop_side_any(conn))
accepted += check_validation(conn, "Stop side NULL -- accepted", test_stop_side_null(conn))

#cargo_volume
accepted += check_validation(conn, "Negative volume denied", test_negative_volume(conn))

#joins
accepted += check_validation(conn, "Driver of a tour (JOIN)", test_seed_driver_of_tour(conn))
accepted += check_validation(conn, "Client of a stop (JOIN, seed)", test_seed_client_of_stop(conn))
accepted += check_validation(conn, "Seed tours: stops, start and end at depot", test_seed_tour_structure(conn))


print(f"\n{accepted} / {total} Tests accepted")
conn.close()
