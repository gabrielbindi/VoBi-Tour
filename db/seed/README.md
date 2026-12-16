# Seed: test data for the database

`generate_seed.py` fills the PostgreSQL database with fake test data. It is used to
test the migrations (#21) and the automatic database tests (#30) without having to
enter data by hand.

> **Warning:** this is a development seed. Every run deletes all rows in the seed
> tables (`TRUNCATE ... CASCADE`) and creates them again. Do not run it on a database
> that contains data you want to keep.

## Requirements

1. The database container is running and the migrations are applied
   (`docker compose up -d db`, then `db/migrate.sh`).
2. The address file exists: `db/osm/data/addresses.geojson`.
   It is created by `db/osm/start.sh` (download, import, address extraction).
3. The `.env` file in the project root has the database settings
   (`POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD`, `BBOX`).
   In the container `POSTGRES_HOST=db` and `POSTGRES_PORT=5432` are set by
   `docker-compose.yml`, so the values for the host in `.env` are not used.

Python and the packages are not needed on the host. They are installed in the `seed`
image (`db/seed/Dockerfile`, packages from `requirements.txt`).

## Run

Normally the seed runs as the last step of `db/osm/setup.sh`. To run it alone
(from the project root):

```bash
docker compose --profile tools build seed     # only after a change to requirements.txt or the Dockerfile
docker compose run --rm seed python generate_seed.py
```

The container works in `/seed` (`./db/seed`) and sees the address file at
`/osm/data` (`./db/osm/data`, read-only). So the relative path in the script
(`../osm/data/addresses.geojson`) still works.

## What is inserted

| Table          | Rows                  | How the data is made                                              |
|----------------|-----------------------|-------------------------------------------------------------------|
| `crew_member`  | 10                    | Faker (`de_AT`): first name, last name, phone, 6-digit service number |
| `account`      | 10                    | one per crew member, role `driver`, username `firstname.lastname` |
| `vehicle`      | 10                    | Faker: random plate, height, width, weight                        |
| `client`       | 100                   | Faker: name and phone                                             |
| `location`     | about 13,300          | real addresses from OSM (see below)                               |
| `location`     | 1 depot               | the first location, marked with `is_depot = true`                 |
| `tour`         | 10                    | name `Tour 1` ... `Tour 10`, random date, status and cargo type   |
| `cargo`        | 10                    | random client, location, cargo type and volume                    |
| `tour_crew`    | 10                    | random crew member per tour, each pair only once                  |
| `tour_vehicle` | 10                    | random vehicle per tour, each pair only once                      |
| `stop`         | 526                   | tours 1, 2 and 3 get stops (see below), tours 4 to 10 get none    |

The accounts use the placeholder `hashed_password`, so you cannot log in with them.

## How it works

### Repeatable values

At the top of the script `Faker.seed(42)` fixes the random generator. Every run produces
the same names, phone numbers and random numbers, as long as the order of the Faker calls
does not change. The only exception is the tour date, which depends on the current year.

### Order and clearing

The tables are filled in this order, because of the foreign keys:

```
crew_member + account -> vehicle -> client -> location -> tour
-> cargo -> tour_crew -> tour_vehicle -> stop
```

Each `fill_...` function first clears its table with
`TRUNCATE TABLE ... RESTART IDENTITY CASCADE` and then inserts the rows one by one.
`RESTART IDENTITY` makes the ids start at 1 again. `CASCADE` also clears every table
that points to the cleared one (for example clearing `location` also clears `stop`).

### Database connection

The decorator `@connect_db` opens a connection and gives it to the function as the first
argument. The connection commits when the function ends without an error and rolls back
when an exception happens. Rows come back as dictionaries (`row_factory=dict_row`).
All SQL uses `%s` placeholders, so psycopg inserts the values safely.

### Locations

1. The script reads `addresses.geojson` (created by `osmium export`).
2. A feature is only used if it has a street, house number, postal code and city.
   Everything else is skipped (this is what the "Skipping address ..." lines are).
3. The same address is only kept once.
4. Buildings come as polygons. PostGIS turns them into one point with
   `ST_Centroid(ST_GeomFromGeoJSON(...))`, because `location.geom` is a point.
5. The `label` is the OSM name of the place, or `street house_number` if there is none.
6. The first location becomes the depot (`is_depot = true`, label `Depot`).
7. The snap fields (`way_osm_id`, `from_node_osm_id`, `to_node_osm_id`, `edge_fraction`)
   stay empty. They are filled later when stops are snapped to the road network (#29).

### Stops

Tours 1, 2 and 3 get 20, 100 and 400 customer stops. Each of these tours has:

- one `start` stop at the depot,
- the customer stops at random locations (location id from 2 to 5000, so the depot is
  never used as a customer; the same location can appear more than once in a tour),
- one `end` stop at the depot.

That gives 22, 102 and 402 rows. The database allows only one `start` and one `end` per
tour (partial unique indexes), so the seed inserts these two stops directly with the
right `special_type`.

## Check the result

```bash
docker compose exec db sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "
SELECT t.name,
       count(*) FILTER (WHERE s.special_type IS NULL)       AS customer_stops,
       count(*) FILTER (WHERE s.special_type = '"'"'start'"'"') AS starts,
       count(*) FILTER (WHERE s.special_type = '"'"'end'"'"')   AS ends
FROM tour t JOIN stop s ON s.tour_id = t.id
GROUP BY t.id, t.name ORDER BY t.id"'
```

Expected: three rows with 20, 100 and 400 customer stops, and `starts = 1` and `ends = 1`
in each row.

## Known limits

- The seed deletes all seed tables on every run (see the warning at the top).
- Vehicles are random (whole-number sizes), there is no fixed "high vehicle" for height tests.
- `cargo` is not linked to the stops of a tour; the stop locations are chosen separately.
- Accounts have no usable password.