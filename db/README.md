## Database Setup (Docker)

We use Docker so that everyone has the same PostgreSQL, PostGIS and pgRouting versions without installing anything locally. The repository stays small because the database itself is not committed.

### Start the database

```bash
cp .env.example .env          # then set a password in .env
docker compose up -d
docker compose ps             # status should be "healthy"
docker compose exec db psql -U vobitour -d vobitour
```

**What the commands do**

1. `cp .env.example .env`  
   Copies the example environment file.  
   → Edit `.env` and set a real value for `POSTGRES_PASSWORD`.

2. `docker compose up -d`  
   Starts the PostgreSQL container (with PostGIS + pgRouting) in the background.  
   Image, volume, port and credentials come from `docker-compose.yml` and `.env`.

3. `docker compose ps`  
   Shows the status of the containers.  
   The `db` container should show `healthy` before you continue.

4. `docker compose exec db psql -U vobitour -d vobitour`  
   Opens an interactive `psql` session inside the running container  
   (user: `vobitour`, database: `vobitour`).

### Other useful commands

- `docker compose down` – stop the database (data is kept)
- `docker compose down -v` – stop the database **and delete all data** (empty database again)

> If `docker compose up` says port 5432 is already in use, a local PostgreSQL is running.  
> Set `POSTGRES_PORT=5433` in `.env` and try again.

---

## Using psql

Once you are in the `psql` prompt (`vobitour=#`):

| Command                          | Description                              |
|----------------------------------|------------------------------------------|
| `\l`                             | List all databases                       |
| `\dt`                            | List all tables                          |
| `\d tablename`                   | Show structure of a table                |
| `\dx`                            | List installed extensions                |
| `\q`                             | Quit psql                                |
| `SELECT version();`              | PostgreSQL version                       |
| `SELECT PostGIS_Version();`      | PostGIS version                          |
| `SELECT pgr_version();`          | pgRouting version                        |

Extensions are created by the migrations. You normally do **not** need to run these by hand:

```sql
CREATE EXTENSION postgis;
CREATE EXTENSION pgrouting;
```

**Useful `psql` options**

| Option          | Description                                                                 |
|-----------------|-----------------------------------------------------------------------------|
| `-c "..."`      | Execute the given SQL command and exit (non-interactive)                    |
| `-t`            | Tuples only – output only the data, no column headers or footer             |
| `-A`            | Unaligned output – no formatting (no `|` separators or extra spaces)        |
| `-f file.sql`   | Execute the SQL commands from the given file                                |
| `-1`            | Run everything in a single transaction (`BEGIN` … `COMMIT`)                 |

---

## PostGIS geometry types used

| Type | Meaning | Used in |
|------|---------|---------|
| `geometry(Point, 4326)` | A single point (e.g. stop location, depot, zone entry) | `location.geom`, `zone.entry_point` |
| `geometry(LineString, 4326)` | A line made of connected points (the calculated route) | `route.geom` |
| `geometry(Polygon, 4326)` | A closed area (zone boundary) | `zone.area` |

**SRID 4326** = WGS 84 (standard GPS coordinates: longitude/latitude).

### Documentation

- PostGIS geometry types:  
  https://postgis.net/docs/using_postgis_dbmanagement.html#RefObject

- `geometry` type reference:  
  https://postgis.net/docs/geometry.html

- Spatial reference systems (SRIDs):  
  https://postgis.net/docs/using_postgis_dbmanagement.html#spatial_ref_sys

---

## Running migrations

From the repository root:

```bash
./db/migrate.sh
```

Applied migrations are recorded in the `schema_migrations` table.  
Running the script twice does nothing.

### Migration files

