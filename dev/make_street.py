#!/usr/bin/env python3
"""Writes dead_ground/data/scenes/cooper_street.json. Houses are easier to say as "a rectangle with a door here" than as
forty walls, so the walls are worked out here. Change the street here, not in the .json.

    python3 dev/make_street.py
"""
import json, os

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "dead_ground", "data", "scenes", "cooper_street.json")
E, S, W, N = 0.0, 1.571, 3.142, -1.571
walls, windows, buildings, doors, props, spots, infected, ground = [], [], [], [], [], [], [], []


def r(v):
    v = round(float(v), 3)
    return int(v) if v == int(v) else v


def line(x0, z0, x1, z1, kind="house", height=2.8, gaps=(), hides=True, stops=True):
    """A straight wall along x or z, left open at gaps [(from, to)] along its direction."""
    along_x = z0 == z1
    a, b = (min(x0, x1), max(x0, x1)) if along_x else (min(z0, z1), max(z0, z1))
    for g0, g1 in sorted(gaps) + [(b, b)]:
        if g0 - a > 0.01:
            p = [[r(a), r(z0)], [r(g0), r(z0)]] if along_x else [[r(x0), r(a)], [r(x0), r(g0)]]
            walls.append({"from": p[0], "to": p[1], "height": height, "kind": kind, "hides": hides, "stops": stops})
        a = g1


def door(id, x, z, wide, along, **more):
    h = wide / 2
    d = {"id": id, "from": [r(x - h), r(z)] if along == "x" else [r(x), r(z - h)],
         "to": [r(x + h), r(z)] if along == "x" else [r(x), r(z + h)],
         "open": False, "locked": False, "key": "", "bar": False, "kind": "door"}
    d.update(more)
    doors.append(d)


def house(id, name, x0, z0, x1, z1, enter=False, height=6.5, gaps=None, rooms=None, look="brick", front=None, floors=2):
    """gaps: {"n"|"s"|"w"|"e": [(from, to, "door"|"window")]}. A house nobody enters gets painted windows."""
    gaps = gaps or {}
    for side, l in (("n", (x0, z0, x1, z0)), ("s", (x0, z1, x1, z1)), ("w", (x0, z0, x0, z1)), ("e", (x1, z0, x1, z1))):
        gs = gaps.get(side, [])
        line(*l, kind="house", height=2.8 if enter else height, gaps=[(g[0], g[1]) for g in gs])
        for g in gs:
            if g[2] == "window":
                a, b = ([g[0], l[1]], [g[1], l[1]]) if side in "ns" else ([l[0], g[0]], [l[0], g[1]])
                windows.append({"from": [r(v) for v in a], "to": [r(v) for v in b], "building": id, "lamp": False, "floor": 0, "shut": False})
    b = {"id": id, "name": name, "rect": [r(x0), r(z0), r(x1 - x0), r(z1 - z0)], "enter": enter, "height": height, "look": look, "floors": floors,
         "rooms": rooms or []}
    buildings.append(b)
    if front:
        x = x1 if front == "e" else x0
        z = z0 + 1.6
        while z + 1.2 < z1 - 0.6:
            for f in range(0 if not enter else 1, floors):
                windows.append({"from": [r(x), r(z)], "to": [r(x), r(z + 1.2)], "building": id, "lamp": False, "floor": f, "shut": True})
            z += 3.4


n_prop = [0]


def prop(kind, x, z, w, d, height, turn=0.0, blocks="walk", id=None, **more):
    n_prop[0] += 1
    p = {"id": id or "%s_%d" % (kind, n_prop[0]), "kind": kind, "at": [r(x), r(z)], "size": [r(w), r(d)], "height": height, "turn": r(turn), "blocks": blocks}
    p.update(more)
    props.append(p)


def spot(id, kind, x, z, label, seconds=3, holds=(), **more):
    s = {"id": id, "kind": kind, "at": [r(x), r(z)], "label": label, "seconds": seconds,
         "holds": [{"thing": t, "count": c} for t, c in holds], "for_each_two": False}
    s.update(more)
    spots.append(s)


