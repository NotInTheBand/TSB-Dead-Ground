#!/usr/bin/env python3
"""Makes dead_ground/data/scenes/map_2.json, the large land after Echo: the cities out of data/land, OP Echo and Bondarnaya Street
as places, every road of the story's land-2.json as ground, and all roads and streets as one net for cars.

    python3 dev/make_city.py <land-2.json> && python3 dev/make_map_2.py <land-2.json>

Everything knows its side of the two lines at which the land could be cut (CUTS): nothing lies across them but roads and the river."""
import json, math, pathlib, sys
from make_crowd import crowd, roam

HERE = pathlib.Path(__file__).resolve().parent.parent / "dead_ground" / "data"
CUTS = [2190, 3200]
SPEED = {"main": 13, "street": 9, "lane": 7, "track": 8}
r = lambda v: round(v, 2)


# People who still drive (rules/trips.gd): between the north, the city and the front, more of them away from it. Whoever comes near
# the front may never arrive. South of it nobody drives any more.
NORTH, CITY, EDGE, FRONT = (-170, 280), (0, 868), (350, 1580), (0, 1790)
TRIPS = {"count": 8, "every": [8, 20], "ways": [[FRONT, NORTH], [FRONT, NORTH], [EDGE, NORTH], [CITY, NORTH], [EDGE, CITY], [NORTH, CITY], [NORTH, FRONT], [CITY, FRONT]],
         "lost": [[-1200, 1400, 1200, 1900, 0.35]]}


def pieces(roads, blocks):
    """The roads as plates that town.gd can lay, without what lies in the blocks of a city. The same as ground() in rules/plots.gd."""
    inside = lambda x, z: any(b[0] <= x < b[0] + b[2] and b[1] <= z < b[1] + b[3] for b in blocks)
    out = []
    for t in roads:
        (ax, az), (bx, bz), w = t["from"], t["to"], t["width"]
        l = math.dist(t["from"], t["to"]) + w * 0.7
        mx, mz, angle, n = (ax + bx) / 2, (az + bz) / 2, -math.atan2(bx - ax, bz - az), math.ceil(l / 24)
        of = [r(mx - w / 2), r(mz - l / 2), w, r(l)]
        for i in range(n):
            y = -l / 2 + l * (i + 0.5) / n
            if not inside(mx - math.sin(angle) * y, mz + math.cos(angle) * y):
                out.append({"kind": "road", "rect": [of[0], r(of[1] + l * i / n), w, r(l / n)], "of": of, "slant": round(angle, 4), "up": 0.016 if t["kind"] == "main" else 0.012})
    return out


