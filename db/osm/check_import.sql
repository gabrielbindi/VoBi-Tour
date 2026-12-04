-- docker compose exec db sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -f /db/osm/check_import.sql'

\echo '1. Tables created by osm2pgrouting (expected: configuration, ways, ways_vertices_pgr, pointsofinterest)'
SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'osm'
ORDER BY table_name;

\echo '2. Number of edges (ways) and nodes (ways_vertices_pgr)'
SELECT (SELECT count(*) FROM osm.ways)              AS edges,
       (SELECT count(*) FROM osm.ways_vertices_pgr) AS vertices;

\echo '3. Travel time and speed columns exist and are filled'
-- count(column) counts only rows where the column is not NULL
SELECT count(*)                  AS edges,
       count(cost_s)             AS with_cost_s,
       count(reverse_cost_s)     AS with_reverse_cost_s,
       count(maxspeed_forward)   AS with_maxspeed_forward,
       count(maxspeed_backward)  AS with_maxspeed_backward
FROM osm.ways;

\echo '4. Road types (service = driveways must be in the list)'
SELECT c.tag_value AS road_type, count(*) AS edges
FROM osm.ways w
JOIN osm.configuration c ON c.tag_id = w.tag_id
GROUP BY c.tag_value
ORDER BY edges DESC;

\echo '5. Our own tables in public are still there'
SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'public' AND table_type = 'BASE TABLE'
ORDER BY table_name;

\echo '6. Sample rows'
SELECT gid, osm_id, name, length_m, cost_s, reverse_cost_s,
       maxspeed_forward, maxspeed_backward
FROM osm.ways
ORDER BY gid
LIMIT 5;
