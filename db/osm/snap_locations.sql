-- Re-snap all locations after an OSM import.
-- The rule itself lives in snap_point() (db/migrations/008_snapping.sql).
UPDATE location
SET (way_osm_id, from_node_osm_id, to_node_osm_id, edge_fraction, side) =
    (SELECT * FROM snap_point(geom));