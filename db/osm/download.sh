#!/bin/bash

set -e

docker compose run --rm osm-tools bash -c '
mkdir -p data

if [ -f "data/austria-lastest.osm.pbf" ]; then
        echo "File already in directory"
    else
        echo "Austria-map getting installed"
        curl -L --fail -o data/austria-lastest.som.pbf \
        https://download.geofabrik.de/europe/austria-latest.osm.pbf
    fi
done

osmium extract \
  --bbox 15.31666,15.31666,15.45141,47.13223 \
  --strategy complete_ways \
  -o data/gösting.osm.pbf \
  data/austria-latest.osm.pbf

osmium cat -o data/gösting.osm data/gösting.osm.pbf
'

