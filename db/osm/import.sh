#!/usr/bin/env bash

set -e

# First argument of the script, or this default if none is given.
# So "./import.sh data/other.osm" imports another file.
OSM_FILE="${1:-data/goesting.osm}"
CONFIG="vobi_mapconfig.xml"
SCHEMA="osm"

if [ ! -f "$OSM_FILE" ]; then
    echo "File not found: $OSM_FILE (run ./download.sh first)" >&2
    exit 1
fi
if [ ! -f "$CONFIG" ]; then
    echo "Config not found: $CONFIG" >&2
    exit 1
fi

echo "Importing $OSM_FILE into schema $SCHEMA ..."
osm2pgrouting \
    --file     "$OSM_FILE" \
    --conf     "$CONFIG" \
    --schema   "$SCHEMA" \
    --dbname   "$POSTGRES_DB" \
    --username "$POSTGRES_USER" \
    --password "$POSTGRES_PASSWORD" \
    --host     "$PGHOST" \
    --port     "$PGPORT" \
    --clean

echo "Snapping locations to the road network ..."
PGPASSWORD="$POSTGRES_PASSWORD" psql \
    -v ON_ERROR_STOP=1 \
    --host     "$PGHOST" \
    --port     "$PGPORT" \
    --username "$POSTGRES_USER" \
    --dbname   "$POSTGRES_DB" \
    --file     snap_locations.sql

echo "Done. Check with: \\dt $SCHEMA.*"