def dead(id, x, z, facing, kind="stander", players=1, lying=False, **look):
    infected.append({"id": id, "kind": kind, "at": [r(x), r(z)], "facing": facing, "lying": lying, "players": players, "look": look})


def floor(kind, x0, z0, x1, z1):
    ground.append({"kind": kind, "rect": [r(x0), r(z0), r(x1 - x0), r(z1 - z0)]})


# ---------------------------------------------------------------- the ground
floor("grass", -46, -22, 46, 216)
floor("yard", -15, -15, 15, 15)
floor("road", -3.5, 15, 3.5, 178)
floor("pavement", -8, 15, -3.5, 143)
floor("pavement", 3.5, 15, 8, 143)
floor("pavement", -8, 157, -3.5, 178)
floor("pavement", 3.5, 157, 8, 178)
floor("road", -30, 144.5, 37, 155.5)
floor("pavement", -8, 178, 8, 184)
floor("road", 31.5, 30, 37, 186)
floor("yard", 24, 104, 31.5, 120)
floor("yard", -30, 68, -24, 92)
floor("pavement", 8, 52, 31.5, 57)
floor("pavement", 8, 176, 31.5, 182)
floor("yard", -9, 200, 9, 213)

# ---------------------------------------------------------------- laundry yard
line(-15, -15, 15, -15, "yard", 3.0, gaps=[(-1.5, 1.5)])
# where they came in from Echo. It shuts behind them: the scene goes south
door("echo_gate", 0, -15, 3, "x", kind="gate", label="The gate to Echo", stays="Echo lies behind you. The way goes south")
line(-15, -15, -15, 15, "yard", 3.0)
line(15, -15, 15, 15, "yard", 3.0)
line(-15, 15, 15, 15, "yard", 3.0, gaps=[(-1.5, 1.5)])
door("yard_gate", 0, 15, 3, "x", kind="gate", label="The gate")
for i in range(9):
    x = 12 - 3 * i      # 27 at the east end, 35 at the far west end
    if i == 8:
        continue
    prop("sheet_body", x, -6, 0.8, 2.0, 0.35, blocks="none", id="row_%d" % (27 + i), number=27 + i)
for i in range(4):
    prop("swept", -12 + 3 * i, -10.5, 1.0, 2.2, 0.02, blocks="none")
dead("number_35", -12, -6, S, lying=True, clothes="soldier", sheet=True)
for z, x0, x1 in ((-1.5, -9, -2), (1.5, 3, 11), (6.5, -11, -4)):
    prop("laundry_line", (x0 + x1) / 2, z, x1 - x0, 0.15, 1.9, blocks="both" if z == 1.5 else "none", hangs=z == 1.5)
prop("copper_boiler", 12.6, -11.5, 2.4, 2.4, 1.6, blocks="both")
prop("wash_trough", 13.8, -5.5, 1.2, 4.0, 0.9)
prop("crates", -13.4, 10.5, 1.8, 2.4, 1.5, blocks="both")
prop("handcart", -6.5, 11.5, 1.4, 2.4, 0.9, turn=0.5)
prop("table", 9, 6, 2.4, 1.0, 0.9, id="pocket_table")
prop("bench", 13.9, 8, 0.7, 2.2, 0.5)
prop("bins", 5.5, 14.0, 2.4, 1.0, 1.2)
spot("spade_wall", "search", -14.2, 2, "Trench spade", 1, [("spade", 1)], for_each=True, looks="spade")
spot("belts", "search", 13.6, 8, "Belts on the bench", 3, [("pistol", 1)], for_each_two=True)
spot("pockets", "search", 9, 6, "What was in their pockets", 3,
     [("torch", 1), ("overshoes", 1), ("dressing", 1), ("bottle", 2), ("tin", 1)], choose=2)
spot("swept", "read", -7.5, -10.5, "Swept places", 1, reads="swept")

