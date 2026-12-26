import pytest
from parse_attributes import parse_length, parse_weight, parse_lanes, parse_access, parse_tunnel

@pytest.mark.parametrize("raw, expected_value, expected_status", [
    # --- ok ---
    ("3.5", 3.5, "ok"),
    ("3.5 m", 3.5, "ok"),
    ("4", 4.0, "ok"),
    ("1.95", 1.95, "ok"),
    ("0.5 m", 0.5, "ok"),
    ("3,5", 3.5, "ok"),
    ("3.5m", 3.5, "ok"),
    (" 3.5 ", 3.5, "ok"),
    ("3'6\"", 1.0668, "ok"),
    ("12'6\"", 3.81, "ok"),
    ("12 ft", 3.66, "ok"),
    ("120 in", 3.05, "ok"),
    ("4 yd", 3.66, "ok"),
    ("0.004 km", 4.0, "ok"),
    ("99.99", 99.99, "ok"),
    # --- known words ---
    ("default", None, "known_word"),
    ("   default  ", None, "known_word"),
    ("below_default", None, "known_word"),
    ("none", None, "known_word"),
    ("unsigned", None, "known_word"),
    ("no_sign", None, "known_word"),
    ("no_indications", None, "known_word"),
    # --- unparseable ---
    ("", None, "unparseable"),
    ("abc", None, "unparseable"),
    ("nonesense", None, "unparseable"),
    ("0", None, "unparseable"),
    ("0.0", None, "unparseable"),
    ("0.001", None, "unparseable"),
    ("99.995", None, "unparseable"),
    ("400'0\"", None, "unparseable"),
    ("3+2", None, "unparseable"),
    ("3-2", None, "unparseable"),
    ("3/2", None, "unparseable"),
    ("3*2", None, "unparseable"),
    ("-2", None, "unparseable"),
    ("3.5 m + 1 m", None, "unparseable"),
    ("3.5/4", None, "unparseable"),
    ("150", None, "unparseable"),
    ("3.5.5", None, "unparseable"),
    ("3 t", None, "unparseable"),
    ("1e3", None, "unparseable"),
    ("3.5;4", None, "unparseable"),
    ("3 m m", None, "unparseable"),
    ("3^2 m", None, "unparseable"),
    ("3(2) m", None, "unparseable"),
    ("2 pi m", None, "unparseable"),
    ("1e1 m", None, "unparseable"),
])

def test_parse_length(raw, expected_value, expected_status):
    value, status = parse_length(raw)
    assert status == expected_status
    if expected_value is None:
        assert value is None
    else:
        assert value == pytest.approx(expected_value)

@pytest.mark.parametrize("raw, expected_value, expected_status", [
    ("7.5", 7.5, "ok"),
    ("7.5 t", 7.5, "ok"),
    ("16", 16.0, "ok"),
    ("3500 kg", 3.5, "ok"),
    ("7000 lbs", 3.18, "ok"),
    ("20 st", 18.14, "ok"),
    ("20 lt", 20.32, "ok"),
    ("20 cwt", 1.02, "ok"),
    ("3,5", 3.5, "ok"),
    ("7.5t", 7.5, "ok"),
    (" 7.5 ", 7.5, "ok"),
    ("default", None, "known_word"),
    ("none", None, "known_word"),
    ("", None, "unparseable"),
    ("abc", None, "unparseable"),
    ("0", None, "unparseable"),
    ("-3", None, "unparseable"),
    ("1000", None, "unparseable"),
    ("3 m", None, "unparseable"),
    ("7.5 T", None, "unparseable"),
    ("16 ton", None, "unparseable"),
    ("16ton", None, "unparseable"),
    ("3.5;7.5", None, "unparseable"),
])

def test_parse_weigth(raw, expected_value, expected_status):
    value, status = parse_weight(raw)
    assert status == expected_status
    if expected_value is None:
        assert value is None
    else:
        assert value == pytest.approx(expected_value)

