#!/usr/bin/env python3
"""Lays out the cities of the large map by a rule with a fixed number: streets, houses along them, sheds and fences behind.
What comes out says only "this plan, here, turned so", see dev/plans.py; rules/plots.gd turns it into walls and doors.

    python3 dev/make_city.py <land-2.json> [quarter ...]      writes dead_ground/data/land/<city>.json
    python3 dev/make_city.py <land-2.json> --picture out.png  draws it as well

The rule for a house: walk along both sides of each street, the great one first, and put the next plan where it fits. So a
road that runs at an angle works as well: houses stand square to the map, and step back beside it.
"""
import json, math, os, random, sys

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "..", "dead_ground", "data")
PLANS = json.load(open(os.path.join(DATA, "plans.json"), encoding="utf-8"))
WALK = 2.2          # metres of pavement
APART = 2.6         # between two houses: two people get past each other there

# how each quarter is built: metres between streets (across x, across z), what stands there and how often, gaps between
# houses, and how much stands behind them
RULES = {
    "upper_town": {"every": (74, 58), "plans": {"cottage": 3, "log_house": 5, "house": 3, "town_house": 2, "shop": 1, "boarded": 1}, "gap": (2.6, 6), "behind": {"garage": 1, "shed": 4}, "main": {"town_house": 5, "shop": 3, "house": 2, "office": 0.6, "boarded": 0.7}},
    "market": {"every": (64, 62), "plans": {"shop": 5, "town_house": 5, "house": 2, "workshop": 1, "boarded": 1}, "gap": (2.6, 4), "behind": {"garage": 1, "shed": 2}},
    "hospital": {"every": (90, 100), "plans": {"flats": 3, "town_house": 3, "office": 1, "boarded": 1}, "gap": (4, 9), "behind": {"garage": 1}},
    "fourth_district": {"every": (84, 76), "plans": {"flats": 8, "shop": 1, "town_house": 1}, "gap": (5, 10), "behind": {"garage": 3, "shed": 2}},
    "echo_yards": {"every": (110, 74), "plans": {"garage": 5, "workshop": 3, "log_house": 2, "barn": 1, "boarded": 0.5}, "gap": (4, 12), "behind": {"shed": 4, "garage": 1}},
    "lower_town": {"every": (70, 62), "plans": {"log_house": 4, "town_house": 3, "house": 2, "workshop": 2, "shop": 1, "boarded": 1}, "gap": (2.6, 6), "behind": {"garage": 1, "shed": 3}},
    "works": {"every": (140, 96), "plans": {"workshop": 4, "barn": 2, "office": 1, "garage": 2}, "gap": (6, 14), "behind": {"shed": 2}},
    "new_blocks": {"every": (88, 80), "plans": {"flats": 9, "shop": 1, "office": 0.5}, "gap": (6, 12), "behind": {"garage": 2}},
    # the southern city: stone and brick, the oldest streets of the land
    "avenue": {"every": (66, 70), "plans": {"town_house": 5, "shop": 2, "office": 1, "boarded": 1}, "gap": (2.6, 4), "behind": {"garage": 1, "shed": 1}, "main": {"town_house": 5, "shop": 3, "office": 2, "boarded": 0.7}},
    "pipes": {"every": (68, 56), "plans": {"cottage": 4, "log_house": 4, "house": 2, "boarded": 1}, "gap": (2.6, 5), "behind": {"shed": 4}},
    "garrison": {"every": (130, 120), "plans": {"flats": 5, "garage": 2, "workshop": 2, "office": 0.7}, "gap": (5, 12), "behind": {"garage": 2}},
    "theatre": {"every": (90, 74), "plans": {"town_house": 5, "shop": 2, "office": 1.2, "flats": 1, "boarded": 1}, "gap": (2.6, 6), "behind": {"garage": 1}},
    "bakers_quarter": {"every": (66, 58), "plans": {"town_house": 4, "house": 3, "workshop": 2, "shop": 2, "boarded": 1}, "gap": (2.6, 4), "behind": {"shed": 3, "garage": 1}},
    "station": {"every": (130, 76), "plans": {"workshop": 3, "barn": 2, "town_house": 2, "shop": 1, "boarded": 1}, "gap": (4, 10), "behind": {"shed": 1, "garage": 1}},
}
VILLAGE = {"plans": {"log_house": 5, "cottage": 4, "house": 1}, "behind": {"barn": 1, "shed": 4}}
# What stands once, at a fixed spot: plan, where, turn, and the ground around it that stays free (west, north, east, south).
# Streets end there, houses keep away
LARGE = {
    "hospital": [("hospital", 510, 895, 0, (8, 6, 24, 6))],
    "market": [("market_hall", 310, 890, 0, (16, 12, 16, 12))],
    "works": [("factory", 118, 1566, 0, (14, 8, 20, 8))],
    "avenue": [("town_hall", 62, 2760, 2, (30, 8, 5, 8))],
    "garrison": [("barracks", 162, 2740, 0, (8, 4, 12, 4)), ("barracks", 358, 2740, 2, (12, 4, 8, 4)), ("barracks", 260, 2656, 1, (4, 8, 4, 10))],
    "theatre": [("theatre", 262, 2968, 2, (26, 6, 8, 6))],
    "station": [("railway_station", -66, 3030, 0, (26, 6, 16, 6))],
}
# What stands in those yards, measured from the middle of the house as it lies on the land: kind, x, z, size, height
YARDS = {
    "hospital": [("van", 18, -16, (2.2, 5.0), 2.3), ("van", 23, -15, (2.2, 5.0), 2.3), ("van", 19, 17, (2.2, 5.0), 2.3), ("stretcher", 13, -5, (0.7, 2.0), 0.6), ("stretcher", 14, 6, (0.7, 2.0), 0.6), ("bins", -12, 12, (1.0, 3.0), 1.2)],
    "market_hall": [("counter", x, z, (1.1, 4.0), 1.05) for x in (17.5, 22.5, -17.5, -23) for z in (-16, -8, 8, 16)] + [("crates", 20, -22, (1.6, 1.4), 1.2), ("crates", -20, 22, (1.6, 1.4), 1.2)],
    "factory": [("truck", 24, -14, (2.6, 7.0), 2.8), ("crates", 17, 9, (2.4, 1.8), 1.4), ("crates", 17, 13, (2.4, 1.8), 1.4), ("coal_heap", -20, -20, (4.0, 3.0), 1.0), ("drums", -17, 4, (0.8, 1.6), 0.9)],
    "town_hall": [("street_bench", -20, -10, (0.6, 2.4), 0.5), ("street_bench", -20, 10, (0.6, 2.4), 0.5), ("lamp_post", -24, 0, (0.3, 0.3), 5.0)],
    "theatre": [("street_bench", -22, -9, (0.6, 2.4), 0.5), ("street_bench", -22, 9, (0.6, 2.4), 0.5), ("lamp_post", -26, -4, (0.3, 0.3), 5.0), ("lamp_post", -26, 4, (0.3, 0.3), 5.0)],
    "railway_station": [("street_bench", -14, z, (0.6, 2.4), 0.5) for z in (-18, -8, 8, 18)] + [("lamp_post", -18, -12, (0.3, 0.3), 5.0), ("lamp_post", -18, 12, (0.3, 0.3), 5.0), ("suitcases", -12, 4, (1.2, 0.9), 0.8), ("bus", 17, 8, (2.6, 9.0), 3.0)],
}
CITIES = {"ostrel": 4711, "studyonsk": 4712}
CUTS = [2190, 3200]     # the land may be cut there one day, so nothing lies across (docs/CITIES.md)
QUARTER = {"avenue": "ave", "pipes": "pip", "garrison": "gar", "theatre": "the", "bakers_quarter": "bak", "station": "sta", "upper_town": "old", "park": "prk", "market": "mkt", "hospital": "hos", "fourth_district": "fou", "echo_yards": "yar", "lower_town": "low", "works": "wrk", "new_blocks": "new"}


