#!/usr/bin/env python3
"""Writes data/land/sheet.json: what the large paper map shows. python3 dev/make_sheet.py <the story's land-2.json>

Run it after make_city.py and make_map_2.py, because it takes the houses from them. `print` marks what stands on any road map:
the great road, water, woods, the towns' outlines, names of towns and villages. Everything else shows once somebody was there."""
import json, sys
from pathlib import Path

DATA = Path(__file__).resolve().parent.parent / "dead_ground/data"
land = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
scene = json.loads((DATA / "scenes/map_2.json").read_text(encoding="utf-8"))
plans = json.loads((DATA / "plans.json").read_text(encoding="utf-8"))
plans = plans.get("plans", plans)
LARGE = {"market_hall", "hospital", "factory", "town_hall", "theatre", "railway_station", "barracks"}
SMALL = {"garage", "barn", "shed", "workshop"}

roads, houses = [], []


def road(kind, width, points, printed=False):
    roads.append(dict(kind=kind, width=width, points=[[round(a, 1) for a in p] for p in points], **({"print": True} if printed else {})))


def lines(o, kind, printed=False):
    """Every way in the story's file lies somewhere under `roads`, some in two parts."""
    for key, v in o.items():
        if key == "points":
            road(kind, o.get("width", 4), v, printed)
        elif key == "then":
            road(kind, o.get("width", 4), v, printed)
        elif isinstance(v, dict):
            lines(v, "main" if key == "main" else "rail" if key == "rail" else "track", key in ("main", "rail"))


def house(x, z, w, d, kind):
    houses.extend([round(x * 10), round(z * 10), round(w * 10), round(d * 10), kind])


lines(land["roads"], "track")
for city in scene["land"]["cities"]:
    c = json.loads((DATA / "land" / (city["id"] + ".json")).read_text(encoding="utf-8"))
    if city["id"] != "country":     # out there the streets are the story's roads
        for s in c["streets"]:
            road("street", s["width"], [s["from"], s["to"]])
    for p in c["plots"]:
        w, d = plans[p["plan"]]["size"][:2]
        if p["turn"] % 2:       # by quarters
            w, d = d, w
        house(*p["at"], w, d, 2 if p["plan"] in LARGE else 0 if p["plan"] in SMALL else 1)
for p in scene["land"]["places"]:
    s = json.loads((DATA / "scenes" / (p["scene"] + ".json")).read_text(encoding="utf-8"))
    ox, oz = p["origin"]
    for b in s["buildings"]:
        x, z, w, d = b["rect"]
        house(ox + x + w / 2, oz + z + d / 2, w, d, 1)
    for b in s["props"]:
        if b["kind"] == "tent":
            house(ox + b["at"][0], oz + b["at"][1], *b["size"], 0)

names = []


def name(text, at, kind, reach, printed=False):
    names.append(dict(text=text, at=[round(a) for a in at], kind=kind, reach=reach, **({"print": True} if printed else {})))


towns = []
for c in land["cities"]:
    rects = [q["rect"] for q in c["quarters"]]          # x from, x to, z from, z to
    towns.append(dict(name=c["name"], quarters=[[r[0], r[2], r[1] - r[0], r[3] - r[2]] for r in rects]))
    x0, x1, z0, z1 = min(r[0] for r in rects), max(r[1] for r in rects), min(r[2] for r in rects), max(r[3] for r in rects)
    name(c["name"], [(x0 + x1) / 2, (z0 + z1) / 2], "town", 0, True)
    for q in c["quarters"]:
        r = q["rect"]
        name(q["name"], [(r[0] + r[1]) / 2, (r[2] + r[3]) / 2], "quarter", 90)
for v in land["villages"]:
    name(v["name"], v["at"], "village", 0, True)
ours = {"cooper_street": "Bondarnaya Street", "north_road": None, "square": "The square"}
for p in land["main"] + land["optional"]:
    text = ours.get(p["id"], p["name"])
    if text:
        name(text, p["at"], "place", max(35, min(90, p["radius"])))

out = dict(size=scene["size"], river=dict(width=land["river"]["width"], points=land["river"]["points"]), lake=land["lake"], woods=land["woods"], hills=land["hills"],
           towns=towns, roads=roads, names=names, houses=houses)
to = DATA / "land/sheet.json"
to.write_text("{\n" + ",\n".join(json.dumps(k) + ": " + json.dumps(v, ensure_ascii=False, separators=(",", ":")) for k, v in out.items()) + "\n}\n", encoding="utf-8")
print(len(houses) // 5, "houses,", len(roads), "roads,", len(names), "names,", round(to.stat().st_size / 1e3), "KB")
