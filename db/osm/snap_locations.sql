-- Rules: nearest segment (KNN, 5 candidates, real distance in metres),
--        never motorway / motorway_link, max. 100 m (else all snap fields NULL).
-- The pin (location.geom) is never changed.
-- Run after every OSM import:
-- docker compose exec db psql -U vobitour -d vobitour -f /db/osm/snap_locations.sql

WITH nearest_segments AS (
    SELECT DISTINCT ON (l.id)
        l.geom, l.id, w.osm_id, w.source_osm, w.target_osm, w.the_geom,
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
    ORDER BY l.id, distance_m
),
with_fraction AS (
    SELECT *, ST_LineLocatePoint(the_geom, geom) AS edge_fraction
    FROM nearest_segments
),
with_points AS (
    SELECT *,
            ST_LineInterpolatePoint(the_geom, GREATEST(edge_fraction - 0.0001, 0)) AS p1,
            ST_LineInterpolatePoint(the_geom, LEAST(edge_fraction + 0.0001, 1)) AS p2
    FROM with_fraction
),
with_cross AS (
    SELECT *,
            (ST_X(p2) - ST_X(p1)) * (ST_Y(geom) - ST_Y(p1)) - (ST_Y(p2) - ST_Y(p1)) * (ST_X(geom) - ST_X(p1)) AS cross_product
    FROM with_points
),
snapped AS (
    SELECT id,
            CASE WHEN distance_m <= 100 THEN osm_id     END AS way_osm_id,
            CASE WHEN distance_m <= 100 THEN source_osm END AS from_node_osm_id,
            CASE WHEN distance_m <= 100 THEN target_osm END AS to_node_osm_id,
            CASE WHEN distance_m <= 100 THEN edge_fraction END AS edge_fraction,
            CASE WHEN distance_m <= 100 AND cross_product > 0 THEN 'left'
                WHEN distance_m <= 100 THEN 'right'
                END AS side,
            distance_m
    FROM with_cross
)
UPDATE location l
SET way_osm_id       = s.way_osm_id,
    from_node_osm_id = s.from_node_osm_id,
    to_node_osm_id   = s.to_node_osm_id,
    edge_fraction    = s.edge_fraction,
    side             = s.side
FROM snapped s
WHERE l.id = s.id;