def net(roads, closed):
    """Roads that cross or meet as points and ways (rules/roads.gd)."""
    lines = [(tuple(t["from"]), tuple(t["to"]), t) for t in roads]
    cuts = [[0.0, 1.0] for _ in lines]
    for i, (a, b, _) in enumerate(lines):
        for j, (c, d, _) in enumerate(lines):
            if i == j: continue
            for p in (c, d):            # an end on or beside this road
                l = math.dist(a, b); t = ((p[0] - a[0]) * (b[0] - a[0]) + (p[1] - a[1]) * (b[1] - a[1])) / l / l
                if 0 < t < 1 and math.dist(p, (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)) < 6: cuts[i].append(t)
            if j > i:
                det = (b[0] - a[0]) * (d[1] - c[1]) - (b[1] - a[1]) * (d[0] - c[0])
                if abs(det) < 1e-6: continue
                t = ((c[0] - a[0]) * (d[1] - c[1]) - (c[1] - a[1]) * (d[0] - c[0])) / det
                u = ((c[0] - a[0]) * (b[1] - a[1]) - (c[1] - a[1]) * (b[0] - a[0])) / det
                if 0 <= t <= 1 and 0 <= u <= 1: cuts[i].append(t); cuts[j].append(u)
    spots, ways = [], {}

    def spot(p):
        for i, q in enumerate(spots):
            if math.dist(p, q) < 9: return i
        spots.append(p); return len(spots) - 1
    for i, (a, b, _) in enumerate(lines):       # the ends of the great road first, so that crossings take their places
        spot(a); spot(b)
    for (a, b, t), c in zip(lines, cuts):
        got = [spot((a[0] + (b[0] - a[0]) * v, a[1] + (b[1] - a[1]) * v)) for v in sorted(c)]
        for x, y in zip(got, got[1:]):
            m = [(spots[x][k] + spots[y][k]) / 2 for k in (0, 1)]
            if x != y and not any(q[0] < m[0] < q[2] and q[1] < m[1] < q[3] for q in closed): ways.setdefault((min(x, y), max(x, y)), t)
    ways = {k: {"kind": t["kind"], "width": t["width"], "by": []} for k, t in ways.items()}
    while True:                                 # bends are no crossings
        at = {}
        for k in ways:
            for n in k: at.setdefault(n, []).append(k)
        n = next((n for n, w in at.items() if len(w) == 2 and ways[w[0]]["kind"] == ways[w[1]]["kind"] and w[0] != w[1] and set(w[0]) != set(w[1])), None)
        if n is None: break
        one, two = at[n]
        x, y = (one[0] if one[1] == n else one[1]), (two[0] if two[1] == n else two[1])
        if (min(x, y), max(x, y)) in ways: 
            ways[one]["kind"] += " "; continue
        first = ways[one]["by"] if one[1] == n else ways[one]["by"][::-1]
        then = ways[two]["by"] if two[0] == n else ways[two]["by"][::-1]
        by, w = first + [[r(v) for v in spots[n]]] + then, ways[one]
        del ways[one], ways[two]
        ways[(min(x, y), max(x, y))] = {**w, "by": by if x < y else by[::-1]}
    used = {n for k in ways for n in k}
    out = []
    for (x, y), w in ways.items():
        line = [spots[x], *w["by"], spots[y]]
        l, ends = sum(math.dist(p, q) for p, q in zip(line, line[1:])), min(math.dist(line[0], line[1]), math.dist(line[-1], line[-2]))
        e = {"from": f"n{x}", "to": f"n{y}", "speed": SPEED[w["kind"].strip()], "wide": r(w["width"] * 0.46), "cut": r(min(7, l * 0.3, ends * 0.8))}
        if w["by"]: e["by"] = w["by"]
        if w["kind"].strip() == "main": e["main"] = True
        out.append(e)
    return {"players": 15, "points": {f"n{n}": [r(v) for v in spots[n]] for n in sorted(used)}, "ways": out}


# The way south, so that there is always something to go for: the base from the beginning, and before it the next piece of road. Whoever comes
# to one by another way has the earlier ones behind them. Nothing is locked, and none of it has to be done. id, area, its middle, text.
GOALS = json.loads((HERE / "scenes" / "map_2.words.json").read_text(encoding="utf-8")).get("goals", {})
SOUTH = [("barrier", [320, 1560, 60, 40], [350, 1580]), ("crossroads", [-45, 1735, 90, 70], [0, 1770]), ("river", [-60, 2125, 120, 60], [0, 2160]),
    ("town", [-130, 2600, 260, 60], [0, 2630]), ("behind", [-130, 3180, 260, 80], [0, 3220]), ("depot", [20, 3740, 80, 60], [60, 3770])]
# where everybody comes by on the way into Ostrel, on foot or by car: on Easy somebody gets up there (the Lead, 29 December 2026)
FRIGHT = [320, 1438, 60, 16]
LIE = [["fright_1", 336.0, 1480.0, 1, "coat_grey"], ["fright_2", 344.0, 1455.5, 1, "work_blue"], ["fright_3", 334.5, 1482.5, 1, "coat_brown"], ["fright_4", 341.5, 1481.5, 2, "coat_green"]]       # it takes them 12 s to get up. The second one comes from behind
BARRIER = {"props": [{"id": "police_barrier", "kind": "barrier_up", "at": [347.7, 1588], "size": [5.9, 1.0], "height": 1.1, "turn": 0, "blocks": "none"},
        {"id": "police_gabions_w", "kind": "gabions", "at": [341, 1588], "size": [4.4, 1.1], "height": 1.35, "turn": 0, "blocks": "walk"},
        {"id": "police_gabions_e", "kind": "gabions", "at": [354.4, 1588], "size": [4.4, 1.1], "height": 1.35, "turn": 0, "blocks": "walk"},
        {"id": "police_crates", "kind": "crates", "at": [342.2, 1585.2], "size": [1.6, 2.4], "height": 1.6, "turn": 1.571, "blocks": "both"},
        {"id": "police_car", "kind": "small_car", "at": [355, 1583], "size": [1.7, 4.0], "height": 1.5, "turn": 0.3, "blocks": "both", "state": "damaged"}],
    "spots": [{"id": "police_box", "kind": "search", "at": [342.2, 1583.6], "label": "Box at the barrier", "seconds": 3, "holds": [{"thing": "pistol_rounds", "count": 24}], "for_each": True}]}


