#!/usr/bin/env bash

echo "Starting download"
./download.sh

echo "Starting osm2pgrouting"
# ./import.sh [file.osm]
docker compose run --rm osm-tools ./import.sh

echo "Staring to get all addresses"
./extract_addresses.sh
