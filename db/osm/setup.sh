#!/usr/bin/env bash
set -e

TOURS=$(docker compose exec -T db sh -c \
  'psql -tA -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT count(*) FROM tour"')
if [ "$TOURS" != "0" ]; then
    echo "Database is not empty ($TOURS tours). setup.sh is only for a fresh database." >&2
    exit 1
fi

cd "$(dirname "$0")"

../migrate.sh
./start.sh
(cd ../seed && .venv/bin/python generate_seed.py)

echo "Snapping seeded locations ..."
docker compose exec -T db sh -c \
  'psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" -f /db/osm/snap_locations.sql'