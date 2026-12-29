#!/usr/bin/env python3
"""Writes map 1, the whole beginning in one scene: the road, OP North, the drive, Ostrel, the walk and the defence of OP Echo.
What stands and happens in the places comes from make_day.py and make_echo.py, the lines for between them from here.
Writes dead_ground/data/scenes/first_night.json and .words.json, and the scenario for Defilade with its land in the format of
The Scenario Box (dead_ground_missions/scenarios/first_night.json). Change it here, not in the .json.

    python3 dev/make_first_night.py            # as the table PLACES says
    python3 dev/make_first_night.py --moved    # each place where the scenario has it now, after somebody moved it in an editor

Metres from the middle of the map, x to the east, z to the south. Everything of a place is measured from that place's origin:
move the origin or turn the place by 90, 180 or 270 degrees, and all of it comes along. The roads between them follow, always
square to the map.
"""
import copy
import json
import math
import pathlib
import random
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import closing
import make_day as day_
import make_echo as echo_
import posts

ROOT = pathlib.Path(__file__).resolve().parent.parent
SCENES = ROOT / "dead_ground/data/scenes"
MISSIONS = ROOT / "dead_ground_missions"
MISSION = MISSIONS / "scenarios/first_night.json"
P, H = 3.142, 1.571
MOVED = "--moved" in sys.argv

# ---------------------------------------------------------------- the places

# at: where its origin lies on the map. turn: 0, 90, 180 or 270 degrees, to the right. box: its outline, [x, z, wide, deep] from the origin
PLACES = dict(
    op_north=dict(name="OP North", at=[-150, -480], turn=0, box=[-260, -44, 380, 84]),
    flash=dict(name="Where a car flashes its lights", at=[100, -400], turn=0, box=[-14, -14, 28, 28]),
    mast=dict(name="The dark post across the valley", at=[420, -330], turn=0, box=[-12, -12, 24, 24]),
    ditch=dict(name="The car in the ditch", at=[170, -200], turn=0, box=[-20, -8, 40, 60]),
    field_stop=dict(name="The stop in the fields", at=[30, -200], turn=0, box=[-14, -14, 28, 28]),
    ostrel=dict(name="Ostrel", at=[-90, 140], turn=0, box=[-34, -118, 474, 250]),
    op_echo=dict(name="OP Echo", at=[460, 274.5], turn=0, box=[-116, -50, 206, 100]))
if MOVED and MISSION.exists():
    now = json.loads(MISSION.read_text(encoding="utf-8"))["places"]
    for name_, place in PLACES.items():
        if name_ in now:
            place["at"] = now[name_]["at"]

KEPT = {}                       # with --moved: what somebody drew or moved of the land stays, except the roads, which follow the places
if MOVED and MISSION.exists():
    KEPT = {k: v for k, v in json.loads(MISSION.read_text(encoding="utf-8"))["map"].get("country", {}).items() if k not in ("roads", "starts")}

# where each of the two old scenes has the origin of a place, in its own metres
DAY = [("op_north", (-40, -200), lambda x, z: z < -160 and x < 90), ("ostrel", (-40, -40), lambda x, z: True)]
ECHO = [("op_echo", (0, 0), lambda x, z: True)]


def r2(v):
    v = round(v, 3)
    return int(v) if v == int(v) else v


