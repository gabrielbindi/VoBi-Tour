import pytest
from parse_attributes import parse_length, parse_weight, parse_lanes, parse_access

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

@pytest.mark.parametrize("raw, expected_value, expected_status", [
    
    ("private", "private", "ok"),
    ("hgv", "hgv", "ok"),
    ("motor_vehicle", "motor_vehicle", "ok"),
    ("vehicle", "vehicle", "ok"),
    ("access", "access", "ok"),
    ("private", "private", "ok"),
    ("", None, "unparseable"),
    ("Bannana", None, "unparseable"),
])

def test_parse_access(raw, expected_value, expected_status):
    value, status = parse_access(raw)
    assert status == expected_status
    if expected_value is None:
        assert value is None
    else:
        assert value == pytest.approx(expected_value)

@pytest.mark.parametrize("raw, expected_value, expected_status", [
    ("tunnel", "tunnel", "ok"),
    ("yes", "yes", "ok"),
    ("building_passage", "building_passage", "ok"),
    ("", None, "unparseable"),
    ("Bannana", None, "unparseable"),
])

def test_parse_tunnel(raw, expected_value, expected_status):
    value, status = parse_tunnel(raw)
    assert status == expected_status
    if expected_value is None:
        assert value is None
    else:
        assert value == pytest.approx(expected_value)