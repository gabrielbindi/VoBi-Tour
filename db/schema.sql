--
-- PostgreSQL database dump
--

-- Dumped from database version 17.5 (Debian 17.5-1.pgdg110+1)
-- Dumped by pg_dump version 17.5 (Debian 17.5-1.pgdg110+1)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: osm; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA osm;


--
-- Name: postgis; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS postgis WITH SCHEMA public;


--
-- Name: EXTENSION postgis; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION postgis IS 'PostGIS geometry and geography spatial types and functions';


--
-- Name: pgrouting; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS pgrouting WITH SCHEMA public;


--
-- Name: EXTENSION pgrouting; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION pgrouting IS 'pgRouting Extension';


--
-- Name: cargo_type; Type: DOMAIN; Schema: public; Owner: -
--

CREATE DOMAIN public.cargo_type AS text
	CONSTRAINT cargo_type_check CHECK ((VALUE = ANY (ARRAY['paper'::text, 'residual_waste'::text, 'packaging'::text, 'parcel'::text, 'passenger'::text])));


--
-- Name: location_snap_trigger(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.location_snap_trigger() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    SELECT * INTO NEW.way_osm_id, NEW.from_node_osm_id, NEW.to_node_osm_id,
                  NEW.edge_fraction, NEW.side
    FROM snap_point(NEW.geom);
    RETURN NEW;
END;
$$;


--
-- Name: snap_point(public.geometry); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.snap_point(p_geom public.geometry, OUT way_osm_id bigint, OUT from_node_osm_id bigint, OUT to_node_osm_id bigint, OUT edge_fraction double precision, OUT side text) RETURNS record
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


--
-- Name: snap_warnings(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.snap_warnings() RETURNS TABLE(location_id integer, address text, segment_name text, warning text)
    LANGUAGE plpgsql STABLE
    AS $$
BEGIN
    IF to_regclass('osm.ways') IS NULL THEN
        RETURN;
    END IF;

    RETURN QUERY
    -- 2) no segment within 100 m
    SELECT l.id, l.label, NULL::text, 'no_segment_within_100m'::text
    FROM location l
    WHERE l.way_osm_id IS NULL

    UNION ALL

    -- 2) segment name differs from the address street
    SELECT l.id, l.label, w.name, 'name_mismatch'::text
    FROM location l
    JOIN osm.ways w ON w.osm_id = l.way_osm_id
                   AND w.source_osm = l.from_node_osm_id
                   AND w.target_osm = l.to_node_osm_id
    WHERE w.name IS DISTINCT FROM l.street

    ORDER BY 1;
END;
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: account; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.account (
    id integer NOT NULL,
    username text NOT NULL,
    password_hash text NOT NULL,
    role text NOT NULL,
    crew_id integer,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT account_role_check CHECK ((role = ANY (ARRAY['driver'::text, 'dispatcher'::text, 'admin'::text])))
);


--
-- Name: account_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.account ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.account_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: break; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.break (
    id integer NOT NULL,
    tour_id integer NOT NULL,
    crew_id integer NOT NULL,
    start timestamp with time zone NOT NULL,
    ended_at timestamp with time zone,
    CONSTRAINT chk_break_ended_after_start CHECK ((ended_at >= start))
);


--
-- Name: break_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.break ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.break_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: cargo; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.cargo (
    id integer NOT NULL,
    client_id integer NOT NULL,
    location_id integer NOT NULL,
    typ public.cargo_type NOT NULL,
    volume integer,
    CONSTRAINT cargo_volume_check CHECK ((volume > 0))
);