# The optional places of the story (`optional` in its file), by hand. All measured from the middle of the place.
# area: what its blocks may cover, at most 100 m each way, or a cut goes through it. houses: plan, x, z, quarter turns, name.
# way: a lane from the next road (on the land). things: kind, x, z, size, height, blocks, more. fences: from, to.
RAIL = -0.2187      # the railway's angle at the halt
def _rail(m, off=0.0): return (r3(m * math.cos(RAIL) - off * math.sin(RAIL)), r3(m * math.sin(RAIL) + off * math.cos(RAIL)))
def r3(v): return round(v, 3)
OPTIONAL = {
    "halt": {"areas": [(-50, -40, 48, 58), (48, -40, 130, 5), (130, -56, 201, -12), (201, -74, 270, -30)], "way": [(463, 679), (463, 662)],
        "houses": [("cottage", -17, 34, 3, "Railway halt"), ("garage", 16, 30, 3, "Goods shed")],
        "things": [("rails", *_rail(m + 6), (12.0, 3.2), 0.16, "none", {"turn": RAIL}) for m in range(-48, 264, 12)]
            + [("platform", *_rail(0, 4.2), (84.0, 4.4), 0.06, "none", {"turn": RAIL})]
            + [("wagon", *_rail(m), (16.0, 2.9), 3.7, "both", {"turn": RAIL, "light": True}) for m in (-34, -17, 0, 17, 34)]
            + [("lamp_post", *_rail(m, 7.4), (0.3, 0.3), 5.0, "walk", {}) for m in (-30, 0, 30)]
            + [("street_bench", *_rail(m, 7.0), (2.0, 0.6), 0.5, "walk", {"turn": RAIL}) for m in (-22, 10)] + [("suitcases", *_rail(-9, 4.5), (1.2, 0.9), 0.8, "walk", {})]},
    "allotments": {"areas": [(-88, -48, -28, 48), (-28, -48, 14, 48)], "way": [(-460, 1103), (-556, 1103)],
        "houses": [("cottage", x, z, 1 if z < 0 else 3, "Garden hut") for x in (-74, -57, -40, -23, -6) for z in (-12, 18)] + [("cottage", -66, -36, 1, "Garden hut"), ("cottage", -40, -36, 1, "Garden hut")],
        "things": [("tree", x, z, (0.6, 0.6), 5.0, "walk", {}) for x in (-82, -65, -48, -31, -14) for z in (-20, 27, 38)],
        "fences": [((x, a), (x, a + 14)) for x in (-65.5, -48.5, -31.5, -14.5) for a in (22,)]},
    "graveyard": {"areas": [(-32, -48, 48, 48)], "way": [(699, 1387), (670, 1387)],
        "houses": [("chapel", 14, 7, 0, "Chapel")],
        "things": [("grave", -28 + 3.0 * i, z, (0.9, 2.0), 1.05, "none", {}) for z in (-30, -24, -18, -12) for i in range(9 if z < -12 else 0, 0, -1)]
            + [("grave", 6 + 3.0 * (i % 9), -34 + 6 * (i // 9), (0.9, 2.0), 1.0, "none", {}) for i in range(27)]
            + [("grave", -28 + 3.0 * i, z, (0.9, 2.0), 0.9, "none", {}) for z in (18, 24, 30, 36) for i in range(1, 12)]
            + [("tree", x, z, (0.6, 0.6), 9.0, "walk", {}) for x, z in ((-22, 4), (-12, -4), (2, 26), (24, 22), (36, -20), (38, 30), (-28, 44))] + [("lamp_post", 24, 2, (0.3, 0.3), 5.0, "walk", {})],
        "fences": [((-31, -40), (44, -40)), ((-31, 42), (44, 42)), ((-31, -40), (-31, 42)), ((44, -40), (44, 1)), ((44, 13), (44, 42))]},
    "farm": {"areas": [(-48, -26, 48, 66)], "way": [(-552, 1666), (-548, 1690)],
        "houses": [("log_house", -32, -8, 0, "Farmhouse"), ("barn", 18, 12, 2, "Cow barn"), ("barn", 18, 32, 2, "Cow barn"), ("barn", 18, 52, 2, "Cow barn")],
        "things": [("truck", -8, 8, (2.6, 7.0), 2.8, "both", {}), ("drums", -14, 12, (0.8, 1.6), 0.9, "walk", {}), ("crates", 4, 22, (2.4, 1.8), 1.4, "both", {}), ("lamp_post", -4, 22, (0.3, 0.3), 5.0, "walk", {}), ("timber", -34, 8, (6.0, 1.6), 1.4, "both", {})],
        "fences": [((30, 3), (44, 3)), ((44, 3), (44, 60)), ((30, 60), (44, 60))]},
    "sawmill": {"areas": [(-48, -44, 48, 44)], "way": [(597, 2499), (600, 2474), (612, 2440)],
        "houses": [("workshop", 14, -16, 2, "Saw house"), ("barn", 14, 14, 2, "Drying shed"), ("cottage", -32, 26, 0, "Office"), ("barn", 38, -2, 1, "Drying shed")],
        "things": [("saw", -6, -14, (5.0, 1.4), 1.1, "walk", {})] + [("timber", x, z, (9.0, 2.6), 2.2, "both", {}) for x in (-36, -23) for z in (-36, -30, -24, -18, -12)] + [("timber", -20, 4, (2.6, 8.0), 1.6, "both", {}), ("timber", -26, 4, (2.6, 8.0), 2.0, "both", {}), ("truck", 0, 26, (2.6, 7.0), 2.8, "both", {}), ("lamp_post", -4, -4, (0.3, 0.3), 5.0, "walk", {}), ("drums", 24, -28, (0.8, 1.6), 0.9, "walk", {})]},
    "lookout": {"areas": [(-12, -24, 30, 24)], "way": [(592, 1892), (603, 1896)], "houses": [("garage", 16, -8, 2, "Ranger's hut")],
        "things": [("fire_tower", 2, 8, (4.4, 4.4), 14.0, "walk", {}), ("timber", 16, 3, (4.0, 1.4), 1.2, "both", {})]},
    "weather_station": {"areas": [(-34, -40, 34, -4)], "houses": [("cottage", -14, -20, 1, "Weather station"), ("cottage", 12, -20, 1, "Weather station")],
        "things": [("instruments", -2, -28, (0.9, 0.9), 1.7, "walk", {}), ("instruments", 2, -32, (0.9, 0.9), 1.7, "walk", {}), ("mast", 0, -36, (0.3, 0.3), 9.0, "walk", {}), ("lamp_post", -1, -12, (0.3, 0.3), 5.0, "walk", {})],
        "fences": [((-8, -38), (8, -38)), ((-8, -38), (-8, -28)), ((8, -38), (8, -28))]},
    "rest_home": {"areas": [(-46, -54, 46, 32)], "way": [(536, 3177), (538, 3152)], "houses": [("flats", 0, -26, 1, "Rest home"), ("workshop", -30, -4, 0, "Boiler house"), ("garage", 30, 0, 2, "Garage")],
        "things": [("chimney", -40, -14, (1.6, 1.6), 11.0, "walk", {}), ("coal_heap", -26, -16, (4.0, 3.0), 1.0, "walk", {}), ("van", 20, 8, (2.2, 5.0), 2.3, "both", {})]
            + [("street_bench", x, -14, (2.4, 0.6), 0.5, "walk", {}) for x in (-10, 10)] + [("lamp_post", x, -10, (0.3, 0.3), 5.0, "walk", {}) for x in (-6, 8)] + [("tree", x, z, (0.6, 0.6), 11.0, "walk", {}) for x, z in ((-40, -44), (-24, -48), (26, -46), (40, -40), (42, -20), (34, 22))]},
    "power_station": {"areas": [(-48, -50, 48, 44)], "houses": [("factory", 4, 24, 3, "Power station"), ("cottage", -36, -26, 0, "Watchman's house")],
        "things": [("chimney", 40, 32, (4.0, 4.0), 32.0, "both", {}), ("chimney", 40, 18, (4.0, 4.0), 32.0, "both", {}), ("coal_heap", -34, 32, (4.0, 3.0), 1.0, "walk", {}), ("coal_heap", -36, 26, (4.0, 3.0), 1.0, "walk", {}), ("truck", -34, 14, (2.6, 7.0), 2.8, "both", {}), ("generator", 36, 6, (2.4, 1.4), 1.5, "walk", {}), ("lamp_post", 8, 4, (0.3, 0.3), 5.0, "walk", {}), ("lamp_post", -20, 4, (0.3, 0.3), 5.0, "walk", {})],
        "fences": [((-47, -44), (-47, -4)), ((46, -4), (46, 40))]},
}


# By hand and after everything else, so that no other house gets another number.
ADDED = [("vlip_chapel", "chapel", (957, 1816), 0, "lipki", 0.35, "Chapel")]
POND = {"kind": "ice", "rect": [-440, 516, 26, 40]}      # Tikhaya's lake, frozen and under snow (dev/make_tales.py has the fisherman)


class Box:
    __slots__ = ("x0", "z0", "x1", "z1")

    def __init__(s, x0, z0, x1, z1): s.x0, s.z0, s.x1, s.z1 = min(x0, x1), min(z0, z1), max(x0, x1), max(z0, z1)
    def grown(s, m): return Box(s.x0 - m, s.z0 - m, s.x1 + m, s.z1 + m)
    def hits(s, o): return s.x0 < o.x1 and o.x0 < s.x1 and s.z0 < o.z1 and o.z0 < s.z1
    def within(s, o): return s.x0 >= o.x0 and s.x1 <= o.x1 and s.z0 >= o.z0 and s.z1 <= o.z1
    def list(s): return [r(s.x0), r(s.z0), r(s.x1 - s.x0), r(s.z1 - s.z0)]


def r(v):
    v = round(float(v), 2)
    return int(v) if v == int(v) else v


class Near:
    """What lies in which square of 32 m, so that asking for everything around costs little."""
    def __init__(s): s.all = {}

    def keys(s, b): return [(i, j) for i in range(int(b.x0 // 32), int(b.x1 // 32) + 1) for j in range(int(b.z0 // 32), int(b.z1 // 32) + 1)]

    def add(s, b):
        for k in s.keys(b): s.all.setdefault(k, []).append(b)

    def free(s, b): return not any(b.hits(o) for k in s.keys(b) for o in s.all.get(k, ()))


def far(p, a, b):
    """Metres from a point to a piece of road."""
    dx, dz = b[0] - a[0], b[1] - a[1]
    l = dx * dx + dz * dz
    t = max(0, min(1, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / l)) if l else 0
    return math.hypot(p[0] - a[0] - t * dx, p[1] - a[1] - t * dz)


def box_far(b, a, c):
    """How near a piece of road comes to a rectangle, 0 inside of it."""
    n = max(2, int(math.dist(a, c) / 1.0))
    best = 1e9
    for i in range(n + 1):
        x, z = a[0] + (c[0] - a[0]) * i / n, a[1] + (c[1] - a[1]) * i / n
        best = min(best, math.hypot(max(b.x0 - x, 0, x - b.x1), max(b.z0 - z, 0, z - b.z1)))
    return best


class City:
    def __init__(s, id, number):
        s.id, s.dice = id, random.Random(number)
        s.streets, s.plots, s.fences, s.props, s.houses, s.keep = [], [], [], [], Near(), []
        s.places, s.walk = [], WALK
        s.ground = []       # what isn't street or snow
        s.yards = []        # the free ground around what stands once
        s.count = {}

    def street(s, kind, width, points, quarter=""):
        for a, b in zip(points, points[1:]):
            if math.dist(a, b) > 1:
                s.streets.append({"kind": kind, "width": width, "from": [r(v) for v in a], "to": [r(v) for v in b], "quarter": quarter})

    def grid(s, q):
        rule, (x0, x1, z0, z1) = RULES[q["id"]], q["rect"]
        d = s.dice
        great = [t for t in s.streets if t["kind"] == "main"]

        def cuts(a, b, every):
            n = max(1, round((b - a) / every))
            return [a] + [a + (b - a) * i / n + d.uniform(-0.09, 0.09) * every for i in range(1, n)] + [b]
        for axis, vs, (a, b) in ((0, cuts(x0, x1, rule["every"][0]), (z0, z1)), (1, cuts(z0, z1, rule["every"][1]), (x0, x1))):
            for v in vs:
                edge = v in (x0, x1, z0, z1)
                start = None
                for i in range(int((b - a) / 5) + 2):
                    t = min(a + i * 5, b)
                    p = (v, t) if axis == 0 else (t, v)
                    # no second street right beside the great one or the edge of the next quarter
                    beside = any(far(p, g["from"], g["to"]) < 40 and abs(g["to"][axis] - g["from"][axis]) < abs(g["to"][1 - axis] - g["from"][1 - axis]) for g in great)
                    beside = beside or any(o["quarter"] != q["id"] and o["kind"] != "main" and far(p, o["from"], o["to"]) < 24 and abs(o["to"][axis] - o["from"][axis]) < 1 for o in s.streets)
                    last = i > (b - a) / 5
                    if (beside or last) and start is not None:
                        if t - start > 30:
                            s.street("street" if edge or d.random() < 0.6 else "lane", 6 if edge else 5, [(v, start), (v, t)] if axis == 0 else [(start, v), (t, v)], q["id"])
                        start = None
                    elif not beside and start is None and not last:
                        start = t

    def join(s, reach=50):
        """A street that ends shortly before another one goes on as far as that."""
        for t in s.streets:
            if t["kind"] == "main": continue
            k = 0 if t["from"][1] == t["to"][1] else 1
            v = t["from"][1 - k]
            for end, way in (("from", -1), ("to", 1)):
                e, best = t[end][k], None
                for o in s.streets:
                    if o is t: continue
                    (a, b), (c, d) = ((o["from"][k], o["from"][1 - k]), (o["to"][k], o["to"][1 - k]))
                    if min(b, d) - 3 <= v <= max(b, d) + 3 and abs(d - b) > 1:
                        u = a + (c - a) * max(0, min(1, (v - b) / (d - b)))
                        if -4 < (u - e) * way < reach and (best is None or (u - e) * way < (best - e) * way): best = u
                if best is not None and not any(p.hits(Box(*((min(e, best), v - 1, max(e, best), v + 1) if k == 0 else (v - 1, min(e, best), v + 1, max(e, best))))) for p in s.places + s.yards):
                    t[end][k] = r(best)

    def clear_places(s):
        """Streets end at a place that has its own; only the great road is led through by hand."""
        out = []
        for t in s.streets:
            k = 0 if t["from"][1] == t["to"][1] else 1
            parts = [(t["from"][k], t["to"][k])]
            for p in s.places + s.yards if t["kind"] != "main" else []:
                (lo, hi), (a, b) = ((p.x0, p.x1), (p.z0, p.z1)) if k == 0 else ((p.z0, p.z1), (p.x0, p.x1))
                if a - 4 < t["from"][1 - k] < b + 4:
                    parts = [q for x, y in parts for q in ((x, min(y, lo)), (max(x, hi), y)) if q[1] - q[0] > 25]
            for x, y in parts:
                e = {**t, "from": list(t["from"]), "to": list(t["to"])}
                e["from"][k], e["to"][k] = r(x), r(y)
                out.append(e)
        s.streets = out

    def fits(s, box, area, room):
        if not box.within(area) or not s.houses.free(box.grown(room)) or any(box.hits(k) for k in s.keep):
            return False
        return all(box_far(box, t["from"], t["to"]) >= t["width"] / 2 + s.walk for t in s.streets if box.grown(12).hits(Box(*t["from"], *t["to"])))

    def pick(s, plans):
        return s.dice.choices(list(plans), list(plans.values()))[0]

    def put(s, q, plan, x, z, turn, box, **more):
        s.count[q["id"]] = s.count.get(q["id"], 0) + 1
        p = {"id": "%s_%d" % (QUARTER[q["id"]], s.count[q["id"]]), "plan": plan, "at": [r(x), r(z)], "turn": turn}
        if s.dice.random() < 0.5 and PLANS[plan]["enter"]: p["mirror"] = True
        p.update(style=s.dice.randrange(4), number=s.dice.randrange(1 << 20), quarter=q["id"], **more)
        s.plots.append(p)
        s.houses.add(box)
        return p

    def along(s, q):
        rule, area, d = RULES[q["id"]], Box(q["rect"][0], q["rect"][2], q["rect"][1], q["rect"][3]), s.dice
        order = [t for t in s.streets if t["kind"] == "main" and Box(*t["from"], *t["to"]).grown(5).hits(area)] + [t for t in s.streets if t["quarter"] == q["id"]]
        order += [t for t in s.streets if t["quarter"] not in ("", q["id"]) and Box(*t["from"], *t["to"]).grown(8).hits(area)]
        rows = []
        for t in order:
            a, b = t["from"], t["to"]
            l = math.dist(a, b)
            u = ((b[0] - a[0]) / l, (b[1] - a[1]) / l)
            for side in (1, -1):
                n = (-u[1] * side, u[0] * side)
                # the front looks back at the street: a quarter turn that comes nearest
                turn = min(range(4), key=lambda k: (round(math.cos(k * math.pi / 2)) * n[0] + round(math.sin(k * math.pi / 2)) * n[1]))
                deep_x = turn % 2 == 0
                along, last = 1.0, None
                plans = rule.get("main", rule["plans"]) if t["kind"] == "main" else rule["plans"]
                while along < l and len(rows) < q.get("houses", 1e9):
                    done = False
                    names = {k: v for k, v in plans.items() if not (last and k == "boarded" and last[1] == "boarded")}
                    for plan in dict.fromkeys(s.pick(names) for _ in range(4)):
                        deep, wide = PLANS[plan]["size"]
                        w, h = (deep, wide) if deep_x else (wide, deep)
                        back = t["width"] / 2 + s.walk + d.choice((0.1, 0.1, 0.6, 1.5)) + deep / 2
                        lean = min(abs(u[0]), abs(u[1])) * wide / 2         # beside a road at an angle
                        x, z = a[0] + u[0] * (along + wide / 2) + n[0] * (back + lean), a[1] + u[1] * (along + wide / 2) + n[1] * (back + lean)
                        box = Box(x - w / 2, z - h / 2, x + w / 2, z + h / 2)
                        if along + wide > l + 4 or not s.fits(box, area, APART): continue
                        lost = q["lost"]
                        p = s.put(q, plan, x, z, turn, box, lost=lost)
                        rows.append((p, box, last[0] if last and along - last[2] < 9 else None))
                        last = (box, plan, along + wide)
                        along += wide + d.uniform(*rule["gap"])
                        done = True
                        break
                    if not done:
                        along += 2.0
        for p, box, before in rows:
            s.behind(q, rule, area, p, box, before)

    def park(s, q):
        """Woods with paths, and a flooded pitch where people skate under lamps. A Ferris wheel in a clearing."""
        x0, x1, z0, z1 = q["rect"]
        rink = Box(-205, 1262, -115, 1318)
        s.ground.append({"kind": "ice", "rect": [rink.x0, rink.z0, rink.x1 - rink.x0, rink.z1 - rink.z0]})
        for plan, x, z, turn in (("shop", -160, 1342, 3), ("workshop", -225, 1290, 0)):       # tea and skates, the changing hut
            w, h = PLANS[plan]["size"] if turn % 2 == 0 else PLANS[plan]["size"][::-1]
            s.put(q, plan, x, z, turn, Box(x - w / 2, z - h / 2, x + w / 2, z + h / 2), lost=q["lost"])

        def add(kind, x, z, size, high, blocks="walk"):
            b = Box(x - size[0] / 2, z - size[1] / 2, x + size[0] / 2, z + size[1] / 2)
            if not s.houses.free(b.grown(0.9)) or any(box_far(b, t["from"], t["to"]) < t["width"] / 2 + 1 for t in s.streets if b.grown(8).hits(Box(*t["from"], *t["to"]))): return
            s.props.append({"kind": kind, "at": [r(x), r(z)], "size": list(size), "height": high, "blocks": blocks})
            s.houses.add(b)
        for x in (-205, -175, -145, -115):
            for z in (rink.z0 - 2, rink.z1 + 2): add("lamp_post", x, z, (0.3, 0.3), 5.0)
        for x in (-190, -160, -130): add("street_bench", x, rink.z0 - 4, (2.4, 0.6), 0.5)
        clear = rink.grown(9)
        wheel = Box(-340, 1430, -300, 1470)
        d = s.dice
        near = Near()
        for _ in range(9000):
            x, z = d.uniform(x0 + 3, x1 - 9), d.uniform(z0 + 9, z1 - 3)
            t = Box(x - 0.3, z - 0.3, x + 0.3, z + 0.3)
            if clear.hits(t) or wheel.hits(t) or not near.free(t.grown(5.5)): continue
            near.add(t)
            add("tree", x, z, (0.6, 0.6), r(d.uniform(7, 13)))
        add("ferris_wheel", -320, 1450, (16, 6), 20)
        for x in (-329, -311): add("lamp_post", x, 1460, (0.3, 0.3), 5.0)
        for x in (-324, -316): add("street_bench", x, 1461, (2.4, 0.6), 0.5)

    def behind(s, q, rule, area, p, box, before):
        """A shed or a garage in the yard, a fence between neighbours, a tree."""
        d = s.dice
        out = ((-1, 0), (0, -1), (1, 0), (0, 1))[p["turn"]]         # away from the street
        cx, cz = (box.x0 + box.x1) / 2, (box.z0 + box.z1) / 2
        w, h = box.x1 - box.x0, box.z1 - box.z0
        corner = [(box.x0 if out[0] < 0 else box.x1, z) for z in (box.z0, box.z1)] if out[0] else [(x, box.z0 if out[1] < 0 else box.z1) for x in (box.x0, box.x1)]
        if d.random() < 0.75:
            c = corner[d.randrange(2)]
            for long in (10, 7, 4):
                f = Box(c[0], c[1], c[0] + out[0] * long, c[1] + out[1] * long)
                # it starts at the house and ends in the open, so everybody can always go around it
                past = Box(c[0] + out[0] * 0.4, c[1] + out[1] * 0.4, c[0] + out[0] * (long + 2), c[1] + out[1] * (long + 2)).grown(0.35)
                if s.houses.free(past) and all(box_far(f, t["from"], t["to"]) > t["width"] / 2 + 3 for t in s.streets if f.grown(12).hits(Box(*t["from"], *t["to"]))):
                    s.fences.append({"from": [r(c[0]), r(c[1])], "to": [r(c[0] + out[0] * long), r(c[1] + out[1] * long)], "plot": p["id"]})
                    s.houses.add(f.grown(0.2))
                    break
        for _ in range(3):
            what = s.pick(rule["behind"])
            size = PLANS[what]["size"] if what in PLANS else [2.6, 3.4]
            turn = d.randrange(4) if what in PLANS else 0
            sw, sh = size if turn % 2 == 0 else size[::-1]
            away, off = d.uniform(5, 14), d.uniform(-6, 6)
            x = cx + out[0] * (w / 2 + sw / 2 + away) + (off if not out[0] else 0)
            z = cz + out[1] * (h / 2 + sh / 2 + away) + (off if not out[1] else 0)
            b = Box(x - sw / 2, z - sh / 2, x + sw / 2, z + sh / 2)
            if s.fits(b, area, 1.8):
                if what in PLANS: s.put(q, what, x, z, turn, b, lost=q["lost"], yard=True)
                else:
                    s.props.append({"kind": "shed", "at": [r(x), r(z)], "size": size, "height": 2.4, "blocks": "both"})
                    s.houses.add(b)
                break
        if d.random() < 0.6:
            x, z = cx + out[0] * (w / 2 + d.uniform(3, 14)) + d.uniform(-6, 6), cz + out[1] * (h / 2 + d.uniform(3, 14)) + d.uniform(-6, 6)
            b = Box(x - 0.3, z - 0.3, x + 0.3, z + 0.3)
            if s.fits(b, area, 1.4):
                s.props.append({"kind": "tree", "at": [r(x), r(z)], "size": [0.6, 0.6], "height": r(d.uniform(6, 9)), "blocks": "walk"})
                s.houses.add(b)

    def furnish(s):
        """Lamp posts, bins, benches and cars that were left where they stood."""
        d = s.dice
        for t in s.streets:
            a, b = t["from"], t["to"]
            l = math.dist(a, b)
            u = ((b[0] - a[0]) / l, (b[1] - a[1]) / l)
            n = (-u[1], u[0])
            straight = min(abs(u[0]), abs(u[1])) < 0.02

            def at(m, o): return a[0] + u[0] * m + n[0] * o, a[1] + u[1] * m + n[1] * o

            def add(kind, m, o, along, across, height, blocks, **more):
                x, z = at(m, o)
                size = [along, across] if abs(u[0]) > abs(u[1]) else [across, along]
                e = max(size) / 2 if not straight else 0
                b_ = Box(x - (e or size[0] / 2), z - (e or size[1] / 2), x + (e or size[0] / 2), z + (e or size[1] / 2))
                others = [o_ for o_ in s.streets if o_ is not t and b_.grown(12).hits(Box(*o_["from"], *o_["to"]))]
                if not s.houses.free(b_.grown(0.9)) or any(b_.hits(k) for k in s.keep) or any(box_far(b_, o_["from"], o_["to"]) < o_["width"] / 2 + 1 for o_ in others): return
                s.props.append({"kind": kind, "at": [r(x), r(z)], "size": size, "height": height, "blocks": blocks, **more})
                s.houses.add(b_)
            edge = t["width"] / 2
            m = d.uniform(6, 20)
            side = 1
            while m < l - 4 and t["kind"] != "lane":
                add("lamp_post", m, side * (edge + 0.5), 0.3, 0.3, 5.0, "walk")
                side = -side
                m += d.uniform(30, 38) * (1 if t["kind"] == "main" else 1.3)
            m = d.uniform(10, 60)
            while m < l - 8:
                k = d.random()
                if k < 0.45:
                    turn = 0 if straight else round(math.atan2(u[1], u[0]) + (0 if abs(u[0]) > abs(u[1]) else -math.pi / 2), 3)
                    add("small_car", m, d.choice((-1, 1)) * (edge - 1.2), 4.0, 1.7, 1.5, "both", state=d.choice(("whole", "damaged", "damaged", "burnt")), turn=turn)
                elif k < 0.8: add("bins", m, d.choice((-1, 1)) * (edge + 1.3), 2.0, 0.9, 1.2, "walk")
                elif straight: add("street_bench", m, d.choice((-1, 1)) * (edge + 1.4), 2.0, 0.6, 0.5, "walk")
                m += d.uniform(18, 60)

    def cut(s, areas, most=100):
        """Blocks of at most about `most` metres that sleep and wake one by one (rules/places.gd). A cut goes along a street
        wherever it can. What still lies across it is taken away, a house only if there is no other way."""
        solid = []
        for p in s.plots:
            w, h = PLANS[p["plan"]]["size"] if p["turn"] % 2 == 0 else PLANS[p["plan"]]["size"][::-1]
            solid.append((Box(p["at"][0] - w / 2, p["at"][1] - h / 2, p["at"][0] + w / 2, p["at"][1] + h / 2).grown(0.9), 40, p))
        solid += [(Box(*f["from"], *f["to"]).grown(0.6), 2, f) for f in s.fences]
        for p in s.props:
            e = math.hypot(*p["size"]) / 2 if p.get("turn") else 0
            w, h = (e or p["size"][0] / 2), (e or p["size"][1] / 2)
            if p["blocks"] == "none": w = h = 0       # rails, a platform: they may hang over the edge of their block
            solid.append((Box(p["at"][0] - w, p["at"][1] - h, p["at"][0] + w, p["at"][1] + h).grown(0.6), 1, p))
        solid += [(k.grown(1), 10000, None) for k in s.keep]
        gone, blocks = [], []

        def split(b, mine):
            wide, long = b.x1 - b.x0, b.z1 - b.z0
            best = None
            for axis in (0, 1):
                lo, hi = (b.x0, b.x1) if axis == 0 else (b.z0, b.z1)
                if hi - lo <= most: continue
                spans = [((m.x0, m.x1) if axis == 0 else (m.z0, m.z1), c) for m, c, _ in mine]
                for v in range(math.ceil(lo) + 24, math.floor(hi) - 23):
                    cost = sum(c for (p, q), c in spans if p < v < q) + abs(v - (lo + hi) / 2) / (hi - lo) * 4 + (0 if (axis == 0) == (wide > long) else 3)
                    if best is None or cost < best[0]: best = (cost, axis, v)
            if best is None or best[0] > 5000:
                return blocks.append((b, len(mine)))
            _, axis, v = best
            left = []
            for m in mine:
                if (m[0].x0 < v < m[0].x1) if axis == 0 else (m[0].z0 < v < m[0].z1): gone.append(m[2])
                else: left.append(m)
            for part in ((Box(b.x0, b.z0, v, b.z1), Box(v, b.z0, b.x1, b.z1)) if axis == 0 else (Box(b.x0, b.z0, b.x1, v), Box(b.x0, v, b.x1, b.z1))):
                split(part, [m for m in left if m[0].hits(part)])
        for hole in s.places:               # what is a place of its own has a strip of open land around it
            parts = []
            for b in areas:
                if not b.hits(hole):
                    parts.append(b); continue
                z0, z1 = max(b.z0, hole.z0), min(b.z1, hole.z1)
                parts += [q for q in (Box(b.x0, b.z0, b.x1, max(b.z0, z0)), Box(b.x0, min(z1, b.z1), b.x1, b.z1), Box(b.x0, z0, max(b.x0, hole.x0), z1), Box(min(b.x1, hole.x1), z0, b.x1, z1)) if q.x1 - q.x0 > 16 and q.z1 - q.z0 > 16]
            areas = parts
        inside = set()
        for area in areas:
            mine = [m for m in solid if m[0].hits(area)]
            for m in mine:
                if m[0].grown(-0.5).within(area): inside.add(id(m[2]))
            split(area, [m for m in mine if id(m[2]) in inside or m[2] is None])
        lost = {id(m) for m in gone}
        for k in ("plots", "fences", "props"):
            before = getattr(s, k)
            after = [e for e in before if id(e) in inside and id(e) not in lost]
            print("  cut:", k, len(before), "->", len(after))
            setattr(s, k, after)
        s.blocks = [{"id": "%s_b%d" % (s.id[:3], i), "rect": b.list()} for i, (b, n) in enumerate(blocks) if n]
        sizes = sorted(max(b["rect"][2:]) for b in s.blocks)
        print(len(s.blocks), "blocks, the longest", sizes[-5:], "median", sizes[len(sizes) // 2])

    def write(s, about):
        path = os.path.join(DATA, "land", s.id + ".json")
        for i, p in enumerate(s.props): p["id"] = "%s_%s_%d" % (s.id[:3], p["kind"], i)
        with open(path, "w", encoding="utf-8") as f:
            f.write("{\n" + ",\n".join(json.dumps(k) + ": " + json.dumps(v) for k, v in about.items()))
            for k in ("ground", "streets", "blocks", "plots", "fences", "props"):
                f.write(",\n" + json.dumps(k) + ": [\n" + ",\n".join("  " + json.dumps(e) for e in getattr(s, k)) + "]")
            f.write("\n}\n")
        print("%s: %d houses, %d fences, %d things, %d pieces of street, %.0f KB" % (s.id, len(s.plots), len(s.fences), len(s.props), len(s.streets), os.path.getsize(path) / 1000))

    def picture(s, path, area, scale=3):
        from PIL import Image, ImageDraw
        im = Image.new("RGB", (int((area.x1 - area.x0) * scale), int((area.z1 - area.z0) * scale)), "#d8dcdc")
        g = ImageDraw.Draw(im)
        def at(p): return ((p[0] - area.x0) * scale, (p[1] - area.z0) * scale)
        for t in s.streets: g.line([at(t["from"]), at(t["to"])], "#8b8f92" if t["kind"] != "main" else "#5b5f62", int(t["width"] * scale))
        for k in s.blocks: g.rectangle([*at(k["rect"][:2]), *at((k["rect"][0] + k["rect"][2], k["rect"][1] + k["rect"][3]))], outline="#3060ff")
        for k in s.keep: g.rectangle([*at((k.x0, k.z0)), *at((k.x1, k.z1))], outline="#c03030")
        col = {"wood": "#7b6a4a", "plaster": "#c0a860", "brick": "#8a5040", "flat": "#8f897a", "shed": "#6a6258", "official": "#d0b040"}
        for p in s.plots:
            deep, wide = PLANS[p["plan"]]["size"]
            w, h = (deep, wide) if p["turn"] % 2 == 0 else (wide, deep)
            x, z = p["at"]
            g.rectangle([*at((x - w / 2, z - h / 2)), *at((x + w / 2, z + h / 2))], fill=col[PLANS[p["plan"]]["look"]], outline="#222")
            f = ((1, 0), (0, 1), (-1, 0), (0, -1))[p["turn"]]
            c = at((x + f[0] * w / 2, z + f[1] * h / 2)); g.ellipse([c[0] - 3, c[1] - 3, c[0] + 3, c[1] + 3], fill="#ffd040")
        for f in s.fences: g.line([at(f["from"]), at(f["to"])], "#403020", 2)
        for p in s.props:
            c = at(p["at"]); w, h = (max(1.5, v * scale / 2) for v in p["size"])
            g.rectangle([c[0] - w, c[1] - h, c[0] + w, c[1] + h], fill={"tree": "#2f6b3a", "small_car": "#b03030", "lamp_post": "#ffffff"}.get(p["kind"], "#505050"))
        im.save(path)


def city(land, where, only=()):
    c = City(where["id"], CITIES[where["id"]])
    quarters = [q for q in where["quarters"] if q["id"] in RULES and (not only or q["id"] in only)]
    broad = 11 if where["id"] == "studyonsk" else land["roads"]["main"]["width"]
    c.street("main", broad, land["roads"]["main"]["points"])
    if c.id == "ostrel":                # what the story has laid out by hand stays free: the square, Echo and Bondarnaya Street
        c.keep.append(Box(-32, 890, 28, 930))
        c.places = [Box(114, 1209, 296, 1311), Box(298, 1200, 402, 1450)]
    if c.id == "studyonsk":             # the tank yard and the parade ground
        c.keep.append(Box(205, 2690, 315, 2790))
    c.keep += c.places
    for q in quarters:
        for plan, x, z, turn, (w, n, e, s) in LARGE.get(q["id"], []):
            long = PLANS[plan]["size"] if turn % 2 == 0 else PLANS[plan]["size"][::-1]
            c.yards.append(Box(x - long[0] / 2 - w, z - long[1] / 2 - n, x + long[0] / 2 + e, z + long[1] / 2 + s))
    for q in quarters: c.grid(q)
    park = next((q for q in where["quarters"] if q["id"] == "park" and not only), None)
    if park:
        c.street("lane", 4, [(-400, 1372), (-60, 1372)], "park")
        c.street("lane", 4, [(-270, 1180), (-270, 1560)], "park")
        c.street("lane", 4, [(-400, 1245), (-60, 1245)], "park")
    c.clear_places()
    c.join()
    for q in quarters:
        for plan, x, z, turn, _ in LARGE.get(q["id"], []):
            w, h = PLANS[plan]["size"] if turn % 2 == 0 else PLANS[plan]["size"][::-1]
            c.put(q, plan, x, z, turn, Box(x - w / 2, z - h / 2, x + w / 2, z + h / 2), lost=q["lost"]).pop("mirror", None)
            for kind, dx, dz, size, high in YARDS.get(plan, []):
                c.props.append({"kind": kind, "at": [r(x + dx), r(z + dz)], "size": list(size), "height": high, "blocks": "both" if high > 1.3 and kind != "lamp_post" else "walk"})
    c.keep += c.yards
    for q in quarters: c.along(q)
    c.furnish()
    if park:
        c.park(park)
        quarters.append(park)
    whole = Box(min(q["rect"][0] for q in quarters), min(q["rect"][2] for q in quarters), max(q["rect"][1] for q in quarters), max(q["rect"][3] for q in quarters))
    # the great road is only this city's as far as it runs through it
    c.streets = [t for t in c.streets if Box(*t["from"], *t["to"]).hits(whole.grown(30))]
    c.cut([Box(q["rect"][0], q["rect"][2], q["rect"][1], q["rect"][3]) for q in quarters])
    c.write({"id": c.id, "name": where["name"], "rect": whole.list()})
    print({k: v for k, v in c.count.items()})
    return c, whole


def country(land, taken):
    """Villages along their roads, and single farmhouses. Each is a block or a few of its own."""
    c = City("country", 4713)
    c.walk = 4.2                        # a small front garden
    roads = land["roads"]
    c.street("main", roads["main"]["width"], roads["main"]["points"])
    for n in ("west_track", "east_track"):
        for k in ("points", "then"): c.street("lane", roads[n]["width"], roads[n][k], "country")
    for t in roads["lanes"].values(): c.street("lane", t["width"], t["points"], "country")
    areas = []
    for v in land["villages"]:
        (x, z), e = v["at"], v["radius"]
        area = Box(x - e, z - e, x + e, z + e)
        for line in CUTS:
            if area.z0 < line + 8 < area.z1 and z > line: area.z0 = line + 8
            if area.z0 < line - 8 < area.z1 and z < line: area.z1 = line - 8
        long = sum(max(0, math.dist(t["from"], t["to"])) * sum(area.x0 < t["from"][0] + (t["to"][0] - t["from"][0]) * i / 50 < area.x1 and area.z0 < t["from"][1] + (t["to"][1] - t["from"][1]) * i / 50 < area.z1 for i in range(50)) / 50 for t in c.streets)
        if long < 60:                   # no road goes through it: it gets one from the nearest
            t = min(c.streets, key=lambda t: far(v["at"], t["from"], t["to"]))
            l = math.dist(t["from"], t["to"])
            u = max(0, min(1, sum((v["at"][k] - t["from"][k]) * (t["to"][k] - t["from"][k]) for k in (0, 1)) / l / l))
            on = [t["from"][k] + (t["to"][k] - t["from"][k]) * u for k in (0, 1)]
            way = [v["at"][k] - on[k] for k in (0, 1)]
            n = math.hypot(*way) or 1
            end = [v["at"][k] + way[k] / n * e * 0.8 for k in (0, 1)]
            c.street("lane", 4, [on, end], v["id"])
            long += min(n + e * 0.8, e * 1.8)
        gap = max(3, long * 2 / v["houses"] - 14)
        RULES[v["id"]] = {**VILLAGE, "gap": (gap * 0.5, gap * 1.1)}
        QUARTER[v["id"]] = "v" + v["name"][:3].lower()
        q = {"id": v["id"], "lost": v["lost"], "houses": v["houses"], "rect": [area.x0, area.x1, area.z0, area.z1]}
        c.along(q)
        areas.append(area)
    for o in land["optional"]:
        how, (ox, oz) = OPTIONAL[o["id"]], o["at"]
        QUARTER[o["id"]] = "o" + o["id"][:3]
        areas += [Box(ox + a, oz + b, ox + e, oz + f) for a, b, e, f in how["areas"]]
        if "way" in how: c.street("lane", 4, how["way"], o["id"])
        solid = Near()
        for plan, x, z, turn, called in how["houses"]:
            w, h = PLANS[plan]["size"] if turn % 2 == 0 else PLANS[plan]["size"][::-1]
            box = Box(ox + x - w / 2, oz + z - h / 2, ox + x + w / 2, oz + z + h / 2)
            on = [t for t in c.streets if box_far(box, t["from"], t["to"]) < t["width"] / 2 + 1]
            if on or not solid.free(box.grown(1.3)): print("  WRONG:", o["id"], called, "stands", "on a road" if on else "in another house")
            solid.add(box)
            c.put({"id": o["id"]}, plan, ox + x, oz + z, turn, box, lost=o["lost"], called=called)
        for kind, x, z, size, high, blocks, more in how["things"]:
            b = Box(ox + x - size[0] / 2, oz + z - size[1] / 2, ox + x + size[0] / 2, oz + z + size[1] / 2)
            if not more.get("turn") and (not solid.free(b.grown(0.3)) or blocks != "none" and any(box_far(b, t["from"], t["to"]) < t["width"] / 2 for t in c.streets)): print("  WRONG:", o["id"], kind, "at", (x, z), "has no room")
            c.props.append({"kind": kind, "at": [r(ox + x), r(oz + z)], "size": list(size), "height": high, "blocks": blocks, **more})
            if not more.get("turn"): solid.add(b)
        for a, b in how.get("fences", []):
            c.fences.append({"from": [r(ox + a[0]), r(oz + a[1])], "to": [r(ox + b[0]), r(oz + b[1])], "plot": o["id"]})
    d = c.dice
    left = []
    for f in land["farmhouses"]:
        (x, z), way = f["at"], f["facing_way"]
        to = (way[0] - x, way[1] - z)
        turn = max(range(4), key=lambda k: round(math.cos(k * math.pi / 2)) * to[0] + round(math.sin(k * math.pi / 2)) * to[1])
        plan = d.choice(("log_house", "log_house", "cottage", "house"))
        w, h = PLANS[plan]["size"] if turn % 2 == 0 else PLANS[plan]["size"][::-1]
        first = z
        # one that lies on a line where the land may be cut goes to one side of it
        for e, z in [(e, first + by) for by in (0, -42, 42, -60, 60) for e in (34, 26, 20)]:
            area, box = Box(x - e, z - e, x + e, z + e), Box(x - w / 2, z - h / 2, x + w / 2, z + h / 2)
            if c.fits(box, area, APART) and not any(area.hits(b) for b in areas + taken) and not any(area.z0 < k < area.z1 for k in CUTS): break
        else:
            left.append(f["id"]); continue
        RULES[f["id"]], QUARTER[f["id"]] = VILLAGE, f["id"].replace("farm_", "f")
        q = {"id": f["id"], "lost": f["lost"]}
        p = c.put(q, plan, x, z, turn, box, lost=f["lost"])
        c.behind(q, VILLAGE, area, p, box, None)
        areas.append(area)
    if left: print("  no room for", left)
    c.cut(areas)
    for i, plan, (x, z), turn, quarter, lost, called in ADDED:
        w, h = PLANS[plan]["size"] if turn % 2 == 0 else PLANS[plan]["size"][::-1]
        if not c.houses.free(Box(x - w / 2, z - h / 2, x + w / 2, z + h / 2).grown(2)): print("  WRONG:", i, "stands in something else")
        c.plots.append({"id": i, "plan": plan, "at": [x, z], "turn": turn, "style": 0, "number": 1, "quarter": quarter, "lost": lost, "called": called})
    c.ground.append(POND)
    print({k: v for k, v in c.count.items() if not k.startswith("farm")})
    c.write({"id": c.id, "name": "The country", "rect": [-1200, 0, 2400, 3800]})
    return c


def main():
    args = sys.argv[1:]
    picture = args[args.index("--picture") + 1] if "--picture" in args else ""
    land = json.load(open(args[0], encoding="utf-8"))
    only = [a for a in args[1:] if a in RULES]
    taken = [Box(114, 1209, 296, 1311), Box(298, 1200, 402, 1450)]
    for where in land["cities"]:
        c, whole = city(land, where, only)
        taken += [Box(q["rect"][0], q["rect"][2], q["rect"][1], q["rect"][3]) for q in where["quarters"]]
        if picture: c.picture(picture.replace(".png", "_%s.png" % where["id"]), whole.grown(20), 2)
    c = country(land, taken)
    if picture: c.picture(picture.replace(".png", "_country.png"), Box(-1200, 0, 1200, 3800), 0.8)


if __name__ == "__main__":
    main()