# ---------------------------------------------------------------- east side
line(8, 15, 8, 17, "yard", 3.0)
line(-8, 15, -8, 17, "yard", 3.0)
house("no_2", "No. 2", 8, 17, 24, 35, front="w")
line(24, 35, 24, 38, "yard", 2.4)
prop("bins", 22, 36.5, 1.2, 2.2, 1.2, blocks="both")
house("no_4", "No. 4", 8, 38, 24, 52, front="w", look="plaster")
windows.append({"from": [8, 44.4], "to": [8, 45.6], "building": "no_4", "lamp": True, "floor": 1, "shut": True, "id": "window_4"})
house("no_6", "No. 6", 8, 57, 24, 71, front="w")
line(24, 71, 24, 74, "yard", 2.4)
prop("handcart", 19, 72.4, 2.2, 1.3, 0.9)
house("no_8", "No. 8", 8, 74, 24, 88, front="w", look="plaster")
line(24, 88, 24, 92, "yard", 2.4)
prop("coal_heap", 21, 90, 3.0, 2.6, 0.9)
house("no_10", "No. 10", 8, 92, 24, 104, front="w")
house("no_12", "No. 12", 8, 123, 24, 143, front="w", look="plaster")
line(24, 120, 24, 123, "yard", 2.4)
prop("bins", 21.5, 121.5, 2.2, 1.2, 1.2, blocks="both")
house("no_14", "No. 14", 8, 157, 24, 176, front="w")
house("no_16", "No. 16", 9, 182, 24, 200, front="w", look="plaster")
line(8, 184, 9, 184, "yard", 2.8)
line(8, 182, 9, 182, "yard", 2.8)
line(8, 182, 8, 184, "yard", 2.8)

# the workshop, first safe house
house("workshop", "Workshop", 8, 104, 24, 120, enter=True, height=4.5, floors=1, look="shed", rooms=[
    {"id": "workshop_hall", "rect": [8, 104, 11, 16]}, {"id": "workshop_store", "rect": [19, 104, 5, 16]}],
    gaps={"w": [(110.5, 113.5, "door"), (115.5, 117.5, "window")], "e": [(116.4, 117.6, "door")]})
door("workshop_gate", 8, 112, 3, "z", kind="gate", open=True, label="The gate, half up")
door("workshop_back", 24, 117, 1.2, "z", label="Back door")
line(19, 104, 19, 120, "inner", 2.8, gaps=[(114.4, 115.6)])
prop("workbench", 13, 105, 3.2, 1.2, 0.95, id="workbench")
prop("stove", 17.8, 106, 1.0, 1.0, 1.3, id="workshop_stove", light=True)
prop("boards", 10, 118.6, 2.6, 1.2, 0.8)
prop("shelf", 23.4, 107, 0.7, 5.0, 2.0, blocks="both")
prop("saw_table", 13.5, 112, 2.2, 1.3, 0.9)
spot("bench", "bench", 13, 105.2, "Workbench", 6, loud=8)
spot("stove_1", "stove", 17.8, 106, "Stove", 6)
spot("boards", "read", 10, 118.4, "Boards", 1, reads="boards")
spot("store_shelf", "search", 23, 107, "Shelf in the store", 4, [("tin", 1), ("bottle", 1)])

# the back lane, behind them
line(24, 30, 37, 30, "yard", 2.4)
line(37, 30, 37, 186, "yard", 2.4, gaps=[(144.5, 155.5)])
line(24, 186, 37, 186, "yard", 2.4)
line(31.5, 30, 31.5, 52, "yard", 2.2)
line(31.5, 57, 31.5, 104, "fence", 1.5, hides=False, stops=False)
line(31.5, 104, 31.5, 120, "yard", 2.2, gaps=[(110.8, 112.2)])
line(31.5, 120, 31.5, 144.5, "fence", 1.5, hides=False, stops=False)
line(31.5, 155.5, 31.5, 176, "yard", 2.2)
line(24, 52, 31.5, 52, "yard", 2.2)
line(24, 57, 31.5, 57, "yard", 2.2)
line(24, 104, 31.5, 104, "yard", 2.2)
line(24, 120, 31.5, 120, "yard", 2.2)
line(24, 143, 31.5, 143, "yard", 2.2)
line(24, 157, 31.5, 157, "yard", 2.2)
line(24, 176, 31.5, 176, "yard", 2.2)
line(24, 182, 31.5, 182, "yard", 2.2)
line(24, 182, 24, 186, "yard", 2.2)
for x, z, w, d in ((35.8, 48, 1.8, 3), (32.6, 66, 1.6, 2.4), (35.9, 84, 1.6, 4), (32.7, 97, 1.8, 2), (35.8, 124, 1.8, 3.4), (32.6, 137, 1.6, 2.6), (35.9, 166, 1.6, 3)):
    prop("shed" if d > 2.9 else "crates", x, z, w, d, 2.2 if d > 2.9 else 1.6, blocks="both")
