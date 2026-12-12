#!/usr/bin/env bash
set -e

echo "Starting download"
./download.sh

echo "Starting osm2pgrouting"
# ./import.sh [file.osm]
docker compose run --rm osm-tools ./import.sh

echo "Starting to get all addresses"
./extract_addresses.sh