def put(place, x, z):
    """A point of a place, measured from its origin, on the map."""
    for _ in range(PLACES[place]["turn"] // 90 % 4):
        x, z = -z, x
    return [r2(x + PLACES[place]["at"][0]), r2(z + PLACES[place]["at"][1])]


def put_rect(place, r):
    (x0, z0), (x1, z1) = put(place, r[0], r[1]), put(place, r[0] + r[2], r[1] + r[3])
    return [min(x0, x1), min(z0, z1), r2(abs(x1 - x0)), r2(abs(z1 - z0))]


def turned(place, a):
    a += math.radians(PLACES[place]["turn"])
    return r2(a if a <= P else a - 2 * math.pi)


class From:
    """Takes things out of one of the old scenes: every place in them in the old metres becomes one on the map."""
    POINTS = {"at", "from", "to", "before", "inside", "round", "round_far", "stands", "sits", "turns", "walk", "by", "points", "away", "groups_stand", "places", "along", "leave", "box"}
    WORDS = {"noise", "sound"}

    def __init__(self, frame, ids=()):
        self.frame, self.ids = frame, dict(ids)

    def place(self, x, z):
        return next((name, o) for name, o, there in self.frame if there(x, z))

    def point(self, p):
        name, o = self.place(p[0], p[1])
        return put(name, p[0] - o[0], p[1] - o[1])

    def rect(self, r):
        name, o = self.place(r[0] + r[2] / 2, r[1] + r[3] / 2)
        return put_rect(name, [r[0] - o[0], r[1] - o[1], r[2], r[3]])

    def points(self, v):
        if isinstance(v, dict):
            return {k: self.points(x) for k, x in v.items()}
        if isinstance(v, list) and len(v) == 2 and all(isinstance(n, (int, float)) for n in v):
            return self.point(v)
        if isinstance(v, list):
            return [self.points(x) for x in v]
        return self.ids.get(v, v) if isinstance(v, str) else v

    def __call__(self, v, turn_by=None):
        if isinstance(v, list):
            return [self(x, turn_by) for x in v]
        if isinstance(v, str):
            return self.ids.get(v, v)
        if not isinstance(v, dict):
            return v
        here = next((v[k] for k in ("at", "from", "rect") if isinstance(v.get(k), list) and len(v[k]) > 1 and all(isinstance(n, (int, float)) for n in v[k][:2])), None)
        turn_by = self.place(here[0], here[1])[0] if here else turn_by
        out = {}
        for k, x in v.items():
            if k == "rect":
                out[k] = self.rect(x)
            elif k == "near" and len(x) == 3 and isinstance(x[0], (int, float)):
                out[k] = self.point(x[:2]) + [x[2]]
            elif k in ("near", "person_at"):
                out[k] = [self.ids.get(x[0], x[0]), self.point(x[1]), x[2]]
            elif k in self.WORDS:
                out[k] = [x[0]] + self.point(x[1:])
            elif k in ("facing", "look_to", "turn") and isinstance(x, (int, float)):
                out[k] = turned(turn_by or self.frame[-1][0], x)
            elif k in self.POINTS and isinstance(x, (list, dict)) and not (isinstance(x, dict) and "at" in x):
                out[k] = self.points(x)
            else:
                out[k] = self(x, turn_by)
            if k in self.ids:           # an id may be a key as well
                out[self.ids[k]] = out.pop(k)
        return out


day, eve = copy.deepcopy(day_.scene), copy.deepcopy(echo_.eve)
words_day, words_eve = (json.loads((SCENES / f"{n}.words.json").read_text(encoding="utf-8")) for n in ("day_before", "echo_eve"))

# ---------------------------------------------------------------- what both have under the same name

FAR_OFF = {"house_2", "house_4", "house_5"}                 # stood where the road from Ostrel now runs, or beyond it
ids = {f"house_{i + 1}": f"echo_house_{i + 1}" for i in range(9)}
ids.update({f"lamp_{i + 1}": f"echo_lamp_{i + 1}" for i in range(9)}, empty_1="echo_empty_1")
ids.update({f"tent_{i + 1}": f"echo_tent_{i + 1}" for i in range(9)})
D = From(DAY, dict(echo_1="south_1", echo_2="south_2"))
E = From(ECHO, ids)

# ---------------------------------------------------------------- roads

# Between OP North and Ostrel the players drive themselves: 1.2 km. What lies on it is counted from the barrier of OP North
north, corner = put("op_north", 0, 0), put("ostrel", 0, 0)
DRIVE = dict(b1=[north[0], north[1] + 80], b2=[north[0] + 400, north[1] + 80], b3=[north[0] + 400, corner[1] - 340], b4=[corner[0], corner[1] - 340])
points = D.points(day["roads"]["points"])
points.update({k: [r2(x), r2(z)] for k, (x, z) in DRIVE.items()})
points["echo_gate"] = put("op_echo", -42, -4.5)
points["echo"] = [points["bend"][0], points["echo_gate"][1]]       # where one turns off to Echo
points["far_south"] = [points["echo"][0], points["echo"][1] + 125]
ways = [w for w in day["roads"]["ways"] if (w["from"], w["to"]) != ("north", "corner")]
i = 1
for a, b, speed in (("north", "b1", 12), ("b1", "b2", 13), ("b2", "b3", 13), ("b3", "b4", 13), ("b4", "corner", 12), ("echo", "echo_gate", 9), ("echo", "far_south", 11)):
    ways.insert(i, {"from": a, "to": b, "speed": speed})
    i += 1
# a place that was moved may not lie square to its neighbour any more: then the road takes a corner
for w in list(ways):
    (x0, z0), (x1, z1) = points[w["from"]], points[w["to"]]
    if abs(x0 - x1) > 0.01 and abs(z0 - z1) > 0.01:
        between = f"{w['from']}_{w['to']}"
        points[between] = [x1, z0]
        ways[ways.index(w):ways.index(w) + 1] = [dict(w, to=between), dict(w, **{"from": between})]
# where two roads meet in a corner nobody stops for the others, so both get a wide bend with a line of their own
MARKS = dict(points)
BENDS = []


def bend(n, wide=13, before=24):
    (x, z), (a, b) = points.pop(n), [w for w in ways if n in (w["from"], w["to"])]
    ends = []
    for w in (a, b):
        other = points[w["from"] if w["to"] == n else w["to"]]
        long = math.dist(other, (x, z))
        ends.append(((other[0] - x) / long, (other[1] - z) / long))
    for w, (dx, dz), tail in ((a, ends[0], "_a"), (b, ends[1], "_b")):
        points[n + tail] = [r2(x + dx * before), r2(z + dz * before)]
        w["to" if w["to"] == n else "from"] = n + tail
    (ax, az), (bx, bz) = ends
    mid = (x + (ax + bx) * wide, z + (az + bz) * wide)
    arc = []
    for k in range(7):
        t = k / 6 * H
        arc.append([r2(mid[0] - bx * wide * math.cos(t) - ax * wide * math.sin(t)), r2(mid[1] - bz * wide * math.cos(t) - az * wide * math.sin(t))])
    ways.insert(ways.index(a) + 1, {"from": n + "_a", "to": n + "_b", "speed": 7, "by": arc})
    BENDS.append((ends, (x, z), wide))


corners = [n for n in points if sorted(n in (w["from"], w["to"]) for w in ways).count(True) == 2 and len({points[w["to"] if w["from"] == n else w["from"]][k] == points[n][k] for w in ways if n in (w["from"], w["to"]) for k in (0,)}) == 2]
town_ways = [dict(w) for w in ways]
for n in corners:
    bend(n)
LINE = [north] + [MARKS[k] for k in ("b1", "b2", "b3", "b4", "corner")]


def on_drive(metres):
    """So many metres from the barrier of OP North, along the road."""
    for a, b in zip(LINE, LINE[1:]):
        long = math.dist(a, b)
        if metres <= long:
            return [r2(a[0] + (b[0] - a[0]) * metres / long), r2(a[1] + (b[1] - a[1]) * metres / long)]
        metres -= long
    return LINE[-1]


def strip(a, b, half):
    (x0, z0), (x1, z1) = a, b
    return [r2(min(x0, x1) - half), r2(min(z0, z1) - half), r2(abs(x1 - x0) + 2 * half), r2(abs(z1 - z0) + 2 * half)]


SIZE = [-430, -540, 560, 430]
LAKE = dict(points=[[344, -372], [344, -270]], width=70)       # in the valley, west of the dark post
LAKE_ICE = [dict(kind="ice", rect=r, land=True) for r in ([309, -372, 70, 102], [318, -396, 52, 24], [318, -270, 52, 24])]
IN_TOWN = {("north", "east_end"), ("corner", "cross"), ("cross", "square"), ("square", "bend"), ("bend", "echo"), ("cross", "up"), ("cross", "down")}
ground = [dict(kind="grass", rect=[SIZE[0], SIZE[1], SIZE[2] - SIZE[0], SIZE[3] - SIZE[1]], land=True)]
ground += LAKE_ICE
ground += [D(g) for g in day["ground"][1:3]] + [E(g) for g in eve["ground"] if g["kind"] == "yard"]
ground += [dict(kind="pavement", rect=strip(MARKS[w["from"]], MARKS[w["to"]], 7), land=True) for w in town_ways if (w["from"], w["to"]) in IN_TOWN]
ground += [dict(kind="pavement", rect=strip(put("ostrel", 0, -118), corner, 7), land=True), dict(kind="pavement", rect=put_rect("op_echo", [-130, -11.5, 96, 14]), land=True)]
# `land`: in Defilade the map has it by itself, drawn in the scenario. What lies beside the roads, too: plates of ours there
# hid the game's road and showed as squares of another snow (real game, 29 December 2026)
ground += [dict(kind="road", rect=strip(MARKS[w["from"]], MARKS[w["to"]], 3.6), land=True) for w in town_ways]
for ((ax, az), (bx, bz)), (x, z), wide in BENDS:           # the inside of a bend
    ground.append(dict(kind="road", rect=strip((x + (ax + bx) * 3.6, z + (az + bz) * 3.6), (x + (ax + bx) * wide * 0.62, z + (az + bz) * wide * 0.62), 0), land=True))
ground += [dict(kind="road", rect=put_rect("op_echo", [-42, -8.1, 10, 7.2]), land=True), dict(kind="road", rect=put_rect("op_echo", [32, 8.5, 58, 7]), land=True)]

# ---------------------------------------------------------------- the land around it

# woods: x, z, wide, deep. The mission has them as woods of the map, the Yard only the trees that one can see from the road
WOODS = dict(
    north=[-20, -526, 262, 112], between=[-62, -386, 298, 172], south=[-60, -186, 292, 122], west=[-310, -384, 203, 200], town_west=[-262, -170, 146, 190],
    echo_north=[384, 92, 156, 102], echo_south=[384, 336, 150, 74], birches=[-404, -470, 36, 17],
    far_north=[-700, -700, 1400, 150], far_west=[-700, -540, 262, 1240], far_east=[570, -540, 130, 1240], far_south=[-430, 440, 990, 240])
dice = random.Random(41)
trees = []
road_rects = [g["rect"] for g in ground if g["kind"] == "road"]


def off(r, x, z):
    return math.hypot(max(r[0] - x, 0, x - r[0] - r[2]), max(r[1] - z, 0, z - r[1] - r[3]))


boxes = [put_rect(n, p["box"]) for n, p in PLACES.items() if n not in ("ditch", "flash", "field_stop")]
open_spots = [put_rect("ditch", [-9, 0, 18, 12]), put_rect("ditch", [-12, 38, 14, 14]), put_rect("field_stop", [-9, 2, 18, 10])]
for name_, (x, z, w, d) in WOODS.items():
    if name_.startswith("far_"):
        continue
    for _ in range(int(w * d / 62)):
        at = [round(x + dice.random() * w, 1), round(z + dice.random() * d, 1)]
        far = min(off(r, *at) for r in road_rects)
        if 5.5 < far < 30 and dice.random() < 1.15 - far / 34 and min(off(r, *at) for r in open_spots) > 1.5 and all(off(r, *at) > 1 for r in boxes) and all(math.dist(at, t) > 3.6 for t in trees):
            trees.append(at)
x, z, w, d = WOODS["birches"]          # inside of a place, where the others leave room
trees += [[r2(x + 3 + k % 6 * 6 + (k * 7 % 5) * 0.5), r2(z + 5.5 + k // 6 * 6 + (k * 3 % 4) * 0.6)] for k in range(12)]
# what stands along the drive: stakes, what the plough left, a power line. Nothing of it in the places, in the bends, or where one stops
beside = [p for p in posts.road(LINE, "drive", leave=[[x, z, 17] for _, (x, z), _ in BENDS] + [[*PLACES["flash"]["at"], 22]], heaps="snow_ridge").props
          if all(off(r, *p["at"]) > (p["size"][0] / 2 if p["kind"] != "road_stake" else 0) for r in boxes) and all(off(r, *p["at"]) > p["size"][0] / 2 + 1 for r in open_spots)]


def clear(p):
    """Whether a thing beside the road stands in no road, place or house, and not on the ice."""
    x, z = p["at"]
    r = max(p["size"]) / 2
    return (all(off(q, x, z) > r + 0.6 for q in road_rects) and all(off(q, x, z) > r + 1 for q in open_spots + [put_rect(n, PLACES[n]["box"]) for n in ("op_north", "op_echo", "flash")])
            and (off(put_rect("ostrel", PLACES["ostrel"]["box"]), x, z) > r or (x > 310 and z > 165)) and all(off(g["rect"], x, z) > r for g in LAKE_ICE)
            and all(off(b["rect"], x, z) > r + 2.5 for b in [D(b) for b in day["buildings"]] + [E(b) for b in eve["buildings"]])
            and all(math.dist((x, z), l["at"]) > r + 0.6 for l in [D(l) for l in day["lights"]] + [E(l) for l in eve["lights"]]))


aside = [p for p in posts.wayside(LINE).props + posts.wayside([[330, 160], [330, 395]], "last", seed=3, every=(5, 13), first_km=70).props if clear(p)]
# reeds along the shore, where the road passes the lake
aside += [p for p in (dict(id=f"reeds_{i}", kind="dry_grass", at=[r2(x + 0.7 * math.sin(i * 2.1)), r2(z + 0.8 * math.sin(i * 1.3))], size=[2.2, 1.5], height=round(0.95 + 0.25 * math.sin(i * 1.7), 2), turn=r2(i * 1.1 % 6), blocks="none")
          for i, (x, z) in enumerate([(307.6, -368 + 3.1 * k) for k in range(32) if k % 9 < 6] + [(320 + 3.3 * k, -397.4) for k in range(15) if k % 7 < 5])) if min(off(r, *p["at"]) for r in road_rects) > 1.6]
beside = [p for p in beside if all(math.dist(p["at"], q["at"]) > 1 for q in aside if q["kind"] == "km_post")] + aside


def off_line(p, x, z):
    dx, dz = x - p["at"][0], z - p["at"][1]
    along, across = dx * math.cos(p["turn"]) + dz * math.sin(p["turn"]), dz * math.cos(p["turn"]) - dx * math.sin(p["turn"])
    return math.hypot(max(0, abs(along) - p["size"][0] / 2), across)


heaps = [p for p in beside if p["kind"] == "snow_ridge"]
beside = [p for p in beside if p["kind"] not in ("bush", "dry_grass", "felled_trunk") or all(off_line(h, *p["at"]) > (1.6 if p["kind"] != "felled_trunk" else 3.6) for h in heaps)]
trees = [t for t in trees if all(off_line(p, *t) > {"power_line": 3.0, "snow_bank": 1.6, "snow_ridge": 1.6, "snow_fence": 2.2, "dry_grass": 0}.get(p["kind"], 0.8) for p in beside)]
props = beside + [dict(id=f"wood_{i + 1}", kind="tree", at=at, size=[0.5, 0.5], height=round(5.5 + dice.random() * 3.5, 1), turn=0, blocks="walk", land=True) for i, at in enumerate(trees)]

# ---------------------------------------------------------------- everything in the places

props += [D(p) for p in day["props"] if p["id"] not in ("echo_tent", "echo_crates")] + [E(p) for p in eve["props"]]


def prop(place, id, kind, x, z, w, d, height, blocks="walk", turn=0, **more):
    at = put(place, x, z)
    return dict(id=id, kind=kind, at=at, size=[w, d], height=height, turn=turned(place, turn), blocks=blocks, **more)


props += [prop("mast", "dark_mast", "mast", 0, 0, 0.8, 0.8, 22), prop("mast", "dark_hut", "hut", 4, 2, 2.4, 2.4, 2.5, "both"), prop("mast", "dark_tent", "tent", -4, 5, 8, 6, 2.8, "both"),
          prop("field_stop", "field_shelter", "bus_shelter", 0, 7.6, 2.4, 0.8, 2.4, turn=P)]
buildings = [D(b) for b in day["buildings"]] + [dict(E(b), look="barracks") for b in eve["buildings"] if b["id"] not in FAR_OFF]
gone = [b["rect"] for b in eve["buildings"] if b["id"] in FAR_OFF]
walls = [D(w) for w in day["walls"]] + [E(w) for w in eve["walls"] if not any(off(r, *w["from"]) < 0.1 for r in gone)]
lights = [D(l) for l in day["lights"]] + [E(l) for l in eve["lights"] if not (l["id"].startswith("street_") and l["at"][0] < -110)]
lights.append({"id": "tins_lantern", "kind": "lantern", "at": put("op_echo", -4.7, 12.4), "high": 1.1, "reach": 7, "from": "echo"})       # beside the three tins
# the street by which one drives in goes out for a moment
first = put_rect("ostrel", [-12, -118, 24, 112])
for l in lights:
    if l.get("from") == "town" and off(first, *l["at"]) < 1 and l["kind"] == "lamp":
        l["from"] = "first_street"
    elif l.get("from") == "town" and l["kind"] == "lamp" and l["at"][0] > PLACES["ostrel"]["at"][0] + 310:       # the way to Echo: they go out with the shutters
        l["from"] = "to_echo"

folk = {k: v for k, v in E(eve["crew"]["folk"]).items() if k not in ("south_1", "south_2")}
folk.update(D(day["crew"]["folk"]))         # the two at the turn-off are Echo's own men of the south gate, called in when the town goes dark
back = {id: dict(at=folk[id]["at"], to=E.point(eve["crew"]["folk"][id]["at"]), side="west", look_to=turned("op_echo", 0)) for id in ("south_1", "south_2")}

people = [D(p) for p in day["people"]]
by_id = {p["id"]: p for p in people if "id" in p}
by_id["polina"].update(day=[], at=put("op_north", -36.4, 5.6), facing=turned("op_north", -H))       # she stays behind when the bus is full
by_id["semyon"]["lines"].append(["Солнце вернётся в середине января. До тех пор отыграюсь.", "Sun's back in the middle of January. I'll have won it all back by then."])
people += [
    dict(id="weekend_1", name="", keep=False, at=put("ostrel", -9.6, -92), facing=0, look=dict(model="man_b", coat="#6b6f58"), day=[dict(do="load", at="weekend_door", seconds=[4, 7]), dict(do="stand", at="weekend_things", carry=True, seconds=[2, 4])], lines=[["Только на выходные.", "Only for the weekend."]]),
    dict(id="weekend_2", name="", keep=False, at=put("ostrel", -9.4, -86), facing=0, look=dict(model="woman_b", coat="#7a4c46"), day=[], lines=[["Матрас зачем?", "What's the mattress for?"]]),
    dict(count=5, at=put("field_stop", 0, 6), day=[dict(do="bus", at="field_stop")], lines=[["Эй! Стой! Стой!", "Hey! Stop!"]])]

cars = [D(c) for c in day["cars"]] + [E(c) for c in eve["cars"]] + [
    dict(id="weekend_car", kind="estate", at=put("ostrel", -8.1, -89), facing=turned("ostrel", H), owner="weekend_1", look=dict(paint="#6a3a34", on_roof="roof_load")),
    dict(id="ditch_car", kind="small_car", at=put("ditch", 0, 5.6), facing=turned("ditch", 2.7), state="damaged", doors=True, engine=True, look=posts.ditch_car(0, 0, 0)["look"])]

roads = D({k: v for k, v in day["roads"].items() if k not in ("points", "ways")})
roads.update(points=points, ways=ways, moving=18, **{"in": ["far_south", "far_south", "far_south", "down", "start"]}, out=["start", "up", "up"], dead_ends=["echo_gate"], stays_running=0)
town = dict(D(day["town"]), walks=330)
town["zones"].append(dict(name="echo", at=put("op_echo", 0, 0), reach=135, floor=20))
town["places"].update(weekend_door=put("ostrel", -9.9, -92), weekend_things=put("ostrel", -10.4, -96))
refugees = dict(E(eve["refugees"]), road_from="far_south", road_to="echo_gate", since="begin", near=put("op_echo", -20, 0) + [150])

spots = [E(s) for s in eve["spots"]]
next(s for s in spots if s["id"] == "arms_table")["holds"][1]["count"] = 24


def search(place, id, x, z, label, seconds, holds, **more):
    return dict(id=id, kind="search", at=put(place, x, z), label=label, **(dict(sign=label) if place == "op_echo" else {}), seconds=seconds, holds=[dict(thing=t, count=n) for t, n in holds], **more)


each = dict(for_each=True, in_hand=True)
CAR = next(c["at"] for c in cars if c["id"] == "patrol")
# they begin in the headlights of their car, which stands behind them
SPADE = [r2(CAR[0] - 8.6), r2(CAR[1] + 1.2)]
CRACK = [r2(CAR[0] + 7), r2(CAR[1] + 17.5)]             # in the birches, 15 m to the side of those who stand by the car
TINS = [put("op_echo", -6 + 0.5 * i, 12.6) for i in range(-1, 2)]
spots += [dict(id=f"tin_{i + 1}", kind="tin", at=at, high=0.98, label="A tin", seconds=0, holds=[]) for i, at in enumerate(TINS)]
spots += [
    dict(id="spades", kind="search", at=SPADE, looks="spade", label="The spade in the snow", verb="Take", seconds=0.5, holds=[dict(thing="spade", count=1)], **each),
    search("op_north", "north_box", -8.6, -24.2, "The box on the pole", 1.5, [("dressing", 1)], **each),
    search("ditch", "ditch_glove", 1.4, 7.2, "The glove box", 2, [("dressing", 1)]),
    search("ostrel", "ambulance_bag", 240.6, 7.2, "The empty ambulance", 2, [("triage_kit", 1)], **each),
    search("op_echo", "echo_hooks", -11.4, -9.6, "Plate carriers", 1.5, [("carrier", 1)], **each),
    search("op_echo", "echo_bag", -11.4, -7.4, "Dressings and triage kits", 1.5, [("dressing", 1), ("triage_kit", 1)], **each)]
props += [prop("op_echo", "tins", "tin_rail", -6, 12.6, 1.7, 0.3, 0.98), dict(id="dug_out", kind="dug_out", at=[r2(CAR[0] - 3.4), CAR[1]], size=[2.7, 2.0], height=0.5, turn=0, blocks="none")]
props += [prop("op_north", "north_pole", "lamp_post", -8.6, -25, 0.3, 0.3, 2.2)]

places = D(day["places"])
places.update({k: E({k: v})[k] for k, v in eve["places"].items()})
places["echo_road"]["at"] = [MARKS["bend"][0], MARKS["echo"][1] - 20]
places["jam"] = dict(at=put("ostrel", 118, 0), radius=26)
places["polina_place"] = dict(at=put("op_north", -36, 0), radius=15)
ON_ROAD = dict(names=150, pistol=230, flash=330, dark_post=540, ditch=745, bus_first=770, bus=905, all_out=1010, first_houses=1200)
for name_, metres in ON_ROAD.items():
    places["road_" + name_] = dict(at=on_drive(metres), radius=16)
walk = [("shutters", put("ostrel", 300, 0)), ("dogs", [MARKS["bend"][0], MARKS["bend"][1] + 25]), ("weekend_back", [MARKS["bend"][0], MARKS["bend"][1] + 70])]
for name_, at in walk:
    places["walk_" + name_] = dict(at=at, radius=14)
places["yard"]["name"] = "OP Echo"
places["leaves_north"] = dict(rect=[-230, -458, 170, 14])          # across the road behind OP North

# ---------------------------------------------------------------- how it goes on


def when(id, w, *do):
    return dict(id=id, when=w, do=list(do))


def after(s, since):
    return {"after": s, "from": since}


course = [D(e) for e in day["course"] if e["id"] != "over"]
old = {e["id"]: e for e in course}
way = [MARKS[k] for k in ("north", "b1", "b2", "b3", "b4", "corner", "cross", "square", "bend", "echo")]
GATE = put("op_echo", -28, -3.4)
# the first silence: something in the birches, and it is only snow. Then somebody says what comes next
old["decide"]["when"]["after"] = 12
old["radio"]["do"].insert(0, dict(shows=["spades"]))
for id in ("hollis", "no_need_to_ask"):
    for d in old[id]["do"]:
        if d.get("goal") == "echo":
            d.update(at=GATE, by=way)
STOP = put("op_north", -36.4, 5)
BOOK = next(d["at"] for d in old["book"]["do"])               # Amory with the book, at the gate
PISTOL = dict(gives=[["pistol", 1], ["pistol_rounds", 8]], lacking=True)
POLINA, ALONE = dict(rides=["polina", True]), dict(rides=["polina", False])
on_the_way = []
for name_, metres in ON_ROAD.items():
    for who, w in (("polina", POLINA), ("alone", ALONE)):
        if name_ + "_" + who in ("names_polina", "flash_polina", "flash_alone", "dark_post_polina", "dark_post_alone", "ditch_polina", "bus_polina", "all_out_polina", "all_out_alone"):
            on_the_way.append(when(f"{name_}_{who}", dict(enters=["any", "road_" + name_], **w), dict(talk=f"{name_}_{who}")))
course += [
    when("polina_asks", dict(enters=["any", "polina_place"]), dict(talk="polina_asks", at=STOP, hear=22),
         dict(offer="take_polina", label="Take her along", near=STOP + [11], do=[dict(joins="polina", car="patrol"), dict(flag="polina_rode")])),
    when("hollis_last", dict(talk_over="hollis"), dict(flag="hollis_heard"), dict(talk="hollis_last", at=put("op_north", -6, -18), hear=22)),
    # nobody leaves OP North without a gun: the user asked three times where it is (29 December 2026)
    when("pistols", dict(talk_over="gate_book_end", before="pistols_shouted"), dict(talk="pistols", at=BOOK, hear=22), PISTOL),
    when("pistols_shouted", dict(enters=["any", "leaves_north"], before="pistols"), dict(talk="pistols_shouted", at=BOOK, hear=110), PISTOL),
    when("pistol_polina", dict(enters=["any", "road_pistol"], gun="out", **POLINA), dict(talk="pistol_polina")),
    when("pistol_square", dict(enters=["any", "square"], gun="out", before="man"), dict(talk="pistol_square", at=put("ostrel", 285, 40), hear=45)),
    when("flash_car", dict(enters=["any", "road_names"]), dict(drives="small_car", **{"from": "b2_a", "to": "start"}, flash=True)),
    *on_the_way,
    when("polina_stays", dict(enters=["any", "road_flash"], **ALONE), dict(offer_gone="take_polina"), dict(tell="polina", what=dict(day="leave"))),
    when("tracks_seen", dict(enters=["any", "ditch_tracks"]), dict(flag="ditch_seen"), dict(talk="ditch_tracks")),
    when("bus_goes_by", dict(enters=["any", "road_bus_first"]), dict(drives="bus", **{"from": "b4_a", "to": "start"})),
    when("all_out", dict(enters=["any", "road_bus"]), *[dict(drives=k, **{"from": "corner_a", "to": "start"}) for k in ("small_car", "estate")]),
    when("more_out", after(5, "all_out"), *[dict(drives=k, **{"from": "corner_a", "to": "start"}) for k in ("van", "small_car")], dict(sound=["horn"] + put("ostrel", 0, -90), loud=160)),
    when("street_out", dict(enters=["any", "road_first_houses"]), dict(lights_out="first_street")),
    when("street_back", after(2.5, "street_out"), dict(lights_on="first_street")),
    when("polina_thanks", dict(enters=["any", "jam"], **POLINA), dict(talk="jam_polina"), dict(gets_out="polina", to=put("ostrel", 58, 5.6), day=[dict(do="in")])),
    when("man_heard", dict(talk_over="man"), dict(flag="man_heard")),
    when("nina_after", dict(talk_over="nina"), dict(talk="nina_after", all=True, at=put("ostrel", 285, 48), hear=45)),
    when("shutters", dict(enters=["any", "walk_shutters"]), dict(talk="shutters")),
    when("dogs", dict(enters=["any", "walk_dogs"]), dict(talk="dogs"), dict(drives="estate", **{"from": "bend_a", "to": "far_south"})),
    when("weekend_back", dict(enters=["any", "walk_weekend_back"]), dict(talk="weekend_back")),
    when("guard", dict(enters=["any", "echo_road"]), dict(talk="guard", at=put("op_echo", -130, -18), hear=45)),
    # Echo begins once everybody is in, or a minute after the first one. Whoever comes later runs in through the gate
    when("first_in", dict(enters=["any", "yard"]), dict(no_more_cars=True), dict(goal_done="echo")),
    when("all_in", dict(enters=["all_up", "yard"]), dict(flag="at_echo")),
    when("not_all_in", after(60, "first_in"), dict(flag="at_echo"))]
places["ditch_tracks"] = dict(at=put("ditch", -4, 26), radius=7)

for e in E(eve["course"]):
    w = e["when"]
    if e["id"] == "begin":
        e["when"] = dict(flag="at_echo")
        for d in e["do"]:
            if "gives" in d:
                d["lacking"] = True
            if d.get("goal") == "arms":
                d["text"] = "Get rounds from the table by the mast"
    elif "after" in w and "from" not in w:
        w["from"] = "begin"
    if e["id"] == "town_dark":
        e["do"] += [dict(lights_out="first_street"), dict(run=back)]
    if e["id"] == "over":
        e["do"].insert(0, dict(flag="echo_held"))
    course.append(e)
TABLE = put("op_echo", -9.6, 2.6)
course += [
    when("crack", after(3, "radio_off"), dict(sound=["crack"] + CRACK, loud=60), dict(lesson="alt", at=CRACK)),
    when("only_snow", dict(looks_at=CRACK + [25], **after(3.8, "radio_off")), dict(talk="only_snow")),
    when("bag", dict(done="north_box"), dict(lesson="pack"), dict(lesson="camera")),
    when("camera", dict(enters=["any", "op_north"]), dict(lesson="camera")),
    when("lamps_out", dict(enters=["any", "walk_shutters"]), dict(lights_out="to_echo"), dict(lesson="torch"), dict(lesson="alt")),
    when("bag_again", after(12, "begin"), dict(lesson="pack")),
    when("tins", dict(done="arms_table", before="town_dark"), dict(talk="tins", at=TABLE, hear=22), dict(shows=["tin_1", "tin_2", "tin_3"]), dict(lesson="aim")),
    when("tin_shot", dict(flag="tin_shot"), dict(flag="tins_over")),
    when("tins_long", after(14, "tins"), dict(flag="tins_over")),
    when("other_weapon", dict(flag="tins_over", before="two"), dict(talk="other_weapon", at=TABLE, hear=22), dict(lesson="swap")),
    when("keep_watch", after(5, "town_dark"), dict(lesson="look")),
    # whoever is asked whether to shoot isn't told how to
    when("no_tins", after(14, "town_dark"), dict(lesson_gone="aim")),
    when("run_now", after(4, "horn"), dict(lesson="run")),
    when("keep_watch_again", after(10, "pause"), dict(lesson="look"))]
course += [when("plates", dict(done="echo_hooks", before="two"), dict(talk="plates", at=E.point(eve["crew"]["folk"]["doyle"]["at"]), hear=40)),
           when("doyle_told", dict(talk_over="tell_marsh"), dict(flag="doyle_told"))]

crew = E({k: v for k, v in eve["crew"].items() if k != "folk"})
crew["folk"] = folk
defence = E(eve["defence"])
tracks = [dict(what="steps", points=[put("ditch", *p) for p in line], age=0) for line in (
    [[0.8, 7.5], [-1, 12], [-3, 18], [-3.6, 25]], [[1.8, 7.5], [0.2, 12], [-2, 18], [-2.6, 24], [-3.6, 31], [-5, 38], [-5.4, 43]],
    [[-5.4, 43], [-7, 44.6], [-5.6, 46], [-4, 44.6], [-5.4, 43.4], [-6.4, 45], [-5, 45.4], [-4.8, 43.6]])]

scene = dict(
    id="first_night", name="First night", size=SIZE, light=day["light"], lights=lights, kit=["torch"], their_car="patrol", their_boot=[dict(thing="torch", count=1)],
    start=[[r2(CAR[0] + x), r2(CAR[1] + z), 0] for x, z in ((5.4, 0.5), (6.4, -1.1), (4.2, -1.6), (4.2, 2.0))], tracks=tracks,
    ground=ground, walls=walls, windows=[], buildings=buildings, doors=[E(d) for d in eve["doors"]], props=props, spots=spots, infected=[], people=people, cars=cars, roads=roads, town=town,
    refugees=refugees, lessons=dict(waits=["choose", "alt", "camera", "pack", "torch", "aim", "swap", "look", "run"], dressings=dict(near=put("op_echo", 0, 0) + [60], text="Dressings: in the tent by the mast.")), places=places, tide=dict(budget=0), next="echo_home", crew=crew, defence=defence, course=course,
    # everything as it lies here belongs to one of these, measured from `at`
    parts={n: dict(name=p["name"], at=p["at"], turn=p["turn"], rect=put_rect(n, p["box"])) for n, p in PLACES.items()})

# ---------------------------------------------------------------- words

words = copy.deepcopy(words_day)
for k in ("talks", "goals", "names"):
    words[k].update(words_eve[k])
words["defence"] = words_eve["defence"]
words["end"] = dict(card="OP Echo", sub="It held.", lost=words_eve["end"].get("lost", "Nobody is left who could hold it."))
words["names"].update(polina="Polina", west="", crowd="")
words["talks"]["prep_arms"][1][2] = "Pistols, rounds and torches are on the table by the mast. Take what you're short of."
words["loading"] = dict(place="The road", clock="11:20", lines=["The sun hasn't been up since November.", "The radio has been bad since nine. Now everybody is talking at once."])
p_ = lambda *l: [["polina", "near", *x] if isinstance(x, tuple) else ["polina", "near", x] for x in l]
words["talks"].update(
    polina_asks=p_(("Автобус полный. Вы в город? To town?", "The bus is full. Are you going to town?"), "My sister isn't answering. Three hours."),
    only_snow=[["text", "", "Only snow."]],
    tins=[["west", "near", "Three tins, one each. Then I'd like my rounds back."]], other_weapon=[["west", "near", "And when it's empty, you've still got a spade."]],
    hollis_last=[["hollis", "near", "Dressings are in the box behind me. Put them where you'll find them in the dark."], ["hollis", "near", "If Echo can't raise the base either, send somebody back and tell me."]],
    pistols=[["amory", "near", "And one of these each. Sergeant's orders, since the phones went."], ["amory", "near", "It's loaded. Sign here."]],
    pistols_shouted=[["amory", "shout", "Hey! You haven't signed for your pistol! It's loaded!"]],
    pistol_polina=p_("At the bus stop you didn't have that.") + [["pause", "", "2"]] + p_("Is it because of us?"),
    pistol_square=[["crowd", "near", "Уберите это. Здесь люди.", "Put that away. There are people here."]],
    names_polina=p_("I'm Polina. You're {me}. He reads it like in school."),
    flash_polina=p_("That means police ahead.") + [["pause", "", "3"]] + p_("There's no police here."), flash_alone=[["me", "near", "What was that for?"]],
    dark_post_polina=p_("The Russian post. They always have light. And music, always the same song."), dark_post_alone=[["text", "", "Across the valley, the Russian post is dark."]],
    ditch_polina=p_("Maybe he's ill."), ditch_tracks=[["text", "", "Two people walked in here. Further on it's one."]],
    bus_polina=p_("Anatoly always stops. He stops for dogs."),
    all_out_polina=p_(("Девять. Десять. They're all coming out. Only we go in.", "Nine. Ten.")), all_out_alone=[["me", "near", "Everybody's coming out. We're the only ones going in."]],
    jam_polina=p_("I walk from here. It's two streets.", ("Спасибо, {me}. I won't forget it.", "Thank you.")),
    nina_after=[["nina", "near", "It's a bite. From a person."], ["nina", "near", "Your post has a mast, hasn't it? Ask them what this is. I'll stay with him until somebody comes."]],
    shutters=[["text", "", "Shutters come down, one after the other."], ["crowd", "near", "Не стучите.", "Don't knock."]],
    dogs=[["text", "", "Every dog in the town is barking. Then none of them."]],
    weekend_back=[["crowd", "shout", "Из города не выехать!", "There's no way out of town!"]],
    guard=[["west", "shout", "That's close enough! Say something!"], ["west", "near", "Sorry. Everybody walks funny today."]],
    plates=[["doyle", "near", "Take mine. It pinches. I'm only carrying boxes."]])

# ---------------------------------------------------------------- is it whole?


def check():
    wrong = []
    for kind in ("props", "buildings", "doors", "spots", "cars", "lights", "course"):
        seen = [x["id"] for x in scene[kind]]
        wrong += [f"{kind}: {i} is there twice" for i in {i for i in seen if seen.count(i) > 1}]
    for e in course:
        for d in e["do"]:
            if "talk" in d and d["talk"] not in words["talks"]:
                wrong.append(f"{e['id']}: no words for {d['talk']}")
        if "enters" in e["when"] and e["when"]["enters"][1] not in places:
            wrong.append(f"{e['id']}: no place {e['when']['enters'][1]}")
        if "from" in e["when"] and e["when"]["from"] not in [x["id"] for x in course]:
            wrong.append(f"{e['id']}: waits for {e['when']['from']}")
    x0, z0, x1, z1 = SIZE
    for kind in ("props", "spots", "cars", "lights", "people"):
        wrong += [f"{kind}: {x.get('id')} is off the land" for x in scene[kind] if not (x0 < x["at"][0] < x1 and z0 < x["at"][1] < z1)]
    for w in town_ways:
        a, b = MARKS[w["from"]], MARKS[w["to"]]
        r = strip(a, b, 3.6)
        for b_ in buildings:
            q = b_["rect"]
            if q[0] < r[0] + r[2] and r[0] < q[0] + q[2] and q[1] < r[1] + r[3] and r[1] < q[1] + q[3]:
                wrong.append(f"{b_['id']} stands on the road from {w['from']} to {w['to']}")
    return wrong


# ---------------------------------------------------------------- the scenario for Defilade

ACROSS = 1500                       # metres from edge to edge
ROLES = ("medic", "driver", "scout", "signaller")


def corners_of(r):
    x, z, w, d = r
    return [[x, z], [r2(x + w), z], [r2(x + w), r2(z + d)], [x, r2(z + d)]]


def country_roads():
    """The ways between the points as whole roads: from crossing to crossing, with their bends."""
    count = {}
    for w in ways:
        for n in (w["from"], w["to"]):
            count[n] = count.get(n, 0) + 1
    left, out = list(ways), {}
    while left:
        first = next(w for w in left if count[w["from"]] != 2)
        line, names, at = [points[first["from"]]], [first["from"]], first
        while at:
            left.remove(at)
            line += at.get("by", []) + [points[at["to"]]]
            names.append(at["to"])
            at = next((w for w in left if w["from"] == at["to"]), None) if count[at["to"]] == 2 else None
        for n, (x, z) in dict(start=(-ACROSS / 2, None), down=(None, ACROSS / 2), far_south=(None, ACROSS / 2)).items():     # for the eye they go on to the edge of the map
            if n in (names[0], names[-1]):
                line.insert(0 if n == names[0] else len(line), [x if x is not None else points[n][0], z if z is not None else points[n][1]])
        out[f"road_{names[0]}_{names[-1]}"] = dict(points=[p for k, p in enumerate(line) if k == 0 or p != line[k - 1]])
    return out


def mission():
    """After the pattern of cooper_street. The land is in the ordinary words of The Scenario Box, so its editor opens it."""
    s = json.loads((MISSIONS / "scenarios/cooper_street.json").read_text(encoding="utf-8"))
    s.update(title="@first_night.title", about="@first_night.about", minutes=30)
    s["note"] = "Map 1 of Dead Ground: OP North, the drive, Ostrel and OP Echo. Houses, things, cars and people are Dead Ground's own and are measured from their place. Move a place in the editor and save, then dev/make_first_night.py --moved brings its houses, its people and the roads after it. Written by that file."
    s["map"]["across"] = ACROSS
    country = dict(towns={}, rivers={}, plateaus={}, hills={}, fields={}, lakes=dict(valley=dict(kind="lake", banks="bare", **LAKE)),
        woods={n: dict(outline=corners_of(r), density=60) for n, r in WOODS.items()})
    country.update(KEPT)
    country.update(roads=country_roads(), starts=dict(west=dict(side="west", at=points["start"]), east=dict(side="east", at=points["far_south"])))
    s["map"]["country"] = country
    s["places"] = dict(middle=dict(at=[0, 0], radius=5, name="Where the scene is measured from: leave it here"))
    for n, p in PLACES.items():
        s["places"][n] = dict(at=p["at"], radius=max(10, r2(min(p["box"][2:]) / 2)), name=p["name"])
        ring = corners_of(put_rect(n, p["box"]))
        s["places"][n + "_outline"] = dict(path=ring + ring[:1], name=p["name"] + ", its outline")
    for seat, (x, z, _) in zip(ROLES, scene["start"]):
        s["places"]["start_" + seat] = dict(at=[x, z], radius=2)
    s["with_mods"]["dead_ground"].update(scene="first_night", at="middle")
    closing.ends_with(s, "@first_night.goal.held", "@first_night.done", "@cooper.told")
    write(MISSION, json.dumps(s, indent="\t", ensure_ascii=False) + "\n")
    pack = json.loads((MISSIONS / "pack.json").read_text(encoding="utf-8"))
    if "first_night" not in pack["scenarios"]:
        pack["scenarios"].insert(0, "first_night")
        write(MISSIONS / "pack.json", json.dumps(pack, indent="\t") + "\n")
    text = json.loads((MISSIONS / "text/en.json").read_text(encoding="utf-8"))
    text.update({"first_night.title": "The first night", "first_night.about": "A drive for one to four of you, from one post to the next. The town between them isn't well. You can leave it out: whoever begins with The Safehouse has everything that one finds here.",
                 "first_night.done": "OP Echo held.", "first_night.goal.held": "Hold OP Echo"})
    write(MISSIONS / "text/en.json", json.dumps(text, indent="\t", ensure_ascii=False) + "\n")


def write(path, text):
    path.write_text(text, encoding="utf-8")


if __name__ == "__main__":
    for line in check():
        print("WRONG:", line)
    write(SCENES / "first_night.json", day_.dump(scene) + "\n")
    write(SCENES / "first_night.words.json", json.dumps(words, ensure_ascii=False, indent=1) + "\n")
    mission()
    print(f"{len(props)} props, {len(trees)} of them trees, {len(buildings)} houses, {len(course)} entries, the drive {sum(math.dist(a, b) for a, b in zip(LINE, LINE[1:])):.0f} m")
