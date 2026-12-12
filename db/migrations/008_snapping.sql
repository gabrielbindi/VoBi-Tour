-- Snapping rule in ONE place: nearest segment (no motorway), max. 100 m,
-- side by cross product. Used by the trigger and by db/osm/snap_locations.sql.

CREATE OR REPLACE FUNCTION snap_point(
    p_geom               geometry,
    OUT way_osm_id       bigint,
    OUT from_node_osm_id bigint,
    OUT to_node_osm_id   bigint,
    OUT edge_fraction    double precision,
    OUT side             text)
LANGUAGE plpgsql STABLE
AS $$
DECLARE
    v_line  geometry;
    v_dist  double precision;
    v_p1    geometry;
    v_p2    geometry;
    v_cross double precision;
BEGIN
    -- no road network imported yet -> leave everything NULL
    IF p_geom IS NULL OR to_regclass('osm.ways') IS NULL THEN
        RETURN;
    END IF;

    -- find nearest segment (KNN, 5 candidates, real distance in metres),
    SELECT w.osm_id, w.source_osm, w.target_osm, w.the_geom,
        ST_Distance(p_geom::geography, w.the_geom::geography) AS distance_m
    INTO way_osm_id, from_node_osm_id, to_node_osm_id, v_line, v_dist
    FROM (
        SELECT w.osm_id, w.source_osm, w.target_osm, w.the_geom
        FROM osm.ways w
        JOIN osm.configuration c ON w.tag_id = c.tag_id
        WHERE c.tag_value NOT IN ('motorway', 'motorway_link')
        ORDER BY w.the_geom <-> p_geom
        LIMIT 5
    ) w
    ORDER BY distance_m, w.osm_id, w.source_osm
    LIMIT 1;

    -- if no segment found or too far away -> leave everything NULL
    IF v_dist IS NULL OR v_dist > 100 THEN
        way_osm_id       := NULL;
        from_node_osm_id := NULL;
        to_node_osm_id   := NULL;
        edge_fraction    := NULL;
        side             := NULL;
        RETURN;
    END IF;

    edge_fraction := ST_LineLocatePoint(v_line, p_geom);
    v_p1 := ST_LineInterpolatePoint(v_line, GREATEST(edge_fraction - 0.0001, 0));
    v_p2 := ST_LineInterpolatePoint(v_line, LEAST(edge_fraction + 0.0001, 1));
    v_cross := (ST_X(v_p2) - ST_X(v_p1)) * (ST_Y(p_geom) - ST_Y(v_p1)) - (ST_Y(v_p2) - ST_Y(v_p1)) * (ST_X(p_geom) - ST_X(v_p1));
    IF v_cross > 0 THEN
        side := 'left';
    ELSE
        side := 'right';
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION location_snap_trigger()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    SELECT * INTO NEW.way_osm_id, NEW.from_node_osm_id, NEW.to_node_osm_id,
                  NEW.edge_fraction, NEW.side
    FROM snap_point(NEW.geom);
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_location_snap
BEFORE INSERT OR UPDATE OF geom ON location
FOR EACH ROW EXECUTE FUNCTION location_snap_trigger();