prop("bins", 27, 53, 2.4, 1.2, 1.2)
prop("laundry_line", 28, 108, 5.5, 0.15, 1.9, blocks="none", hangs=False)
spot("lane_shed", "search", 35, 124, "Coal shed", 4, [("bottle", 2), ("tin", 1)])
spot("lane_crates", "search", 32.7, 137, "Crates", 4, [("dressing", 1)])
spot("yard_crates", "search", 32.7, 98, "Crates", 3, [("pistol_rounds", 3)])

# ---------------------------------------------------------------- west side
house("no_1", "No. 1", -24, 17, -8, 33, front="e")
line(-24, 33, -24, 37, "yard", 2.4)
prop("bins", -21, 34.2, 2.4, 1.2, 1.2, blocks="both")
house("no_3", "No. 3", -24, 37, -8, 52, front="e", look="plaster")
line(-24, 52, -24, 55, "yard", 2.4)
prop("ladder_cart", -18, 53.5, 2.6, 1.2, 1.0)
house("no_5", "No. 5", -24, 55, -8, 68, front="e")
house("no_9", "No. 9", -24, 87, -8, 100, front="e", look="plaster")
line(-24, 100, -24, 103, "yard", 2.4)
prop("bins", -21.5, 101.5, 1.2, 2.0, 1.2, blocks="both")
house("no_11", "No. 11", -22, 103, -8, 114, front="e")
line(-22, 126, -22, 130, "yard", 2.4)
prop("coal_heap", -19, 128, 3.0, 2.6, 0.9)
house("no_13", "No. 13", -24, 130, -8, 143, front="e", look="plaster")
house("no_15", "No. 15", -24, 157, -8, 181, front="e")
line(-24, 181, -9, 181, "yard", 2.8)
line(-9, 181, -9, 184, "yard", 2.8)
line(-9, 181, -8, 181, "yard", 2.8)

# No. 7: in by the garden behind it. The Helmet looks at the front door, so the back door comes out behind him
line(-30, 68, -30, 92, "yard", 2.2)
line(-30, 92, -24, 92, "yard", 2.2)
line(-30, 68, -24, 68, "yard", 2.2)
house("no_7", "No. 7", -24, 73, -8, 87, enter=True, floors=2, front="e", rooms=[
    {"id": "no_7_front", "rect": [-15, 73, 7, 14]}, {"id": "no_7_middle", "rect": [-24, 73, 9, 9]}, {"id": "no_7_last", "rect": [-24, 82, 9, 5]}],
    gaps={"e": [(79.4, 80.6, "door"), (75, 77, "window"), (83, 85, "window")], "w": [(77.4, 78.6, "door")]})
