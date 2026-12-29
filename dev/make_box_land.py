#!/usr/bin/env python3
"""Lays the large land out as a pack for The Scenario Box, to look at in its editor or in the World Editor: one scenario with the
whole land, and one for each quarter of a city with all its houses, because a scenario of the Box holds 200.

    python3 dev/make_box_land.py <land-2.json> <folder for the pack>

It shows where everything stands. The houses there are the Box's own, not ours with their rooms, and Dead Ground doesn't read it."""
import json, math, os, pathlib, re, sys

DATA = pathlib.Path(__file__).resolve().parent.parent / "dead_ground" / "data"
PLANS = json.loads((DATA / "plans.json").read_text(encoding="utf-8"))
MID, MOST, MOST_ROADS = 1900.0, 200, 80
FACING = [90, 180, 270, 0]
at = lambda p: [round(p[0], 1), round(p[1] - MID, 1)]


def building(p):
    plan = PLANS[p["plan"]]
    deep, wide = plan["size"]
    e = {"at": at(p["at"]), "facing": FACING[p["turn"]], "seed": p["number"] % 1000 + 1}
    if p["plan"] == "flats":
        return {"kind": "block", "sections": max(1, round(wide / 15)), "floors": 2, **e}
    return {"kind": "house", "size": [wide, deep], "floors": min(2, plan["floors"]), **e}


