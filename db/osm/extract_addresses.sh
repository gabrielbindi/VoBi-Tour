#!/usr/bin/env bash
set -e

INPUT_PBF="${1:-data/goesting.osm.pbf}"
FILTERED_PBF="data/addresses.osm.pbf"
GEOJSON="data/addresses.geojson"

if [ ! -f "$INPUT_PBF" ]; then
    echo "File not found: $INPUT_PBF (run ./download.sh first)" >&2
    exit 1
fi

# Inside the container: $1 = input file, $2 = filtered file, $3 = geojson
docker compose run --rm osm-tools bash -c '
    echo "Filtering objects with a house number ..."
    osmium tags-filter --overwrite -o "$2" "$1" addr:housenumber

    echo "Exporting to GeoJSON ..."
    osmium export --overwrite --add-unique-id=type_id -o "$3" "$2"
' _ "$INPUT_PBF" "$FILTERED_PBF" "$GEOJSON"

echo "Done:"
ls -lh "$FILTERED_PBF" "$GEOJSON"
