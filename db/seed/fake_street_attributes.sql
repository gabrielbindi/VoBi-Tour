BEGIN

TRUNCATE street_atrribute

INSERT INTO street_atrribute(osm_way_id, from_node_osm_id, to_node_osm_id)
SELECT osm_id, source_osm, target_osm
FROM osm.ways




COMMIT;