def south():
    out = [{"id": "way_begin", "when": {"start": True}, "do": [{"goal": "way_depot", "at": SOUTH[-1][2]}]},
        {"id": "way_out", "when": {"flag": "echo.over"}, "do": [{"flag": "way_barrier"}]},
        # before Bondarnaya Street says it itself: from here one first has to find the gate of its yard, in the north
        {"id": "way_street", "when": {"after": 0.5, "from": "way_out"}, "do": [{"goal": "street", "text": GOALS["way_street"], "at": [350, 1416], "by": [[350, 1209], [349.3, 1245]]}]},
        {"id": "way_street_over", "when": {"flag": "street.over"}, "do": [{"goal_gone": "answer"}, {"goal_gone": "ilka"}, {"goal_says": "way_depot", "text": GOALS["way_depot_aska"]}]},
        {"id": "way_fright", "when": {"enters": ["any", "way_fright"], "level": ["easy"]}, "do": [{"rise": e[0]} for e in LIE]},
        {"id": "way_fright_comes", "when": {"after": 12.5, "from": "way_fright"}, "do": [{"walk_to": [e[0] for e in LIE], "to": [338, 1472], "heard": 75}]},
        {"id": "way_behind_post", "when": {"flag": "street.over", "before": "way_at_barrier"}, "do": [{"goal_gone": "way_barrier"},
            {"goal": "way_barrier", "at": SOUTH[0][2], "by": [[356, 1430], [350, 1444]]}]}]
    for n, (i, _, at) in enumerate(SOUTH):
        after = [{"flag": f"way_{SOUTH[n + 1][0]}"}] if n + 1 < len(SOUTH) else []
        if after: out.append({"id": f"way_to_{i}", "when": {"flag": f"way_{i}", "before": f"way_at_{i}"}, "do": [{"goal_says": "way_depot", "text": GOALS["way_depot_last"]} if i == "depot" else {"goal": f"way_{i}", "at": at}]})
        out.append({"id": f"way_at_{i}", "when": {"enters": ["any", f"way_{i}"]}, "do": [{"goal_done": f"way_{i}"}] + [{"goal_gone": g} for g in ["street"] + [f"way_{e[0]}" for e in SOUTH[:n]]] + after})
    return out


