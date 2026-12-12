import osmium

PBF = "./data/goesting.osm.pbf"

for o in osmium.FileProcessor(PBF, osmium.osm.WAY):
    if 'maxheight' in o.tags:
        print(o.id, 'maxheight: ', o.tags["maxheight"])
    elif 'bridge' in o.tags:
        print(o.id, 'bridge: ', o.tags["bridge"])

