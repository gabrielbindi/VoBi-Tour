import osmium
from pathlib import Path
from pint import UnitRegistry

folder = Path(__file__).parent
ureg = UnitRegistry()

PBF = str(folder) + "/data/goesting.osm.pbf"
WAY_KEYS = (
    # values (m / t / int)
    "maxheight",      # max_height
    "maxwidth",       # max_width
    "width",          # width (road width)
    "maxweight",      # max_weight
    "lanes",          # lanes
    # access hierarchy for trucks, most specific first
    "hgv",
    "motor_vehicle",
    "vehicle",
    "access",
    # tunnel / underpass
    "tunnel",         # is_tunnel (yes, building_passage, avalanche_protector; NOT culvert)
    "covered",        # passes_under
    "bridge",         # bridge = this way is ON TOP
    "layer",          # needed to compare with the bridge
)

def get_tags_way(keys: tuple, path: str) -> dict:
    """Opens {osm_way_id: {tag: value}} for ways with at least one key from keys"""

    tag_dict = {}

    for o in osmium.FileProcessor(path, osmium.osm.WAY):
        found_dict = {}
        for tag in keys:
            if tag in o.tags:
                found_dict[tag] = o.tags[tag]
        if found_dict:
            tag_dict[o.id] = found_dict

    return tag_dict

def has_letter(s: str) -> bool:
    for sign in s:
        if sign.isalpha():
            return True
    return False

def parse_length(length: str) -> tuple:
    """Calculates the specified length in meters and gives a status"""
    unparseable = (None, "unparseable")
    known_word = (None, "known_word")
    known_words = ["default", "below_default", "none", "unsigned", "no_sign", "no_indications"]
    math_signs = ["/", "*", "+", "-", "^", "(", ")", "pi", "e"]

    length = length.strip().replace(",", ".")

    if not length:
        return unparseable

    for word in known_words:
        if word == length:
            return known_word

    for sign in math_signs:
        if sign in length:
            return unparseable

    if not length[0].isdigit() or length.count(".") > 1:
        return unparseable

    if "'" in length:
        length = length.split("'")
        feet = length[0]
        inch = length[1].split('"')[0]
        if feet.isdigit() and inch.isdigit():
            length = f"{feet} ft + {inch} in"
            temp_result = ureg(length).to("meter")
            result = [float(str(temp_result).split(" ")[0]), "ok"]

            if not result[0] > 0.1 or result[0] >= 100.0:
                return unparseable
            return tuple(result)
        return unparseable
        
    if not has_letter(length):
        length += "m"

    try: 
        result = [round(float(ureg(length).to("meter").magnitude), 2), "ok"]
    except:
        return unparseable
    
    if not result[0] > 0.1 or result[0] >= 100.0:
        return unparseable
    return tuple(result)

def parse_weight(weight: str) -> tuple:
    """Calculates the specified weight in tonnes and gives a status"""
    unparseable = (None, "unparseable")
    known_word = (None, "known_word")
    known_words = ["none", "unsigned", "default"]
    math_signs = ["/", "*", "+", "-", "^", "(", ")", "pi", "e"]
    osm_to_pint = {"lt": "long_ton", "st": "short_ton", "cwt": "long_hundredweight"}
    allowed_units = {"", "t", "kg", "lbs", "st", "lt", "cwt"}

    weight = weight.strip().replace(",", ".")

    if not weight:
        return unparseable

    for word in known_words:
        if word == weight:
            return known_word

    for sign in math_signs:
        if sign in weight:
            return unparseable

    if not weight[0].isdigit() or weight.count(".") > 1:
        return unparseable
    
    unit = weight.lstrip("0123456789. ")
    if unit not in allowed_units:
        return unparseable

    for key, value in osm_to_pint.items():
        if key in weight:
            weight = weight.replace(key, value)
        
    if not has_letter(weight):
        weight += "t"

    try: 
        result = [round(float(ureg(weight).to("metric_ton").magnitude), 2), "ok"]
    except:
        return unparseable
    
    if not result[0] > 0.1 or result[0] >= 1000.0:
        return unparseable
    return tuple(result)

def parse_lanes(lane: str) -> tuple:
    unparseable = (None, "unparseable")
    if len(lane) == 0:
        return unparseable
    
    try:
        result = (int(lane), "ok")
        if result[0] > 0:
            return result
        else:
            return unparseable
    except:
        return unparseable

def parse_access(access: dict) -> str:
    KEYS = ("hgv", "motor_vehicle", "vehicle", "access")

    for key in KEYS:
        if key in access:
            return access[key]

    return None


def parse_tunnel(pass_under: dict) -> bool:
    real_tunnel = ["yes", "avalanche_protector"]
    passes_under = ["building_passage", "yes", "arcade", "colonnade"]
    result = []

    if "tunnel" in pass_under:
        tunnel = pass_under.get('tunnel')
    else:
        tunnel = None
    
    if "covered" in pass_under:
        covered = pass_under.get('covered')
    else:
        covered = None

    if tunnel:
        for variant in real_tunnel:
            if tunnel == variant:
                result.append(True)
                result.append(True)
                return tuple(result)

        if tunnel == "building_passage":
            result.append(False)
            result.append(True)
            return tuple(result)
        else:
            result.append(False)

    else:
        result.append(False)

    if covered:
        for variant in passes_under:
            if variant == covered:
                result.append(True)
        if len(result) < 2:
            result.append(False)

    else:
        if len(result) < 2:
            result.append(False)

    return tuple(result)


if __name__ == "__main__":
    ACCESS_KEYS = ("hgv", "motor_vehicle", "vehicle", "access")
    print(next(iter(get_tags_way(WAY_KEYS, PBF).items())))

    items = list(get_tags_way(WAY_KEYS, PBF).items())
    for key, value in items[50:60]:
        for access in ACCESS_KEYS:
            if access in value:
                print(key, value)

    cases = ["3.5/4", "0'0\"", "400'0\"", "99.995", "0", "0.004 km", "0.004km", "0.00", "3.5", "10 m", " 10m", "2.5km", "100ft", "3'6\"", "12'6\"", "12'd6\,", "-2", "0", "none"]
    for case in cases:
        print(parse_length(case))

    print(parse_length("non")[0], parse_length("2.5km")[1])

    print(float("000"))

    cases_w = ["3.5", "3.5 t", "3.5t", "3.5 lt"]
    for case in cases_w:
        print(parse_weight(case))

    print(parse_access("private"))

    print(parse_lanes("2"))

    print(parse_tunnel({"tunnel": "building_passage"}))

