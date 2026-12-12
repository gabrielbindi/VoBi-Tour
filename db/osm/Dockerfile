FROM debian:trixie-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
     osmium-tool osm2pgrouting postgresql-client curl ca-certificates \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /osm

