import osmium

PBF = "./data/goesting.osm.pbf"

run = 0
for o in osmium.FileProcessor(PBF, osmium.osm.WAY):
    print(o.id, dict(o.tags))
    run += 1
    if run >= 10:
        break
    