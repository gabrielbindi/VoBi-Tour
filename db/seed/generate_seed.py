import os
import psycopg
import json

from dotenv import load_dotenv
from psycopg.rows import dict_row
from functools import wraps
from faker import Faker

fake = Faker("de_AT")
Faker.seed(42)

ADDRESSES = "../osm/data/addresses.geojson"

load_dotenv()
bbox_env = os.getenv("BBOX")
if not bbox_env:
    raise SystemExit("ERROR: BBOX is not set in .env")
MIN_LON, MIN_LAT, MAX_LON, MAX_LAT = map(float, bbox_env.split(","))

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
def clear_crew_members_and_account(conn):
    """Delete all crew members from the DB."""
    sql_crew = "TRUNCATE TABLE crew_member RESTART IDENTITY CASCADE"
    sql_account = "TRUNCATE TABLE account RESTART IDENTITY CASCADE"
    conn.execute(sql_crew)
    conn.execute(sql_account)

@connect_db
def fill_crew_members_and_account(conn):
    """Generate a random crew member and insert it into the DB."""
    clear_crew_members_and_account()

    for i in range(10):
        name = fake.first_name()
        last_name = fake.last_name()
        phone = fake.phone_number()
        service_number = fake.random_number(digits=6, fix_len=True)

        sql_crew = """
        INSERT INTO crew_member (name, last_name, phone, service_number)
        VALUES (%s, %s, %s, %s)
        """

        sql_account = """
        INSERT INTO account (crew_id, username, password_hash, role, created_at)
        VALUES (%s, %s, %s, %s, NOW())
        """

        conn.execute(sql_crew, (name, last_name, phone, service_number))
        conn.execute(sql_account, (i + 1, f"{name.lower()}.{last_name.lower()}", "hashed_password", "driver"))

@connect_db
def clear_vehicle(conn):
    """Delete all vehicles from the DB."""
    sql = "TRUNCATE TABLE vehicle RESTART IDENTITY CASCADE"
    conn.execute(sql)

@connect_db
def fill_vehicle(conn):
    """Generate a random vehicle and insert it into the DB."""
    clear_vehicle()

    for i in range(10):
        plate = fake.license_plate()
        height = fake.random_int(min=3, max=6)
        width = fake.random_int(min=1, max=5)
        weight = fake.random_int(min=1, max=40)

        sql = """
        INSERT INTO vehicle (plate, height, width, weight)
        VALUES (%s, %s, %s, %s)
        """

        conn.execute(sql, (plate, height, width, weight))

@connect_db
def clear_client(conn):
    """Delete all clients from the DB."""
    sql = "TRUNCATE TABLE client RESTART IDENTITY CASCADE"
    conn.execute(sql)

@connect_db
def fill_client(conn):
    """Generate a random client and insert it into the DB."""
    clear_client()

    for i in range(100):
        name = fake.name()
        phone = fake.phone_number()

        sql = """
        INSERT INTO client (name, phone)
        VALUES (%s, %s)
        """

        conn.execute(sql, (name, phone))

@connect_db
def clear_location(conn):
    """Delete all locations from the DB."""
    sql = "TRUNCATE TABLE location RESTART IDENTITY CASCADE"
    conn.execute(sql)

def load_addresses():
    """Load addresses from a GeoJSON file."""
    skipped = 0
    with open(ADDRESSES, "r", encoding="utf-8") as f:
        features = json.load(f)["features"]

    addresses = {}
    for feature in features:
        properties = feature["properties"]
        
        address = properties.get("addr:street")
        house_number = properties.get("addr:housenumber")
        postal_code = properties.get("addr:postcode")
        city = properties.get("addr:city")

        key = (address, house_number, postal_code, city)
        if not all(key):
            skipped += 1
            continue

        addresses[key] = feature
    print(f"Loaded {len(addresses)} addresses from {ADDRESSES}, skipped {skipped} incomplete addresses")
    return addresses

def location_is_new(conn, street, house_number, zip, city):
    """True if the location is not in the DB yet."""
    sql = """
    SELECT 1 FROM location
    WHERE street = %s AND house_number = %s AND zip = %s AND city = %s
    """
    cur = conn.execute(sql, (street, house_number, zip, city))

    if cur.fetchone() is None:
        return True
    else:
        return False