@pytest.mark.parametrize("raw, expected_value, expected_status", [
    # --- ok ---
    ("1", 1, "ok"),
    ("2", 2, "ok"),
    ("5", 5, "ok"),
    (" 2 ", 2, "ok"),
    # --- unparseable ---
    ("", None, "unparseable"),
    ("0", None, "unparseable"),
    ("-1", None, "unparseable"),
    ("1.5", None, "unparseable"),
    ("2;3", None, "unparseable"),
    ("3m", None, "unparseable"),
    ("lanes", None, "unparseable"),
])

def test_parse_lanes(raw, expected_value, expected_status):
    value, status = parse_lanes(raw)
    assert status == expected_status
    if expected_value is None:
        assert value is None
    else:
        assert value == pytest.approx(expected_value)

@pytest.mark.parametrize("value", [
    "yes", "permissive", "designated",
    "destination", "customers", "delivery",
    "private", "no",
    "agricultural", "forestry", "permit", "residents", "employees",
    "service", "emergency", "discouraged", "unknown",
])
@pytest.mark.parametrize("key", ["hgv", "motor_vehicle", "vehicle", "access"])
def test_parse_access_keeps_value(key, value):
    assert parse_access({key: value}) == value

@pytest.mark.parametrize("tags, expected", [
    # --- the most specific key wins: hgv > motor_vehicle > vehicle > access ---
    ({"hgv": "no", "motor_vehicle": "yes", "vehicle": "yes", "access": "yes"}, "no"),
    ({"motor_vehicle": "no", "vehicle": "yes", "access": "yes"}, "no"),
    ({"vehicle": "no", "access": "yes"}, "no"),
    ({"hgv": "destination", "access": "no"}, "destination"),
    # --- the order inside the dict does not matter ---
    ({"access": "yes", "vehicle": "yes", "motor_vehicle": "yes", "hgv": "no"}, "no"),
    # --- real ways ---
    ({"motor_vehicle": "yes", "access": "private"}, "yes"),
    ({"motor_vehicle": "no", "access": "permissive"}, "no"),
    ({"motor_vehicle": "private", "access": "destination"}, "private"),
    ({"motor_vehicle": "destination", "access": "private"}, "destination"),
    ({"vehicle": "no", "access": "permit"}, "no"),
    # --- other tags are ignored ---
    ({"lanes": "2", "access": "private", "tunnel": "yes"}, "private"),
    # --- no access key -> None (NULL in the database) ---
    ({}, None),
    ({"maxheight": "3.5"}, None),
    ({"bicycle": "no"}, None),
])
def test_parse_access_hierarchy(tags, expected):
    assert parse_access(tags) == expected

# expected = (is_tunnel, passes_under)
@pytest.mark.parametrize("tags, expected", [
    # --- real tunnel: no snapping ---
    ({"tunnel": "yes"}, (True, True)),
    ({"tunnel": "avalanche_protector"}, (True, True)),
    # --- below a building: snapping allowed ---
    ({"tunnel": "building_passage"}, (False, True)),
    # --- something else goes through below the road ---
    ({"tunnel": "culvert"}, (False, False)),
    ({"tunnel": "flooded"}, (False, False)),
    ({"tunnel": "no"}, (False, False)),
    # --- covered ---
    ({"covered": "yes"}, (False, True)),
    ({"covered": "arcade"}, (False, True)),
    ({"covered": "colonnade"}, (False, True)),
    ({"covered": "no"}, (False, False)),
    # --- both tags ---
    ({"tunnel": "yes", "covered": "yes"}, (True, True)),
    ({"tunnel": "building_passage", "covered": "yes"}, (False, True)),
    ({"tunnel": "yes", "covered": "no"}, (True, True)),
    # --- no tunnel tag ---
    ({}, (False, False)),
    ({"layer": "-1"}, (False, False)),
    ({"bridge": "yes", "layer": "1"}, (False, False)),
])
def test_parse_tunnel(tags, expected):
    assert parse_tunnel(tags) == expected