def pieces(plots):
    """The Box's houses are 24 x 20 m at most, so a large one stands there as several side by side."""
    out = {}
    for p in plots:
        b = building(p)
        if b["kind"] != "house" or (b["size"][0] <= 20 and b["size"][1] <= 24) or b["size"][0] <= 24 and b["size"][1] <= 20:
            out[p["id"]] = b; continue
        wide, deep = b["size"]
        n, m = -(-wide // 22), -(-deep // 20)
        w, d = wide / n, deep / m
        for i in range(n):
            for k in range(m):
                a, c = (i + 0.5) * w - wide / 2, (k + 0.5) * d - deep / 2      # along the front, and into the depth
                x, z = (c, a) if p["turn"] % 2 == 0 else (a, c)
                out["%s_%d%d" % (p["id"], i, k)] = {**b, "size": [round(w - 1.6, 1), round(d - 1.6, 1)], "at": [round(b["at"][0] + x, 1), round(b["at"][1] + z, 1)]}
    return out


def streets(city):
    """Pieces that go on straight become one road."""
    out = []
    for k in (0, 1):
        rows = {}
        for t in city["streets"]:
            if t["kind"] != "main" and (t["from"][1] == t["to"][1]) == (k == 0):
                rows.setdefault(round(t["from"][1 - k]), []).append(sorted([t["from"][k], t["to"][k]]) + [t["from"][1 - k]])
        for row in rows.values():
            row.sort()
            line = row[0][:]
            for a, b, v in row[1:]:
                if a <= line[1] + 2: line[1] = max(line[1], b)
                else: out.append(line_of(line, k)); line = [a, b, v]
            out.append(line_of(line, k))
    return out


def line_of(l, k):
    return [[l[0], l[2]], [l[1], l[2]]] if k == 0 else [[l[2], l[0]], [l[2], l[1]]]


def out_of(p, rects):
    """A corner of a wood that lies in a quarter goes to its nearest side."""
    for x0, x1, z0, z1 in rects:
        if x0 - 8 < p[0] < x1 + 8 and z0 - 8 < p[1] < z1 + 8:
            return min(([x0 - 8, p[1]], [x1 + 8, p[1]], [p[0], z0 - 8], [p[0], z1 + 8]), key=lambda q: math.dist(p, q))
    return p


def all_cities():
    return [json.loads(p.read_text(encoding="utf-8")) for p in sorted((DATA / "land").glob("*.json")) if p.stem != "sheet"]


def drawn(land, cities):
    """(what the Box draws of the land by itself, {city: its streets as roads})"""
    c = {k: {} for k in ("towns", "roads", "rivers", "woods", "plateaus", "starts", "hills", "lakes", "fords", "fields")}
    roads = land["roads"]
    c["roads"]["main_road"] = {"points": [at(p) for p in [[-150, -80]] + roads["main"]["points"] + [[60, 3700]]]}
    for n in ("west_track", "east_track"):
        c["roads"][n] = {"points": [at(p) for p in roads[n]["points"]]}
        # They end at the banks of a ford: a road over the water would bring a bridge of its own.
        wet = next(i for i, p in enumerate(roads[n]["then"]) if any(p == f for f in land["river"]["crossings"].values()))
        for part, points in (("_middle", roads[n]["then"][:wet]), ("_south", roads[n]["then"][wet + 1:])): c["roads"][n + part] = {"points": [at(p) for p in points]}
    for n, t in roads["lanes"].items(): c["roads"][n] = {"points": [at(p) for p in t["points"]]}
    cities = [t for t in cities if t["id"] != "country"]
    town_roads = {t["id"]: [(f"{t['id']}_street_{i + 1}", {"points": [at(p) for p in s]}) for i, s in enumerate(streets(t))] for t in cities}
    quarters = [q["rect"] for t in land["cities"] for q in t["quarters"] if q["id"] != "park"]
    c["rivers"]["river"] = {"points": [at([-2100, land["river"]["points"][0][1]]), *map(at, land["river"]["points"]), at([2100, land["river"]["points"][-1][1]])], "width": 26}
    for n, p in land["river"]["crossings"].items():
        if n != "bridge": c["fords"][n] = {"at": at(p), "width": 60}
    x, z = land["lake"]["at"]
    c["lakes"]["lake"] = {"kind": "lake", "points": [at([x, z - 60]), at([x, z + 60])], "width": 150, "banks": "reeds"}
    for i, w in enumerate(land["woods"]): c["woods"][f"wood_{i + 1}"] = {"outline": [at(out_of(p, quarters)) for p in w], "density": 70}
    for i, h in enumerate(land["hills"]): c["hills"][f"hill_{i + 1}"] = {"kind": "hill", "points": [at(h["at"])], "width": min(600, h["radius"] * 2), "height": min(24, h["height"])}
    c["starts"] = {"west_start": {"at": at([-150, 110]), "side": "west"}, "east_start": {"at": at([60, 3700]), "side": "east"}}
    return c, town_roads


def longest(town_roads, of, room):
    """The Box takes 80 roads: the longest streets of these cities."""
    long = lambda e: math.dist(e[1]["points"][0], e[1]["points"][-1])
    return dict(sorted((e for n in of for e in town_roads[n]), key=long, reverse=True)[:room])


def main():
    land, folder = json.load(open(sys.argv[1], encoding="utf-8")), pathlib.Path(sys.argv[2])
    cities = all_cities()
    c, town_roads = drawn(land, cities)
    country = next((t for t in cities if t["id"] == "country"), None)
    cities = [t for t in cities if t["id"] != "country"]
    words, made = {}, []

    def scenario(name, title, about, plots, places, squad, of):
        land_ = {**c, "roads": {**c["roads"], **longest(town_roads, of, MOST_ROADS - len(c["roads"]))}}
        words.update({f"{name}.title": title, f"{name}.about": about})
        for n, p in places.items(): words[f"place.{n}"] = p["name"]
        s = {"format": 1, "version": "0.1", "title": f"@{name}.title", "about": f"@{name}.about", "minutes": 20,
             "sides": {"west": {"led_by": "players"}, "east": {"led_by": "story"}},
             "seats": {"patrol": {"side": "west", "name": "@seat"}},
             "map": {"code": "W3-0C3T-R0H0W1-F-DEAD1", "across": 3980, "country": land_, "buildings": pieces(plots)},
             "places": {n: {"name": f"@place.{n}", "at": at(p["at"]), "radius": max(5, min(p["radius"], 200))} for n, p in places.items()},
             "groups": {"squad": {"side": "west", "units": ["rifles"], "at": squad, "seat": "patrol", "name": "@squad"}},
             "goals": {"south": {"do": "reach", "place": "south_depot", "text": "@goal"}}}
        os.makedirs(folder / "scenarios", exist_ok=True)
        (folder / "scenarios" / f"{name}.json").write_text(json.dumps(s, indent=1), encoding="utf-8")
        made.append(name)
        print(f"{name}: {len(plots)} houses, {len(land_['roads'])} roads, {(folder / 'scenarios' / (name + '.json')).stat().st_size // 1024} kB")
    spots = {p["id"]: p for p in land["main"] + land["optional"]}
    everywhere = {**spots, **{v["id"]: v for v in land["villages"]}}
    for q in (q for t in land["cities"] for q in t["quarters"]):
        x0, x1, z0, z1 = q["rect"]
        everywhere["q_" + q["id"]] = {"name": q["name"], "at": [(x0 + x1) / 2, (z0 + z1) / 2], "radius": min(x1 - x0, z1 - z0) / 2}
    every = [p for t in cities for p in t["plots"]] + (country["plots"] if country else [])
    step = math.ceil(len(every) / MOST)
    scenario("whole_land", "The whole land", f"All of it, 3.8 kilometres from north to south. Of the {len(every)} houses only every {step}th stands here. Each quarter has a scenario of its own with all of them.",
             every[::step], everywhere, "north_road", list(town_roads))
    if country: scenario("villages", "The villages and farms", f"{len(country['plots'])} houses and sheds outside of the cities.", country["plots"][:MOST], everywhere, "north_road", [])
    for t in cities:
        about = next(k for k in land["cities"] if k["id"] == t["id"])
        for q in about["quarters"]:
            mine = sorted((p for p in t["plots"] if p["quarter"] == q["id"]), key=lambda p: p["at"][1])
            parts = math.ceil(len(mine) / MOST)
            for i in range(parts):
                some = mine[len(mine) * i // parts:len(mine) * (i + 1) // parts]
                more = "" if parts == 1 else (", north", ", south")[i] if parts == 2 else f", part {i + 1}"
                scenario(f"{t['id']}_{q['id']}" + ("" if parts == 1 else f"_{i + 1}"), f"{about['name']}: {q['name']}{more}", f"{len(some)} houses. {q['built']}.", some, everywhere, "q_" + q["id"], [t["id"]])
    words.update({"seat": "The patrol", "squad": "Patrol", "goal": "Look at the land, as far as South Depot"})
    put = lambda n, d: ((folder / n).parent.mkdir(parents=True, exist_ok=True), (folder / n).write_text(json.dumps(d, indent=1, ensure_ascii=False), encoding="utf-8"))
    put("mod.json", {"id": "dead_ground_land", "name": "Dead Ground, the large land (to look at)", "version": "0.2.0", "author": "Dead Ground", "depends": ["scenario_box"]})
    put("pack.json", {"format": 1, "needs_box": "0.1", "languages": ["en"], "scenarios": made})
    put("text/en.json", words)


if __name__ == "__main__":
    main()