| File | Tables / Content |
|------|------------------|
| `001_extensions.sql` | `postgis`, `pgrouting` |
| `002_master_data.sql` | `crew_member`, `account`, `vehicle`, `client`, `location`, `cargo` |
| `003_tour.sql` | `tour`, `tour_crew`, `tour_vehicle`, `break`, `zone` |
| `004_stop.sql` | `stop`, `stop_crew`, `problem`, `photo`, `delivery_note`, `change_log` |
| `005_routing.sql` | `route`, `route_warning`, `street_attribute`, `street_override` |
| `006_indexes.sql` | GiST indexes, foreign-key indexes, OSM ID index |
| `007_osm_schema.sql` | empty schema `osm` (filled by `db/osm/import.sh`) |
| `008_snapping.sql` | function `snap_point()`, trigger `trg_location_snap` (see [Location snapping](#location-snapping)) |

### Rules

- Never edit a migration that has already been applied.
- *Exception during development (until the first release):* small schema changes may be made directly in an existing migration. Everybody must then reset the database (`docker compose down -v`, `docker compose up -d`, `./db/osm/setup.sh`), because `migrate.sh` does not re-run an already applied file.
- Every change must be a new numbered file (`007_….sql`, `008_….sql`, …).
- Do not put empty files into `db/migrations/`.
- Constraint indexes (e.g. “exactly one start stop per tour”) belong next to their table.  
  Performance indexes (GiST, foreign keys, OSM lookups) belong in `006_indexes.sql`.

### Creating a new migration

1. Take the next free number (e.g. `007_add_capacity.sql`).
2. Write the SQL.
3. Run `./db/migrate.sh`.
4. Regenerate `schema.sql` (see below) and commit both files.

---

## schema.sql

`db/schema.sql` is a read-only dump of the current schema.  
It is **never** applied – it exists only so you can look at the full schema without a running database.

Generate it after a successful migration run:

```bash
docker compose exec db pg_dump -U vobitour -d vobitour --schema-only --no-owner --no-privileges > db/schema.sql
```

---

## Indexes (`006_indexes.sql`)

This migration adds performance indexes.  
They make queries faster but do **not** enforce any rules  
(constraint indexes such as “exactly one start stop per tour” are created together with their tables in `004`/`005`).

### GiST indexes on all geometry columns

- `location.geom`
- `zone.area`
- `zone.entry_point`
- `route.geom`

A normal B-tree index can only sort and compare values.  
Spatial queries such as “which stops are inside this zone?” (`ST_Within`) or “what is nearby?” are only fast when a GiST index exists.

### Foreign-key indexes

PostgreSQL does **not** automatically create an index for a foreign key (`REFERENCES`).  
Without an index, a query like “all stops of tour 5” has to scan the whole `stop` table.  
With many tours and up to 400 stops per tour this becomes slow.  
Therefore an index is created on every foreign-key column.

**Official documentation**

- [PostgreSQL: Indexes on Foreign Keys](https://www.postgresql.org/docs/current/ddl-constraints.html#DDL-CONSTRAINTS-FK)  
  > “PostgreSQL does not automatically create an index on the referencing columns of a foreign key constraint. […] It is usually a good idea to index the referencing columns […]”

- [PostgreSQL: CREATE INDEX](https://www.postgresql.org/docs/current/sql-createindex.html)

### OSM IDs

```sql
CREATE INDEX idx_location_osm_section
    ON location (way_osm_id, from_node_osm_id, to_node_osm_id);
```

Used to look up addresses by their street segment after an OSM import.

### What is intentionally not indexed again

PostgreSQL already creates an index for `PRIMARY KEY` and `UNIQUE` constraints.  
These columns are therefore skipped:

- `account.crew_id` (UNIQUE)
- `tour_crew (tour_id, crew_id)` (UNIQUE)
- `street_attribute.osm_way_id` (part of PRIMARY KEY)
- `street_override.osm_way_id` (part of UNIQUE)

### Naming

All indexes follow the pattern:

```text
idx_<table>_<column>
```

---

## OSM import and fresh setup

The road network comes from OpenStreetMap. The scripts are in `db/osm/` and run in the `osm-tools` container (`osmium`, `osm2pgrouting`, `psql`). The seed runs in the `seed` container (Python). Both services have the profile `tools`, so `docker compose up` does not start or build them.

On the host you only need Docker (with Compose v2) and bash. `psql` and Python are not needed on the host.

### Fresh database (everything from zero)

```bash
./db/osm/setup.sh
```

`setup.sh` runs these steps in this order and stops at the first error (`set -e`):

| Step | Script | What it does |
|------|--------|--------------|
| 0 | `docker compose --profile tools build` | builds the `osm-tools` and `seed` images (uses the cache if nothing changed) |
| 1 | `db/migrate.sh` | waits until the database is healthy, applies all migrations |
| 2 | check | aborts if the database already contains tours (`setup.sh` is only for an empty database, otherwise the seed would create everything twice) |
| 3 | `db/osm/start.sh` | download (`download.sh`), import + snapping (`import.sh`), address extract (`extract_addresses.sh`) |
| 4 | `docker compose run --rm seed python generate_seed.py` | test data in the `seed` container; every inserted location is snapped by the trigger |

The order matters: the seed needs `addresses.geojson` from step 3, and the snapping trigger needs `osm.ways` from step 3.

### Update the road network only

```bash
cd db/osm
./start.sh
```

Downloads and imports OSM again (`osm2pgrouting --clean` replaces the whole `osm` schema) and then re-snaps **all** locations (`snap_locations.sql`). Existing data (tours, stops, …) is kept.

### After a change to a Dockerfile

Docker does not notice a changed Dockerfile (`db/osm/Dockerfile`, `db/seed/Dockerfile`) if an old image exists. `setup.sh` rebuilds both images at the start. Without `setup.sh`, rebuild once:

```bash
docker compose --profile tools build
```

`docker compose up -d --build` does **not** rebuild them, because of the profile `tools`.

### Bounding box

The area is defined once in `.env` (`BBOX=minlon,minlat,maxlon,maxlat`) and used by `download.sh` and by the seed (addresses outside the box are skipped).

---

## Location snapping

A location has two different positions:

| What | Columns | Set by |
|------|---------|--------|
| **Pin** – where the address is on the map | `location.geom` | geocoding / the driver (moving the pin). **Never changed by snapping.** |
| **Stop point** – where the vehicle stops on the road | `way_osm_id`, `from_node_osm_id`, `to_node_osm_id`, `edge_fraction`, `side` | snapping (automatic) |

The stop point is stored as a reference to an OSM way section (way + start node + end node), not as a geometry. Internal pgRouting ids (`gid`) change with every import, OSM ids do not. At routing time the `gid` is looked up via the three OSM ids.

`stop.side` is an optional driver override (`NULL` = use `location.side`). Routing uses `COALESCE(stop.side, location.side)`.

### Rule

1. Take the 5 nearest segments of `osm.ways` (KNN `<->`, uses the GiST index, distance in degrees).
2. Never `motorway` / `motorway_link`.
3. Of these 5, take the nearest one in **metres** (`ST_Distance(::geography)`); on equal distance the smallest `osm_id`, then `source_osm` (reproducible result).
4. More than 100 m away → all five snap fields `NULL` (no stop point).
5. `edge_fraction` = position on the segment (`ST_LineLocatePoint`, 0 = source, 1 = target).
6. `side` = 2D cross product of the segment direction (source → target) and the vector to the pin: `> 0` = `left`, otherwise `right` (pin exactly on the line = `right`, same convention as pgRouting).

The CHECK `chk_location_osm_all_or_none` guarantees: all five snap fields are set, or none.

### Where it is implemented

| Part | File | When |
|------|------|------|
| `snap_point(geom)` | `db/migrations/008_snapping.sql` | the rule itself, in one place |
| trigger `trg_location_snap` | `db/migrations/008_snapping.sql` | `BEFORE INSERT OR UPDATE OF geom ON location` – new location or moved pin |
| `snap_locations.sql` | `db/osm/snap_locations.sql` | end of `import.sh` – re-snaps all locations after a new road network |

The trigger only fires when `geom` changes. Updating only the snap fields does not re-snap (used by the tests for the CHECK constraint).

### Checks

```sql
-- distribution (expected: ~50/50 left/right, very few NULL)
SELECT side, count(*) FROM location GROUP BY side;

-- stored values = current rule (expected: 0)
SELECT count(*)
FROM location l
CROSS JOIN LATERAL snap_point(l.geom) s
WHERE (l.way_osm_id, l.from_node_osm_id, l.to_node_osm_id, l.edge_fraction, l.side)
      IS DISTINCT FROM
      (s.way_osm_id, s.from_node_osm_id, s.to_node_osm_id, s.edge_fraction, s.side);

-- locations without a stop point (no segment within 100 m)
SELECT id, label FROM location WHERE way_osm_id IS NULL;
```

### Validation and known limits

- `edge_fraction` and `side` were compared with pgRouting's own `pgr_findCloseEdges`. They match, except for pins **beyond the end** of a segment (fraction 0 or 1 with distance > 0): pgRouting always returns `l` there (its rule is "inside a right-side buffer with flat ends, else `l`"). For these pins the stop point is the node itself, so the side has no effect on routing.
- Snapping uses the nearest segment, not the street name of the address. A segment with another name (yard access road, dead end) can be correct. This affects about 42 % of the addresses (mostly unnamed driveways). Most of them are correct, so no warning is shown. A warning for stops only reachable via private ways is planned with #28.
- Tunnels are not filtered yet (planned via the street-attribute parser, #28).

**Documentation**

- [PostGIS `<->` (KNN)](https://postgis.net/docs/geometry_distance_knn.html)
- [PostGIS `ST_LineLocatePoint`](https://postgis.net/docs/ST_LineLocatePoint.html)
- [pgRouting `pgr_findCloseEdges`](https://docs.pgrouting.org/latest/en/pgr_findCloseEdges.html)
- [PostgreSQL triggers in PL/pgSQL](https://www.postgresql.org/docs/17/plpgsql-trigger.html)
