#!/bin/bash
set -e

docker compose run --rm osm-tools bash -c '
set -e
mkdir -p data

AUSTRIA="data/austria-latest.osm.pbf"

if [ -f "$AUSTRIA" ]; then
    echo "File already in directory"
else
    echo "Austria-map getting downloaded"
    curl -L --fail -o "$AUSTRIA" \
        https://download.geofabrik.de/europe/austria-latest.osm.pbf
fi

osmium extract \
    --bbox 15.31666,47.08,15.45141,47.13223 \
    --strategy complete_ways \
    --overwrite \
    -o data/goesting.osm.pbf \
    "$AUSTRIA"


echo "Converting to XML"

osmium cat --overwrite -o data/goesting.osm data/goesting.osm.pbf
'