--
-- Name: cargo_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.cargo ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.cargo_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: change_log; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.change_log (
    id integer NOT NULL,
    account_id integer,
    table_name text NOT NULL,
    row_id integer NOT NULL,
    field text NOT NULL,
    old_value text,
    new_value text,
    changed_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: change_log_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.change_log ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.change_log_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: client; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.client (
    id integer NOT NULL,
    name text NOT NULL,
    phone text
);


--
-- Name: client_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.client ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.client_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: crew_member; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.crew_member (
    id integer NOT NULL,
    name text NOT NULL,
    last_name text NOT NULL,
    phone text,
    service_number text NOT NULL
);


--
-- Name: crew_member_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.crew_member ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.crew_member_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: delivery_note; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.delivery_note (
    id integer NOT NULL,
    stop_id integer NOT NULL,
    source_pdf text NOT NULL,
    date date,
    number text
);


--
-- Name: delivery_note_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.delivery_note ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.delivery_note_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: location; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.location (
    id integer NOT NULL,
    is_depot boolean DEFAULT false NOT NULL,
    note text,
    geom public.geometry(Point,4326) NOT NULL,
    street text NOT NULL,
    house_number text,
    zip text NOT NULL,
    city text NOT NULL,
    label text NOT NULL,
    parent_id integer,
    service integer,
    way_osm_id bigint,
    from_node_osm_id bigint,
    to_node_osm_id bigint,
    edge_fraction double precision,
    side text,
    CONSTRAINT chk_location_osm_all_or_none CHECK (((num_nulls(way_osm_id, from_node_osm_id, to_node_osm_id, edge_fraction, side) = 0) OR (num_nulls(way_osm_id, from_node_osm_id, to_node_osm_id, edge_fraction, side) = 5))),
    CONSTRAINT chk_location_parent_not_self CHECK ((parent_id <> id)),
    CONSTRAINT location_edge_fraction_check CHECK (((edge_fraction >= (0)::double precision) AND (edge_fraction <= (1)::double precision))),
    CONSTRAINT location_service_check CHECK ((service >= 0)),
    CONSTRAINT location_side_check CHECK ((side = ANY (ARRAY['left'::text, 'right'::text])))
);


--
-- Name: location_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.location ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.location_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: photo; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.photo (
    id integer NOT NULL,
    uuid uuid DEFAULT gen_random_uuid() NOT NULL,
    stop_id integer NOT NULL,
    problem_id integer,
    crew_id integer NOT NULL,
    data bytea NOT NULL,
    description text,
    is_location_info boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: photo_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.photo ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.photo_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: problem; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.problem (
    id integer NOT NULL,
    stop_id integer NOT NULL,
    reported_by integer NOT NULL,
    description text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    resolved_at timestamp with time zone,
    CONSTRAINT chk_problem_resolved_after_created CHECK ((resolved_at >= created_at))
);


--
-- Name: problem_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.problem ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.problem_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: route; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.route (
    id integer NOT NULL,
    tour_id integer NOT NULL,
    variant text NOT NULL,
    is_active boolean DEFAULT false NOT NULL,
    geom public.geometry(LineString,4326) NOT NULL,
    length numeric(10,1) NOT NULL,
    duration numeric(10,1) NOT NULL,
    calculated_at timestamp with time zone DEFAULT now() NOT NULL,
    break numeric(10,1) DEFAULT 0 NOT NULL,
    service numeric(10,1) DEFAULT 0 NOT NULL,
    CONSTRAINT route_break_check CHECK ((break >= (0)::numeric)),
    CONSTRAINT route_duration_check CHECK ((duration >= (0)::numeric)),
    CONSTRAINT route_length_check CHECK ((length >= (0)::numeric)),
    CONSTRAINT route_service_check CHECK ((service >= (0)::numeric)),
    CONSTRAINT route_variant_check CHECK ((variant = ANY (ARRAY['constrained'::text, 'unconstrained'::text])))
);


--
-- Name: route_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.route ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.route_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: route_warning; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.route_warning (
    id integer NOT NULL,
    route_id integer NOT NULL,
    osm_way_id bigint,
    from_node_osm_id bigint,
    to_node_osm_id bigint,
    kind text NOT NULL,
    severity text NOT NULL,
    message text NOT NULL,
    CONSTRAINT chk_route_warning_osm_all_or_none CHECK ((num_nulls(osm_way_id, from_node_osm_id, to_node_osm_id) = ANY (ARRAY[0, 3]))),
    CONSTRAINT route_warning_kind_check CHECK ((kind = ANY (ARRAY['underpass_no_height'::text, 'missing_value'::text, 'private_way'::text]))),
    CONSTRAINT route_warning_severity_check CHECK ((severity = ANY (ARRAY['info'::text, 'warning'::text, 'critical'::text])))
);


--
-- Name: route_warning_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.route_warning ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.route_warning_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: schema_migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.schema_migrations (
    version text NOT NULL,
    applied_at timestamp without time zone DEFAULT now() NOT NULL
);


--
-- Name: stop; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.stop (
    id integer NOT NULL,
    tour_id integer NOT NULL,
    location_id integer NOT NULL,
    zone_id integer,
    sequence integer,
    planned_arrival timestamp with time zone,
    status text DEFAULT 'open'::text NOT NULL,
    side text,
    priority integer,
    special_type text,
    warning text,
    CONSTRAINT stop_side_check CHECK ((side = ANY (ARRAY['left'::text, 'right'::text]))),
    CONSTRAINT stop_special_type_check CHECK ((special_type = ANY (ARRAY['start'::text, 'depot'::text, 'end'::text]))),
    CONSTRAINT stop_status_check CHECK ((status = ANY (ARRAY['open'::text, 'done'::text, 'skipped'::text, 'reassigned'::text])))
);


--
-- Name: stop_crew; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.stop_crew (
    id integer NOT NULL,
    stop_id integer NOT NULL,
    crew_id integer NOT NULL,
    originally_assigned_to integer,
    arrived_at timestamp with time zone,
    finished_at timestamp with time zone,
    CONSTRAINT chk_stop_crew_finished_after_arrived CHECK ((finished_at >= arrived_at)),
    CONSTRAINT chk_stop_crew_finished_needs_arrived CHECK (((finished_at IS NULL) OR (arrived_at IS NOT NULL))),
    CONSTRAINT chk_stop_crew_handover_other_person CHECK ((originally_assigned_to <> crew_id)),
    CONSTRAINT chk_stop_crew_times_or_handover CHECK (((arrived_at IS NOT NULL) OR (originally_assigned_to IS NOT NULL)))
);


--
-- Name: stop_crew_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.stop_crew ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.stop_crew_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: stop_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.stop ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.stop_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: street_attribute; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.street_attribute (
    osm_way_id bigint NOT NULL,
    from_node_osm_id bigint NOT NULL,
    to_node_osm_id bigint NOT NULL,
    max_height numeric(4,2),
    max_width numeric(4,2),
    max_weight numeric(5,2),
    width numeric(5,2),
    lanes integer,
    access text,
    passes_under boolean,
    CONSTRAINT street_attribute_lanes_check CHECK ((lanes > 0)),
    CONSTRAINT street_attribute_max_height_check CHECK ((max_height > (0)::numeric)),
    CONSTRAINT street_attribute_max_weight_check CHECK ((max_weight > (0)::numeric)),
    CONSTRAINT street_attribute_max_width_check CHECK ((max_width > (0)::numeric)),
    CONSTRAINT street_attribute_width_check CHECK ((width > (0)::numeric))
);


--
-- Name: street_override; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.street_override (
    id integer NOT NULL,
    osm_way_id bigint NOT NULL,
    from_node_osm_id bigint NOT NULL,
    to_node_osm_id bigint NOT NULL,
    serve_mode text,
    max_height numeric(4,2),
    max_width numeric(4,2),
    max_weight numeric(5,2),
    width numeric(5,2),
    lanes integer,
    access text,
    passes_under boolean,
    created_by text NOT NULL,
    CONSTRAINT street_override_created_by_check CHECK ((created_by = ANY (ARRAY['driver'::text, 'dispatcher'::text]))),
    CONSTRAINT street_override_lanes_check CHECK ((lanes > 0)),
    CONSTRAINT street_override_max_height_check CHECK ((max_height > (0)::numeric)),
    CONSTRAINT street_override_max_weight_check CHECK ((max_weight > (0)::numeric)),
    CONSTRAINT street_override_max_width_check CHECK ((max_width > (0)::numeric)),
    CONSTRAINT street_override_serve_mode_check CHECK ((serve_mode = ANY (ARRAY['both'::text, 'direction_only'::text]))),
    CONSTRAINT street_override_width_check CHECK ((width > (0)::numeric))
);


--
-- Name: street_override_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.street_override ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.street_override_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: tour; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tour (
    id integer NOT NULL,
    name text NOT NULL,
    date date NOT NULL,
    status text DEFAULT 'planned'::text NOT NULL,
    cargo_type public.cargo_type NOT NULL,
    counter integer DEFAULT 0 NOT NULL,
    CONSTRAINT tour_counter_check CHECK ((counter >= 0)),
    CONSTRAINT tour_status_check CHECK ((status = ANY (ARRAY['planned'::text, 'active'::text, 'done'::text])))
);


--
-- Name: tour_crew; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tour_crew (
    id integer NOT NULL,
    tour_id integer NOT NULL,
    crew_id integer NOT NULL,
    co_driver_id integer,
    started_at timestamp with time zone,
    finished_at timestamp with time zone,
    CONSTRAINT chk_tour_crew_co_driver_not_driver CHECK ((co_driver_id <> crew_id)),
    CONSTRAINT chk_tour_crew_finished_after_start CHECK ((finished_at >= started_at))
);


--
-- Name: tour_crew_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.tour_crew ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.tour_crew_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: tour_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.tour ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.tour_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: tour_vehicle; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.tour_vehicle (
    id integer NOT NULL,
    tour_id integer NOT NULL,
    vehicle_id integer NOT NULL,
    assigned_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: tour_vehicle_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.tour_vehicle ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.tour_vehicle_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: vehicle; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.vehicle (
    id integer NOT NULL,
    plate text NOT NULL,
    height numeric(4,2) NOT NULL,
    width numeric(4,2) NOT NULL,
    weight numeric(5,2) NOT NULL,
    CONSTRAINT vehicle_height_check CHECK ((height > (0)::numeric)),
    CONSTRAINT vehicle_weight_check CHECK ((weight > (0)::numeric)),
    CONSTRAINT vehicle_width_check CHECK ((width > (0)::numeric))
);


--
-- Name: vehicle_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.vehicle ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.vehicle_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: zone; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.zone (
    id integer NOT NULL,
    tour_id integer NOT NULL,
    name text,
    kind text NOT NULL,
    sequence integer,
    area public.geometry(Polygon,4326) NOT NULL,
    entry_point public.geometry(Point,4326),
    created_by text NOT NULL,
    CONSTRAINT zone_created_by_check CHECK ((created_by = ANY (ARRAY['system'::text, 'driver'::text, 'dispatcher'::text]))),
    CONSTRAINT zone_kind_check CHECK ((kind = ANY (ARRAY['boundary'::text, 'cluster'::text, 'split'::text, 'corridor'::text])))
);


--
-- Name: zone_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.zone ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.zone_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: account account_crew_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.account
    ADD CONSTRAINT account_crew_id_key UNIQUE (crew_id);


--
-- Name: account account_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.account
    ADD CONSTRAINT account_pkey PRIMARY KEY (id);


--
-- Name: account account_username_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.account
    ADD CONSTRAINT account_username_key UNIQUE (username);


--
-- Name: break break_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.break
    ADD CONSTRAINT break_pkey PRIMARY KEY (id);


--
-- Name: cargo cargo_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cargo
    ADD CONSTRAINT cargo_pkey PRIMARY KEY (id);


--
-- Name: change_log change_log_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.change_log
    ADD CONSTRAINT change_log_pkey PRIMARY KEY (id);


--
-- Name: client client_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.client
    ADD CONSTRAINT client_pkey PRIMARY KEY (id);


--
-- Name: crew_member crew_member_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.crew_member
    ADD CONSTRAINT crew_member_pkey PRIMARY KEY (id);


--
-- Name: crew_member crew_member_service_number_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.crew_member
    ADD CONSTRAINT crew_member_service_number_key UNIQUE (service_number);


--
-- Name: delivery_note delivery_note_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_note
    ADD CONSTRAINT delivery_note_pkey PRIMARY KEY (id);


--
-- Name: location location_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.location
    ADD CONSTRAINT location_pkey PRIMARY KEY (id);


--
-- Name: photo photo_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.photo
    ADD CONSTRAINT photo_pkey PRIMARY KEY (id);


--
-- Name: photo photo_uuid_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.photo
    ADD CONSTRAINT photo_uuid_key UNIQUE (uuid);


--
-- Name: problem problem_id_stop_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.problem
    ADD CONSTRAINT problem_id_stop_id_key UNIQUE (id, stop_id);


--
-- Name: problem problem_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.problem
    ADD CONSTRAINT problem_pkey PRIMARY KEY (id);


--
-- Name: route route_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.route
    ADD CONSTRAINT route_pkey PRIMARY KEY (id);


--
-- Name: route_warning route_warning_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.route_warning
    ADD CONSTRAINT route_warning_pkey PRIMARY KEY (id);


--
-- Name: schema_migrations schema_migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.schema_migrations
    ADD CONSTRAINT schema_migrations_pkey PRIMARY KEY (version);


--
-- Name: stop_crew stop_crew_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stop_crew
    ADD CONSTRAINT stop_crew_pkey PRIMARY KEY (id);


--
-- Name: stop stop_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stop
    ADD CONSTRAINT stop_pkey PRIMARY KEY (id);


--
-- Name: street_attribute street_attribute_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.street_attribute
    ADD CONSTRAINT street_attribute_pkey PRIMARY KEY (osm_way_id, from_node_osm_id, to_node_osm_id);


--
-- Name: street_override street_override_osm_way_id_from_node_osm_id_to_node_osm_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.street_override
    ADD CONSTRAINT street_override_osm_way_id_from_node_osm_id_to_node_osm_id_key UNIQUE (osm_way_id, from_node_osm_id, to_node_osm_id);


--
-- Name: street_override street_override_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.street_override
    ADD CONSTRAINT street_override_pkey PRIMARY KEY (id);


--
-- Name: tour_crew tour_crew_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tour_crew
    ADD CONSTRAINT tour_crew_pkey PRIMARY KEY (id);


--
-- Name: tour_crew tour_crew_tour_id_crew_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tour_crew
    ADD CONSTRAINT tour_crew_tour_id_crew_id_key UNIQUE (tour_id, crew_id);


--
-- Name: tour tour_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tour
    ADD CONSTRAINT tour_pkey PRIMARY KEY (id);


--
-- Name: tour_vehicle tour_vehicle_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tour_vehicle
    ADD CONSTRAINT tour_vehicle_pkey PRIMARY KEY (id);


--
-- Name: vehicle vehicle_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vehicle
    ADD CONSTRAINT vehicle_pkey PRIMARY KEY (id);


--
-- Name: vehicle vehicle_plate_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.vehicle
    ADD CONSTRAINT vehicle_plate_key UNIQUE (plate);


--
-- Name: zone zone_id_tour_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.zone
    ADD CONSTRAINT zone_id_tour_id_key UNIQUE (id, tour_id);


--
-- Name: zone zone_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.zone
    ADD CONSTRAINT zone_pkey PRIMARY KEY (id);


--
-- Name: idx_break_crew_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_break_crew_id ON public.break USING btree (crew_id);


--
-- Name: idx_break_tour_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_break_tour_id ON public.break USING btree (tour_id);


--
-- Name: idx_cargo_client_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cargo_client_id ON public.cargo USING btree (client_id);


--
-- Name: idx_cargo_location_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_cargo_location_id ON public.cargo USING btree (location_id);


--
-- Name: idx_change_log_account_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_change_log_account_id ON public.change_log USING btree (account_id);


--
-- Name: idx_delivery_note_stop_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_delivery_note_stop_id ON public.delivery_note USING btree (stop_id);


--
-- Name: idx_location_geom; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_location_geom ON public.location USING gist (geom);


--
-- Name: idx_location_osm_section; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_location_osm_section ON public.location USING btree (way_osm_id, from_node_osm_id, to_node_osm_id);


--
-- Name: idx_location_parent_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_location_parent_id ON public.location USING btree (parent_id);


--
-- Name: idx_photo_crew_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_photo_crew_id ON public.photo USING btree (crew_id);


--
-- Name: idx_photo_problem_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_photo_problem_id ON public.photo USING btree (problem_id);


--
-- Name: idx_photo_stop_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_photo_stop_id ON public.photo USING btree (stop_id);


--
-- Name: idx_problem_reported_by; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_problem_reported_by ON public.problem USING btree (reported_by);


--
-- Name: idx_problem_stop_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_problem_stop_id ON public.problem USING btree (stop_id);


--
-- Name: idx_route_geom; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_route_geom ON public.route USING gist (geom);


--
-- Name: idx_route_tour_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_route_tour_id ON public.route USING btree (tour_id);


--
-- Name: idx_route_warning_route_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_route_warning_route_id ON public.route_warning USING btree (route_id);


--
-- Name: idx_stop_crew_crew_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_stop_crew_crew_id ON public.stop_crew USING btree (crew_id);


--
-- Name: idx_stop_crew_orig_assigned; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_stop_crew_orig_assigned ON public.stop_crew USING btree (originally_assigned_to);


--
-- Name: idx_stop_crew_stop_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_stop_crew_stop_id ON public.stop_crew USING btree (stop_id);


--
-- Name: idx_stop_location_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_stop_location_id ON public.stop USING btree (location_id);


--
-- Name: idx_stop_tour_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_stop_tour_id ON public.stop USING btree (tour_id);


--
-- Name: idx_stop_zone_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_stop_zone_id ON public.stop USING btree (zone_id);


--
-- Name: idx_tour_crew_co_driver_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_tour_crew_co_driver_id ON public.tour_crew USING btree (co_driver_id);


--
-- Name: idx_tour_crew_crew_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_tour_crew_crew_id ON public.tour_crew USING btree (crew_id);


--
-- Name: idx_tour_vehicle_tour_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_tour_vehicle_tour_id ON public.tour_vehicle USING btree (tour_id);


--
-- Name: idx_tour_vehicle_vehicle_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_tour_vehicle_vehicle_id ON public.tour_vehicle USING btree (vehicle_id);


--
-- Name: idx_zone_area; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_zone_area ON public.zone USING gist (area);


--
-- Name: idx_zone_entry_point; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_zone_entry_point ON public.zone USING gist (entry_point);


--
-- Name: idx_zone_tour_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_zone_tour_id ON public.zone USING btree (tour_id);


--
-- Name: route_one_active_per_tour; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX route_one_active_per_tour ON public.route USING btree (tour_id) WHERE is_active;


--
-- Name: stop_one_end_per_tour; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX stop_one_end_per_tour ON public.stop USING btree (tour_id) WHERE (special_type = 'end'::text);


--
-- Name: stop_one_start_per_tour; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX stop_one_start_per_tour ON public.stop USING btree (tour_id) WHERE (special_type = 'start'::text);


--
-- Name: location trg_location_snap; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_location_snap BEFORE INSERT OR UPDATE OF geom ON public.location FOR EACH ROW EXECUTE FUNCTION public.location_snap_trigger();


--
-- Name: account account_crew_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.account
    ADD CONSTRAINT account_crew_id_fkey FOREIGN KEY (crew_id) REFERENCES public.crew_member(id) ON DELETE SET NULL;


--
-- Name: break break_crew_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.break
    ADD CONSTRAINT break_crew_id_fkey FOREIGN KEY (crew_id) REFERENCES public.crew_member(id);


--
-- Name: break break_tour_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.break
    ADD CONSTRAINT break_tour_id_fkey FOREIGN KEY (tour_id) REFERENCES public.tour(id);


--
-- Name: cargo cargo_client_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cargo
    ADD CONSTRAINT cargo_client_id_fkey FOREIGN KEY (client_id) REFERENCES public.client(id);


--
-- Name: cargo cargo_location_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.cargo
    ADD CONSTRAINT cargo_location_id_fkey FOREIGN KEY (location_id) REFERENCES public.location(id);


--
-- Name: change_log change_log_account_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.change_log
    ADD CONSTRAINT change_log_account_id_fkey FOREIGN KEY (account_id) REFERENCES public.account(id);


--
-- Name: delivery_note delivery_note_stop_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_note
    ADD CONSTRAINT delivery_note_stop_id_fkey FOREIGN KEY (stop_id) REFERENCES public.stop(id);


--
-- Name: location location_parent_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.location
    ADD CONSTRAINT location_parent_id_fkey FOREIGN KEY (parent_id) REFERENCES public.location(id);


--
-- Name: photo photo_crew_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.photo
    ADD CONSTRAINT photo_crew_id_fkey FOREIGN KEY (crew_id) REFERENCES public.crew_member(id);


--
-- Name: photo photo_problem_id_stop_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.photo
    ADD CONSTRAINT photo_problem_id_stop_id_fkey FOREIGN KEY (problem_id, stop_id) REFERENCES public.problem(id, stop_id);


--
-- Name: photo photo_stop_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.photo
    ADD CONSTRAINT photo_stop_id_fkey FOREIGN KEY (stop_id) REFERENCES public.stop(id);


--
-- Name: problem problem_reported_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.problem
    ADD CONSTRAINT problem_reported_by_fkey FOREIGN KEY (reported_by) REFERENCES public.crew_member(id);


--
-- Name: problem problem_stop_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.problem
    ADD CONSTRAINT problem_stop_id_fkey FOREIGN KEY (stop_id) REFERENCES public.stop(id);


--
-- Name: route route_tour_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.route
    ADD CONSTRAINT route_tour_id_fkey FOREIGN KEY (tour_id) REFERENCES public.tour(id);


--
-- Name: route_warning route_warning_route_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.route_warning
    ADD CONSTRAINT route_warning_route_id_fkey FOREIGN KEY (route_id) REFERENCES public.route(id);


--
-- Name: stop_crew stop_crew_crew_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stop_crew
    ADD CONSTRAINT stop_crew_crew_id_fkey FOREIGN KEY (crew_id) REFERENCES public.crew_member(id);


--
-- Name: stop_crew stop_crew_originally_assigned_to_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stop_crew
    ADD CONSTRAINT stop_crew_originally_assigned_to_fkey FOREIGN KEY (originally_assigned_to) REFERENCES public.crew_member(id);


--
-- Name: stop_crew stop_crew_stop_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stop_crew
    ADD CONSTRAINT stop_crew_stop_id_fkey FOREIGN KEY (stop_id) REFERENCES public.stop(id);


--
-- Name: stop stop_location_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stop
    ADD CONSTRAINT stop_location_id_fkey FOREIGN KEY (location_id) REFERENCES public.location(id);


--
-- Name: stop stop_tour_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stop
    ADD CONSTRAINT stop_tour_id_fkey FOREIGN KEY (tour_id) REFERENCES public.tour(id);


--
-- Name: stop stop_zone_id_tour_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.stop
    ADD CONSTRAINT stop_zone_id_tour_id_fkey FOREIGN KEY (zone_id, tour_id) REFERENCES public.zone(id, tour_id);


--
-- Name: tour_crew tour_crew_co_driver_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tour_crew
    ADD CONSTRAINT tour_crew_co_driver_id_fkey FOREIGN KEY (co_driver_id) REFERENCES public.crew_member(id);


--
-- Name: tour_crew tour_crew_crew_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tour_crew
    ADD CONSTRAINT tour_crew_crew_id_fkey FOREIGN KEY (crew_id) REFERENCES public.crew_member(id);


--
-- Name: tour_crew tour_crew_tour_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tour_crew
    ADD CONSTRAINT tour_crew_tour_id_fkey FOREIGN KEY (tour_id) REFERENCES public.tour(id);


--
-- Name: tour_vehicle tour_vehicle_tour_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tour_vehicle
    ADD CONSTRAINT tour_vehicle_tour_id_fkey FOREIGN KEY (tour_id) REFERENCES public.tour(id);


--
-- Name: tour_vehicle tour_vehicle_vehicle_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.tour_vehicle
    ADD CONSTRAINT tour_vehicle_vehicle_id_fkey FOREIGN KEY (vehicle_id) REFERENCES public.vehicle(id);


--
-- Name: zone zone_tour_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.zone
    ADD CONSTRAINT zone_tour_id_fkey FOREIGN KEY (tour_id) REFERENCES public.tour(id);


--
-- PostgreSQL database dump complete
--

