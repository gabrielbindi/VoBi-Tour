-- Rules: nearest segment (KNN, 5 candidates, real distance in metres),
--        never motorway / motorway_link, max. 100 m (else all snap fields NULL).
-- The pin (location.geom) is never changed.
-- Run after every OSM import:
-- docker compose exec db psql -U vobitour -d vobitour -f /db/osm/snap_locations.sql

WITH nearest_segments AS (
    SELECT DISTINCT ON (l.id)
            l.id, w.osm_id, w.source_osm, w.target_osm, w.the_geom,
            round(ST_Distance(l.geom::geography, w.the_geom::geography)::numeric, 2) AS distance_m
        FROM location l
        CROSS JOIN LATERAL (
            SELECT w.osm_id, w.source_osm, w.target_osm, w.the_geom
            FROM osm.ways w
            JOIN osm.configuration c ON w.tag_id = c.tag_id
            WHERE c.tag_value NOT IN ('motorway', 'motorway_link')
            ORDER BY w.the_geom <-> l.geom
            LIMIT 5
        ) w
)
SELECT id, osm_id,
       CASE WHEN distance_m <= 100 THEN distance_m ELSE NULL END AS distance_m
FROM nearest_segments
LIMIT 5;
