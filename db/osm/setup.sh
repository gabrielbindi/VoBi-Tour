#!/usr/bin/env bash
set -e

cd "$(dirname "$0")"
docker compose --profile tools build
../migrate.sh
TOURS=$(docker compose exec -T db sh -c \
  'psql -tA -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT count(*) FROM tour"')
if [ "$TOURS" != "0" ]; then
    echo "Database is not empty ($TOURS tours). setup.sh is only for a fresh database." >&2
    exit 1
fi

./start.sh
docker compose run --rm seed python generate_seed.py