def polygon_to_point(conn, geometry):
    """Convert a polygon (or point) geometry to a point."""
    geojson_text = json.dumps(geometry)
    sql = """
        SELECT ST_SetSRID(ST_Centroid(ST_GeomFromGeoJSON(%s)), 4326) AS geom
    """
    cur = conn.execute(sql, (geojson_text,))
    return cur.fetchone()["geom"]

def is_inside_bbox(conn, point):
    """True if the point lies inside the test area (BBOX)."""
    sql = """
        SELECT ST_Intersects(%s::geometry,
                             ST_MakeEnvelope(%s, %s, %s, %s, 4326)) AS inside
    """
    cur = conn.execute(sql, (point, MIN_LON, MIN_LAT, MAX_LON, MAX_LAT))
    return cur.fetchone()["inside"]

@connect_db
def insert_location(conn):
    """Insert addresses into the DB."""
    clear_location()
    skipped = 0
    addresses = load_addresses()
    for pair in addresses.items():
        label = pair[1]["properties"].get("name") or f"{pair[0][0]} {pair[0][1]}"

        if location_is_new(conn, pair[0][0], pair[0][1], pair[0][2], pair[0][3]):
            point = polygon_to_point(conn, pair[1]["geometry"])
            if not is_inside_bbox(conn, point):
                skipped += 1
                continue
            sql = """
            INSERT INTO location (geom, street, house_number, zip, city, label)
            VALUES (%s, %s, %s, %s, %s, %s)
            """
            conn.execute(sql, (point, pair[0][0], pair[0][1], pair[0][2], pair[0][3], label))
    print(f"Skipped {skipped} addresses outside BBOX")
    set_depot(conn)

def set_depot(conn):
    """Mark the first location as the depot (only if there is none yet)."""
    sql = """
    UPDATE location
    SET is_depot = true, label = 'Depot'
    WHERE id = (SELECT min(id) FROM location)
      AND NOT EXISTS (SELECT 1 FROM location WHERE is_depot)
    """
    conn.execute(sql)

@connect_db
def clear_tour(conn):
    """Delete all tours from the DB."""
    sql = "TRUNCATE TABLE tour RESTART IDENTITY CASCADE"
    conn.execute(sql)

@connect_db
def fill_tour(conn):
    """Generate a random tour and insert it into the DB."""
    clear_tour()

    for i in range(10):
        name = f"Tour {i + 1}"
        date = fake.date_time_this_year()
        status = fake.random_element(elements=("planned", "active", "done"))
        cargo_type = fake.random_element(elements=('paper', 'residual_waste', 'packaging', 'parcel', 'passenger'))

        sql = """
        INSERT INTO tour (name, date, status, cargo_type)
        VALUES (%s, %s, %s, %s)
        """

        conn.execute(sql, (name, date, status, cargo_type))

@connect_db
def clear_cargo(conn):
    """Delete all cargo from the DB."""
    sql = "TRUNCATE TABLE cargo RESTART IDENTITY CASCADE"
    conn.execute(sql)

@connect_db
def fill_cargo(conn):
    """One cargo per customer stop location, with the cargo type of the tour."""
    clear_cargo()

    # all (location, cargo type) pairs that the tours need
    # ORDER BY: same order on every run, so Faker gives the same values every time
    sql_pairs = """
    SELECT DISTINCT s.location_id, t.cargo_type
    FROM stop s
    JOIN tour t ON t.id = s.tour_id
    WHERE s.special_type IS NULL
    ORDER BY s.location_id, t.cargo_type
    """
    pairs = conn.execute(sql_pairs).fetchall()

    for pair in pairs:
        client_id = fake.random_int(min=1, max=100)
        volume = fake.random_int(min=1, max=420)

        sql = """
        INSERT INTO cargo (client_id, location_id, typ, volume)
        VALUES (%s, %s, %s, %s)
        """
        conn.execute(sql, (client_id, pair["location_id"], pair["cargo_type"], volume))

@connect_db
def clear_tour_crew(conn):
    """Delete all tour_crew from the DB."""
    sql = "TRUNCATE TABLE tour_crew RESTART IDENTITY CASCADE"
    conn.execute(sql)