door("no_7_front_door", -8, 80, 1.2, "z", locked=True, label="Front door")
door("no_7_back_door", -24, 78, 1.2, "z", open=True, label="Back door")
line(-15, 73, -15, 87, "inner", 2.8, gaps=[(79.4, 80.6)])
line(-24, 82, -15, 82, "inner", 2.8, gaps=[(-20.6, -19.4)])
door("no_7_inner", -15, 80, 1.2, "z", open=True, label="Door")
door("no_7_last_door", -20, 82, 1.2, "x", kind="wedged", label="A chair under the handle")
prop("table", -11.5, 77, 1.4, 2.6, 0.8, id="table_7")
prop("cupboard", -13.9, 74, 1.8, 0.7, 2.0, blocks="both")
prop("sideboard", -11.5, 86.4, 2.6, 0.7, 1.0)
prop("bed", -22.9, 74.6, 1.4, 2.2, 0.6)
prop("chair", -20, 85.4, 0.6, 0.6, 0.9, blocks="none")
prop("wardrobe", -16, 86.3, 1.4, 0.8, 2.1, blocks="both")
dead("helmet_7", -18, 80, E, kind="stander_helmet", clothes="soldier")
dead("son_7", -20, 85.3, S, clothes="soldier", sits=True, blanket=True)
spot("chalk", "read", -8, 81.4, "Chalk on the door", 1, reads="chalk_no_7")
spot("table_7", "read", -11.5, 77, "A laid table", 1, reads="table_no_7")
spot("note_7", "read", -19, 81.9, "A note", 1, reads="note_no_7")
spot("cupboard_7", "search", -13.9, 74.2, "Cupboard", 4, [("tin", 1)])
spot("sideboard_7", "search", -11.5, 86.3, "Sideboard", 3, [("dressing", 1)])
spot("bed_7", "search", -22.9, 74.6, "Kit under the bed", 4, [("parts", 1)], loud=5)
spot("key_7", "search", -20, 86.7, "Key on a blue ribbon", 1, [("chemist_key", 1)])

# the chemist
house("chemist", "Chemist", -22, 114, -8, 126, enter=True, floors=2, front="e", look="plaster", rooms=[{"id": "chemist_shop", "rect": [-22, 114, 14, 12]}],
      gaps={"e": [(116.4, 117.6, "door"), (119.5, 124.5, "window")]})
door("chemist_door", -8, 117, 1.2, "z", locked=True, key="chemist_key", label="The chemist's door")
prop("counter", -14, 120, 0.9, 6.0, 1.05, id="counter")
prop("shelf", -21.5, 120, 0.7, 9.0, 2.2, blocks="both")
prop("glass", -7.4, 122, 1.8, 5.0, 0.02, blocks="none")
prop("glass", -9.0, 122, 1.6, 5.0, 0.02, blocks="none")
spot("medicine", "search", -21.2, 119, "Medicine shelf", 5, [("stim", 1), ("dressing", 2)], more_from=3, more=[{"thing": "stim", "count": 1}])
spot("chemist_book", "read", -14, 121.5, "The book on the counter", 1, reads="chemist_book")

# ---------------------------------------------------------------- on the street
prop("small_car", -2.6, 27, 1.7, 3.8, 1.5, turn=0.06, blocks="both", state="whole")
prop("small_car", 5.6, 60, 1.7, 3.8, 1.5, blocks="both", state="damaged")
prop("small_car", -5.4, 76, 1.7, 3.8, 1.5, turn=-0.1, blocks="both", state="damaged")
prop("small_car", 1.0, 125, 1.7, 3.8, 1.5, turn=0.7, blocks="both", state="burnt")
prop("small_car", -5.6, 137, 1.7, 3.8, 1.5, blocks="both", state="whole")
prop("small_car", 5.0, 167, 1.7, 3.8, 1.5, turn=0.2, blocks="both", state="damaged")
prop("army_truck", 4, 95, 2.6, 7.0, 2.8, turn=1.571, blocks="both", id="truck", state="burnt")
prop("bus", -13.3, 150, 2.6, 11.0, 3.0, blocks="both", id="town_bus", state="damaged")
prop("sandbags", 9.0, 153.8, 1.0, 5.6, 1.1)
for x, z in ((-7.2, 21), (7.2, 30), (-7.2, 45), (-7.2, 60), (7.2, 80), (-7.2, 97), (7.2, 126), (-7.2, 160), (7.2, 172)):
    prop("lamp_post", x, z, 0.3, 0.3, 5.0)
for x, z in ((7.3, 40), (-7.3, 57), (7.2, 68), (7.2, 100), (-7.3, 133), (-7.3, 172)):
    prop("bins", x, z, 1.0, 1.8, 1.2)
