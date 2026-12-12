#!/usr/bin/env bash
set -e
cd "$(dirname "$0")"

./migrate.sh
(cd osm && ./start.sh)
(cd seed && .venv/bin/python generate_seed.py)

echo "Snapping seeded locations ..."
docker compose exec -T db sh -c \
  'psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" -f /db/osm/snap_locations.sql'