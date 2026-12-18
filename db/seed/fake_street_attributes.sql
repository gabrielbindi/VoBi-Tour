BEGIN;

TRUNCATE street_attribute;

INSERT INTO street_attribute(osm_way_id, from_node_osm_id, to_node_osm_id)
SELECT osm_id, source_osm, target_osm
FROM osm.ways;

UPDATE street_attribute SET max_height = 3.8 WHERE osm_way_id % 50 = 0;
UPDATE street_attribute SET max_width = 2.55 WHERE osm_way_id % 50 = 1;
UPDATE street_attribute SET access = 'private' WHERE osm_way_id % 50 = 2;
UPDATE street_attribute SET passes_under = true WHERE osm_way_id % 50 = 3;

UPDATE street_attribute
SET max_weight = NULL
max_height = NULL
access = NULL
WHERE osm_way_id (SELECT osm_way_id FROM location WHERE is_depot);

UPDATE vehicle SET height = 3.8, width = 2.55, weight = 18;
DELETE FROM tour_vehicle WHERE id = 1;
INSERT INTO tour_vehicle(tour_id, vehicle_id) VALUES (1, 1);

COMMIT;
