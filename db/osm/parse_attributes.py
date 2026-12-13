import osmium

PBF = "./data/goesting.osm.pbf"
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
tag_dict = {}
found_dict = {}

for o in osmium.FileProcessor(PBF, osmium.osm.WAY):
    found_dict = {}
    for tag in WAY_KEYS:
        if tag in o.tags:
            found_dict[tag] = o.tags[tag]
    if found_dict:
        tag_dict[o.id] = found_dict

for key, value in tag_dict.items():
    print(f"Key: {key} | Value: {value}")
    