@connect_db
def fill_tour_crew(conn):
    """Generate a random tour_crew and insert it into the DB."""
    clear_tour_crew()
    used = set()

    for i in range(10):
        crew_id = fake.random_int(min=1, max=10)
        tour_id = fake.random_int(min=1, max=10)

        while (tour_id, crew_id) in used:
            crew_id = fake.random_int(min=1, max=10)
            tour_id = fake.random_int(min=1, max=10)
        used.add((tour_id, crew_id))

        sql = """
        INSERT INTO tour_crew (tour_id, crew_id)
        VALUES (%s, %s)
        """

        conn.execute(sql, (tour_id, crew_id))

@connect_db
def clear_tour_vehicle(conn):
    """Delete all tour_vehicle from the DB."""
    sql = "TRUNCATE TABLE tour_vehicle RESTART IDENTITY CASCADE"
    conn.execute(sql)

@connect_db
def fill_tour_vehicle(conn):
    """Generate a random tour_vehicle and insert it into the DB."""
    clear_tour_vehicle()
    used = set()

    for i in range(10):
        vehicle_id = fake.random_int(min=1, max=10)
        tour_id = fake.random_int(min=1, max=10)

        while (tour_id, vehicle_id) in used:
            vehicle_id = fake.random_int(min=1, max=10)
            tour_id = fake.random_int(min=1, max=10)
        used.add((tour_id, vehicle_id))

        sql = """
        INSERT INTO tour_vehicle (tour_id, vehicle_id)
        VALUES (%s, %s)
        """

        conn.execute(sql, (tour_id, vehicle_id))

@connect_db
def clear_stop(conn):
    """Delete all stops from the DB."""
    sql = "TRUNCATE TABLE stop RESTART IDENTITY CASCADE"
    conn.execute(sql)

@connect_db
def fill_stop(conn):
    """Insert a start stop, random customer stops and an end stop for each tour."""
    clear_stop()

    depot_id = conn.execute("SELECT id FROM location WHERE is_depot").fetchone()["id"]

    TOUR_COUNT = [20, 100, 400]
    tour_id = 1

    for tour in TOUR_COUNT:
        conn.execute(
            "INSERT INTO stop (tour_id, location_id, special_type) VALUES (%s, %s, 'start')",
            (tour_id, depot_id),
        )

        for i in range(tour):
            location_id = fake.random_int(min=depot_id + 1, max=5000)
            conn.execute(
                "INSERT INTO stop (tour_id, location_id) VALUES (%s, %s)",
                (tour_id, location_id),
            )

        conn.execute(
            "INSERT INTO stop (tour_id, location_id, special_type) VALUES (%s, %s, 'end')",
            (tour_id, depot_id),
        )
        tour_id += 1

@connect_db
def select_clients(conn):
    """Select all clients from the DB."""
    sql = "SELECT * FROM client LIMIT 10"
    cur = conn.execute(sql)
    return cur.fetchall()

@connect_db
def select_vehicles(conn):
    """Select all vehicles from the DB."""
    sql = "SELECT * FROM vehicle"
    cur = conn.execute(sql)
    return cur.fetchall()

@connect_db
def select_crew_members(conn):
    """Select all crew member from the DB."""
    sql = "SELECT * FROM crew_member"
    cur = conn.execute(sql)
    return cur.fetchall()

@connect_db
def select_accounts(conn):
    """Select all accounts from the DB."""
    sql = "SELECT * FROM account"
    cur = conn.execute(sql)
    return cur.fetchall()

if __name__ == "__main__":
    print("Crew members and accounts have been generated and inserted into the database.")
    fill_crew_members_and_account()
    print("Vehicles have been generated and inserted into the database.")
    fill_vehicle()
    print("Clients have been generated and inserted into the database.")
    fill_client()

    print("Addresses have been loaded from the GeoJSON file.")
    insert_location()

    print("Tours have been generated and inserted into the database.")
    fill_tour()

    print("Tour crew assignments have been generated and inserted into the database.")
    fill_tour_crew()

    print("Tour vehicle assignments have been generated and inserted into the database.")
    fill_tour_vehicle()

    print("Stops have been generated and inserted into the database.")
    fill_stop()

    print("Cargo has been generated and inserted into the database.")
    fill_cargo()