def main():
    land = json.load(open(sys.argv[1], encoding="utf-8"))
    scene = lambda n: json.loads((HERE / "scenes" / f"{n}.json").read_text(encoding="utf-8"))
    echo, street = scene("echo_home"), scene("cooper_street")
    cities = [json.loads(p.read_text(encoding="utf-8")) for p in sorted((HERE / "land").glob("*.json")) if p.stem != "sheet"]
    line = lambda kind, w, points: [{"kind": kind, "width": w, "from": a, "to": b} for a, b in zip(points, points[1:])]
    roads = line("main", 7, land["roads"]["main"]["points"])
    for n in ("west_track", "east_track"):
        for k in ("points", "then"): roads += line("track", land["roads"][n]["width"], land["roads"][n][k])
    for t in land["roads"]["lanes"].values(): roads += line("lane", t["width"], t["points"])
    here, there = land["local_origins"]["echo_home"], land["local_origins"]["scene_1"]
    gate = [here[0] + 100, here[1] + 11]
    roads += line("lane", 6, [gate, [297, 1235], [297, 1195], [290, 1180]])       # out of Echo, and around it to the north
    roads += line("lane", 5, [[350, 1213], [405, 1207]])
    blocks = [b["rect"] for c in cities for b in c["blocks"]]
    places = [{"id": "echo", "scene": "echo_home", "origin": here, "turn": 0, "size": echo["size"], "crew": True},
              {"id": "street", "scene": "cooper_street", "origin": there, "turn": 0, "size": street["size"],
               # on its own it is closed all around: here one walks in from Echo and out behind the post office
               "doors": {"echo_gate": {"stays": None}, "post_yard_door": {"locked": False}},
               "gates": [{"id": "south_gate", "from": [-1.5, 213], "to": [1.5, 213], "kind": "gate", "label": "The gate behind the post office"}]}]
    box = lambda p: [p["origin"][0] + p["size"][0], p["origin"][1] + p["size"][1], p["origin"][0] + p["size"][2], p["origin"][1] + p["size"][3]]
    laid = blocks + [[b[0], b[1], b[2] - b[0], b[3] - b[1]] for b in map(box, places)]
    known = {(tuple(t["from"]), tuple(t["to"])) for t in roads}
    more = [t for c in cities if c["id"] == "country" for t in c["streets"] if (tuple(t["from"]), tuple(t["to"])) not in known]
    streets = more + [t for c in cities for t in c["streets"] if t["kind"] != "main" and c["id"] != "country"]
    for b in blocks:                            # nothing over the lines where the land could be cut
        if any(b[1] < k < b[1] + b[3] for k in CUTS): sys.exit(f"{b} lies across a cut")
    water = []
    river, open_at = land["river"], [land["river"]["crossings"][k][0] for k in land["river"]["crossings"]]
    for a, b in zip(river["points"], river["points"][1:]):
        for i in range(n := math.ceil((b[0] - a[0]) / 10)):
            x0, x1 = a[0] + (b[0] - a[0]) * i / n, a[0] + (b[0] - a[0]) * (i + 1) / n
            z0, z1 = (a[1] + (b[1] - a[1]) * (i + k) / n for k in (0, 1))
            if all(x1 < o - 5 or x0 > o + 5 for o in open_at):
                water.append([r(x0), r(min(z0, z1) - river["width"] / 2), r(x1 - x0), r(abs(z1 - z0) + river["width"])])
    x, z = land["size"]["x"], land["size"]["z"]
    out = {
        "id": "map_2", "name": "Siberia", "important": True, "size": [x[0], z[0], x[1], z[1]], "light": echo["light"], "kit": echo["kit"],
        "start": [[a + here[0], b + here[1], f] for a, b, f in echo["start"]],
        "land": {"places": places, "cities": [{"id": c["id"]} for c in cities], "water": water, "cuts": CUTS},
        "ground": [{"kind": "grass", "rect": [x[0], z[0], x[1] - x[0], z[1] - z[0]]}] + pieces(roads + more, laid),
        "roads": net(roads + streets, [box(places[0])]),
        "town": {}, "cars": [{"id": "patrol", "kind": "estate", "at": [here[0] + 104, here[1] + 6], "facing": -1.571, "look": {"paint": "#59604a"}, "players": True, "engine": True}],
        "places": {**{f"way_{i}": {"rect": q} for i, q, *_ in SOUTH}, "way_fright": {"rect": FRIGHT}}, **BARRIER, "tide": {"budget": 0}, "course": south(), "people": [],
        "infected": [{"id": i, "kind": "stander", "at": [x, z], "facing": -1.571, "lying": True, "players": n, "look": {"clothes": c}} for i, x, z, n, c in LIE],
        "crowd": crowd(land, cities, [box(p) for p in places]),
        "roam": roam(land, x, [box(p) for p in places])}
    at = lambda p: min(out["roads"]["points"], key=lambda n: math.dist(out["roads"]["points"][n], p))
    out["roads"]["trips"] = {**{k: v for k, v in TRIPS.items() if k != "ways"}, "ways": [[at(a), at(b)] for a, b in TRIPS["ways"]]}
    (HERE / "scenes" / "map_2.json").write_text(json.dumps(out, separators=(",", ":")) + "\n", encoding="utf-8")
    if not (HERE / "scenes" / "map_2.words.json").exists():      # its texts come from dev/make_tales.py
        (HERE / "scenes" / "map_2.words.json").write_text(json.dumps({"talks": {}}) + "\n", encoding="utf-8")
    left = {n for n in out["roads"]["points"]}
    todo, groups = set(left), []
    while todo:                                 # is it one net?
        group, wait = set(), [todo.pop()]
        while wait:
            n = wait.pop(); group.add(n)
            for w in out["roads"]["ways"]:
                for a, b in ((w["from"], w["to"]), (w["to"], w["from"])):
                    if a == n and b in todo: todo.discard(b); wait.append(b)
        groups.append(len(group))
        if len(group) < 60: print("  apart:", [out["roads"]["points"][n] for n in sorted(group)][:8])
    print(f"{len(out['ground'])} plates, {len(out['roads']['points'])} crossings and ends, {len(out['roads']['ways'])} ways, nets of {sorted(groups)}, {len(water)} pieces of river")
    by = {}
    for e in out["crowd"]: by[e["id"].rsplit("_", 1)[0]] = by.get(e["id"].rsplit("_", 1)[0], 0) + e["count"]
    print(f"{sum(by.values())} walk along {len(out['crowd'])} lines: {by}")


if __name__ == "__main__":
    main()