for x, z in ((-7.4, 41), (7.4, 85), (7.4, 132), (-6, 179.5), (6, 179.5)):
    prop("street_bench", x, z, 0.7, 2.0, 0.5) if abs(x) > 7 else prop("street_bench", x, z, 2.0, 0.7, 0.5)
prop("suitcases", -4.6, 49, 1.2, 0.8, 0.5, turn=0.4, blocks="none")
prop("pram", 2.2, 84, 0.6, 1.0, 1.0, turn=0.9, blocks="none")
prop("crates", 6.8, 116.2, 1.2, 1.6, 1.4, blocks="both")
prop("handcart", -2, 110, 1.3, 2.2, 0.9, turn=1.2)
prop("rubble", 6.3, 71.5, 2.6, 3.0, 0.4, blocks="none")
prop("barricade", 2.5, 171.5, 4.0, 0.8, 1.2, turn=0.15)
line(-30, 144.5, -30, 155.5, "yard", 2.6)
line(-30, 143, -24, 143, "yard", 2.6)
line(-30, 157, -24, 157, "yard", 2.6)
line(-30, 143, -30, 144.5, "yard", 2.6)
line(-30, 155.5, -30, 157, "yard", 2.6)
line(37, 144.5, 37, 155.5, "yard", 1.4, hides=False)
dead("street_1", 1, 34, S, clothes="coat_grey")
dead("street_2", -4.8, 64, E, clothes="work_yellow")
dead("street_3", 5.2, 102, N, clothes="coat_white")
dead("street_4", -1, 82, S, players=2, clothes="coat_brown")
dead("street_5", 4.5, 74, W, players=3, clothes="work_blue")
dead("street_6", -3, 131, S, players=4, clothes="coat_grey")
dead("lane_1", 34, 108, S, clothes="work_blue")
dead("lane_2", 33.5, 134, N, players=2, clothes="coat_brown")
dead("lane_3", 34.5, 76, S, players=3, clothes="coat_grey")
dead("lane_4", 34, 162, N, players=4, clothes="soldier")
spot("car_1", "search", 5.0, 62.4, "Boot of the car", 4, [("bottle", 1), ("tin", 1)], loud=5)
spot("car_2", "search", -5.2, 78.6, "Glove box", 3, [("dressing", 1)])
spot("truck", "search", 3.0, 96.6, "Truck", 4, [("pistol_rounds", 8), ("bottle", 1)], loud=6)
spot("truck_tools", "search", 6.2, 96.6, "Toolbox under the truck", 3, [("crowbar", 1)], loud=6)
spot("car_3", "search", -5.4, 139.4, "Boot of the car", 4, [("pistol_rounds", 6)], loud=5)

