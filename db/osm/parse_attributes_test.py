import pytest
from parse_attributes import parse_length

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