# ---------------------------------------------------------------- the field kitchen and the queue
prop("field_kitchen", 6, 150, 1.8, 3.0, 1.9, id="field_kitchen", blocks="both", light=False)
prop("crates", 7.6, 147.2, 1.6, 1.2, 1.0)
clothes = ["coat_brown", "coat_grey", "sheepskin", "work_blue", "coat_white", "coat_brown", "work_yellow", "soldier"]
for i in range(16):
    who = {"name": "semyon"} if i == 2 else {}
    dead("queue_%d" % (i + 1), 4.0 - 1.35 * i if i < 11 else -10.0 + 1.35 * (i - 11), 150 if i < 11 else 151.6, E,
         players=1 if i < 7 else 2 + (i - 7) // 3, clothes=clothes[i % 8], tin=i % 3 != 1, **who)
spot("kitchen_crates", "search", 7.6, 147.4, "Ration crates", 5, [("pistol_rounds", 12), ("parts", 1), ("tin", 1)], loud=4)
spot("queue", "read", 4.6, 151.4, "The queue", 1, reads="queue")

# ---------------------------------------------------------------- the post office
house("post_office", "Post office", -9, 184, 9, 200, enter=True, height=7.5, look="official", rooms=[
    {"id": "post_hall", "rect": [-9, 184, 18, 9]}, {"id": "post_back", "rect": [-9, 193, 18, 7]}],
    gaps={"n": [(-0.8, 0.8, "door"), (-6.5, -4, "window"), (4, 6.5, "window")], "s": [(5.4, 6.6, "door")]})
door("post_door", 0, 184, 1.6, "x", open=True, bar=True, label="The post office door")
door("post_yard_door", 6, 200, 1.2, "x", locked=True, label="Door to the yard")
line(-9, 193, 9, 193, "inner", 2.8, gaps=[(-3, 3)])
prop("counter", -5.6, 190, 5.0, 0.9, 1.05)
prop("post_boxes", 8.5, 188.5, 0.7, 5.0, 2.0, blocks="both")
prop("stove", -7.8, 198.6, 1.0, 1.0, 1.3, id="post_stove", light=True)
prop("radio_table", 0, 199, 2.4, 1.0, 0.9, id="radio_table")
prop("street_bench", 6, 192.3, 2.0, 0.6, 0.5)
spot("stove_2", "stove", -7.8, 198.6, "Stove, still warm", 6)
spot("handset", "radio", 0, 198.8, "The handset", 1, after="roll_over")
line(-9, 200, -9, 213, "yard", 2.4)
line(9, 200, 9, 213, "yard", 2.4)
line(-9, 213, 9, 213, "yard", 2.4)
prop("post_van", 0, 206, 2.0, 4.4, 2.2, turn=1.571, blocks="both", id="post_van", state="whole")

inside = lambda id: {"enters": ["any", id]}
scene = {
    "id": "cooper_street", "name": "Bondarnaya Street", "size": [-46, -22, 46, 216], "light": {"hour": 17.5, "dark": 0.45},
    "start": [[0, -13, S], [-1.6, -13.2, S], [1.6, -13.2, S], [3.2, -13, S]],
    "ground": ground, "walls": walls, "windows": windows, "buildings": buildings, "doors": doors, "props": props, "spots": spots,
    "infected": infected, "people": [], "cars": [],
    "places": {
        "laundry_yard": {"rect": [-15, -15, 30, 30], "name": "Laundry yard"},
        "cooper_street": {"rect": [-8, 15, 16, 169], "name": "Bondarnaya Street"},
        "crossroads": {"rect": [-30, 143, 67, 14], "name": "Crossroads"},
        "back_lane": {"rect": [31.5, 30, 5.5, 156], "name": "Back lane"},
        "garden_7": {"rect": [-30, 68, 6, 24], "name": "Garden behind No. 7"},
        "lane_south": {"rect": [31.5, 118, 5.5, 30]},
        "under_window": {"rect": [-8, 38, 16, 14]},
        "sees_queue": {"rect": [-8, 124, 16, 19]},
        "queue": {"rect": [-13, 145, 20, 10]},
        "glass": {"rect": [-10, 119.4, 3.6, 5.2], "steps": 14},
        "no_7": {"rect": [-24, 73, 16, 14], "name": "No. 7"},
        "workshop": {"rect": [8, 104, 16, 16], "name": "Workshop"},
        "chemist": {"rect": [-22, 114, 14, 12], "name": "Chemist"},
        "post_office": {"rect": [-9, 184.4, 18, 15.6], "name": "Post office"}},
    "tide": {"budget": 0},
    "course": [
        {"id": "begin", "when": {"start": True}, "do": [{"talk": "wake"}, {"goal": "get_up"}]},
        {"id": "armed", "when": {"has": "spade"}, "do": [{"flag": "sheet"}, {"goal_done": "get_up"}, {"goal": "street"}]},
        {"id": "table", "when": {"done": "pockets"}, "do": [{"goal_done": "get_up"}, {"goal": "street"}]},
        {"id": "walked_out", "when": inside("cooper_street"), "do": [{"goal": "street"}, {"goal_done": "get_up"}]},
        {"id": "waited", "when": {"after": 40}, "do": [{"flag": "sheet"}]},
        {"id": "sheet", "when": {"flag": "sheet"}, "do": [{"rise": "number_35"}, {"talk": "sheet"}]},
        {"id": "ilka", "when": inside("under_window"), "do": [{"talk": "ilka", "at": [8, 45], "hear": 18}]},
        {"id": "ilka_heard", "when": {"talk_over": "ilka"}, "do": [{"flag": "ilka_heard"}, {"goal": "ilka"}, {"talk": "ilka_offer", "at": [8, 45], "hear": 18},
            {"offer": "jar", "label": "Ask Lidia to drop a jar", "do": [{"noise": ["glass", -6, 62]}]}]},
        # Karpovich is out here, too, and nobody meets him
        {"id": "cart_lane", "when": inside("lane_south"), "do": [{"sound": ["cart", 27, 180], "loud": 75}]},
        {"id": "cart_street", "when": inside("sees_queue"), "do": [{"sound": ["cart", -26, 150], "loud": 60}]},
        {"id": "krohn", "when": {"flag": "came_back"}, "do": []},
        {"id": "first_in", "when": inside("post_office"), "do": [{"goal_done": "street"}, {"goal": "all_in"}]},
        {"id": "all_in", "when": {"enters": ["all_up", "post_office"]}, "do": [{"flag": "roll"}, {"goal_done": "all_in"}]},
        {"id": "too_long", "when": {"after": 45, "from": "first_in"}, "do": [{"flag": "roll"}]},
        {"id": "roll", "when": {"flag": "roll"}, "do": [{"talk": "roll_open", "at": [0, 199], "hear": 20}] +
            [{"talk": "roll_p%d" % n, "at": [0, 199], "hear": 20, "players": n} for n in (1, 2, 3, 4)] +
            [{"talk": "roll_close", "at": [0, 199], "hear": 20}, {"noise": ["radio", 0, 199]}]},
        # the radio itself is heard outside: whoever was woken and stands near comes to the door while the names are read.
        # The queue at the kitchen is too far away for it
        {"id": "radio_2", "when": {"after": 10, "from": "roll"}, "do": [{"noise": ["radio", 0, 199]}]},
        {"id": "radio_3", "when": {"after": 22, "from": "roll"}, "do": [{"noise": ["radio", 0, 199]}]},
        {"id": "roll_over", "when": {"talk_over": "roll_close"}, "do": [{"flag": "roll_over"}]},
        {"id": "handset", "when": {"done": "handset"}, "do": [{"choice": "question", "for": "whoever", "seconds": 25, "nobody": 2, "answers": [
            {"text": "Say your name", "do": [{"talk": "say_name", "at": [0, 199], "hear": 20}, {"flag": "answered"}]},
            {"text": "Say Lidia's name", "if": "ilka_heard", "do": [{"talk": "say_ilka", "at": [0, 199], "hear": 20}, {"goal_done": "ilka"}, {"flag": "answered"}]},
            {"text": "Say nothing", "do": [{"talk": "say_nothing", "at": [0, 199], "hear": 20}, {"flag": "answered"}]}]}]},
        {"id": "end_name", "when": {"talk_over": "say_name"}, "do": [{"end": "through"}]},
        {"id": "end_ilka", "when": {"talk_over": "say_ilka"}, "do": [{"end": "through"}]},
        {"id": "end_nothing", "when": {"talk_over": "say_nothing"}, "do": [{"end": "through"}]}]}

ids = [x["id"] for l in (buildings, doors, props, infected) for x in l]
assert len(ids) == len(set(ids)), [i for i in ids if ids.count(i) > 1]
with open(OUT, "w") as f:
    f.write("{\n")
    for i, (k, v) in enumerate(scene.items()):
        end = "\n" if i == len(scene) - 1 else ",\n"
        if isinstance(v, list) and v and isinstance(v[0], dict):
            f.write(json.dumps(k) + ": [\n" + ",\n".join("  " + json.dumps(e) for e in v) + "]" + end)
        else:
            f.write(json.dumps(k) + ": " + json.dumps(v) + end)
    f.write("}\n")
print(len(walls), "walls", len(props), "props", len(spots), "spots", len([i for i in infected if i["players"] == 1]), "infected alone")
