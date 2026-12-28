#!/usr/bin/env python3
"""Writes OP Echo twice into dead_ground/data/scenes: echo_eve.json, before the first wave, with refugees on the road, and
echo_home.json, afterwards, as a safehouse. The same yard in the same metres. Change it here, not in the .json.

    python3 dev/make_echo.py

Metres around the stove, x to the east, z to the south, after the story's sketch of the place.
"""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
P, H = 3.142, 1.571

points = dict(
    gate_town=[-32, -4], gate_south=[31, 12], pay_table=[10, 13], counter=[10, 12], west_kitchen=[-14, -3], ru_tents=[16, -9],
    medic_tent=[21, -5.5], mother_tent=[-18, 5], generator=[-17, 17.2], generator_tank=[-19, 17.2], generator_belt=[-17, 19.7],
    generator_plug=[-14.8, 18], wire_gap=[-29, 12], wire_store=[-10, 21], watch_post=[-28, -13], bus=[-55.5, -6], last_position=[70, -20])

RU = dict(model="man_b", legs="#4b4a3a")
WEST = dict(clothes="soldier")
CLOTHES = {"belova": dict(model="woman_a", coat="#5c5a46", legs="#4b4a3a", hat="#4a3f35"), "mother": dict(model="woman_b", coat="#6f5550", legs="#26282c", hat="#5a5f66")}


def one(x, z, side, facing=0.0, **more):
    return dict(at=[x, z], side=side, facing=facing, **more)


folk = dict(
    marsh=one(-21, 16, "west", 0.4), cook=one(-15, -4, "west", 0.8), belova=one(14, -7, "ru", 2.4), lapin=one(10, 15.5, "ru", -H),
    mother=one(-18, 5, "town", 0.2), ru_medic=one(22, -4.5, "ru", 2.6), ru_guard=one(-27, -14, "ru", 3.4),
    zakhar=one(18, 1.5, "ru", 3.1), timur=one(21.5, 1.5, "ru", 3.1), lyosha=one(25, 1.5, "ru", 3.1), kostya=one(-28, 11, "ru", 2.6),
    west_a=one(-6.5, -2.5, "west", 0.4, talks=True), west_b=one(-7.3, 1.2, "west", -0.2, talks=True), west_c=one(-4.8, 4, "west", -0.7, talks=True),
    ru_a=one(6.5, -2.5, "ru", 2.8, talks=True), ru_b=one(7.1, 1.2, "ru", 3.3, talks=True), ru_c=one(5.7, 4.5, "ru", 3.8, talks=True))
for id, who in folk.items():
    who["look"] = CLOTHES.get(id) or (WEST if who["side"] == "west" else dict(RU, coat=["#5c5a46", "#646049", "#56543f"][len(id) % 3], hat="#4a3f35"))

tents = [[-22.5, -19.6, 10, 6], [-10.8, -19.6, 10, 6], [-22.5, -11.6, 10, 6], [5.8, -18.3, 10, 6], [18.3, -18.3, 10, 6], [19.2, -10.4, 10, 3.5]]
wire = [[[-32, -8], [-27.5, -22.5], [25, -22.5], [32.5, -7.5], [31.8, 8.5]], [[-33, 1.3], [-29.8, 9.5]], [[-28.8, 14.5], [-27.5, 24], [19.2, 24], [23.6, 20]]]


def prop(id, kind, x, z, w, d, height, blocks="both", turn=0, **more):
    return dict(id=id, kind=kind, at=[x, z], size=[w, d], height=height, turn=turn, blocks=blocks, **more)


props = [prop(f"tent_{i + 1}", "tent", x + w / 2, z + d / 2, w, d, 2.8) for i, (x, z, w, d) in enumerate(tents)]
props += [
    prop("generator", "generator", -17, 18.4, 2.4, 1.4, 1.3, "walk"), prop("fuel", "drums", -19.6, 18.8, 0.8, 0.8, 0.9, "walk"),
    prop("wire_store", "wire_rolls", -10, 22.4, 3, 1, 0.9, "walk"), prop("counter", "counter_table", 10, 14.4, 7, 0.9, 0.9, "walk"),
    prop("kitchen", "field_kitchen", -15.6, -2.4, 2, 1.2, 1.3, "walk"), prop("bus", "bus", -58, -8, 8, 2.4, 2.8, "both", 0.1, state="damaged"),
    prop("stove", "stove", 0, 0, 1.1, 1.1, 1.1, "walk")]
for i, line in enumerate(wire):
    for k in range(len(line) - 1):
        (x0, z0), (x1, z1) = line[k], line[k + 1]
        props.append(dict(id=f"wire_{i}_{k}", kind="wire", at=[round((x0 + x1) / 2, 2), round((z0 + z1) / 2, 2)],
                          size=[round(((x1 - x0) ** 2 + (z1 - z0) ** 2) ** 0.5, 2), 0.6], height=1.1,
                          turn=round(__import__("math").atan2(z1 - z0, x1 - x0), 3), blocks="walk"))

scene = dict(
    id="echo_home", name="OP Echo", size=[-80, -45, 90, 45], light=dict(hour=15.5, dark=0.2),
    start=[[-3, 6, -H], [-1, 6, -H], [1, 6, -H], [3, 6, -H]],
    ground=[dict(kind="grass", rect=[-80, -45, 170, 90]), dict(kind="yard", rect=[-32, -22.5, 64, 46.5]), dict(kind="road", rect=[-80, -8.5, 48, 7]),
            dict(kind="road", rect=[32, 8.5, 58, 7])],
    walls=[], windows=[], buildings=[], doors=[], props=props,
    spots=[dict(id="stove", kind="stove", at=[0, 0], label="The stove", seconds=3)],
    infected=[], people=[], cars=[],
    places=dict(yard=dict(rect=[-32, -22.5, 64, 46.5], name="OP Echo"), south_gate=dict(at=[36, 12], radius=5, name="The south gate")),
    tide=dict(budget=0),
    crew=dict(sight="owner", words="echo_words", jobs="jobs_echo", points=points, folk=folk, comes_from=[[-70, -30], [-74, -6], [-66, 24]]),
    course=[dict(id="begin", when=dict(start=True), do=[dict(goal="south", text="Go on south when you are ready")]),
            dict(id="out", when=dict(enters=["all_up", "south_gate"]), do=[dict(goal_done="south"), dict(end="through")])])


# ---------------------------------------------------------------- the eve: West alone, the gate has its frames, people on the road

eve_folk = dict(
    marsh=one(-21, 2, "west", P), doyle=one(-24, -1, "west", P), cook=one(-15, -4, "west", 0.8),
    gate_1=one(-29.5, -9, "west", P), gate_2=one(-30.5, 2.5, "west", P), corner_1=one(-26.5, -12, "west", 3.6), corner_2=one(-25, -14.5, "west", 3.8),
    wire_1=one(-26.5, 11, "west", P), wire_2=one(-25.5, 14, "west", P), south_1=one(28, 9.5, "west", 0), south_2=one(26.5, 14, "west", 0))
for who in eve_folk.values():
    who["look"] = WEST
far_houses = [(-90, -34, 14, 12), (-128, -40, 16, 12), (-110, 12, 14, 12), (-160, -44, 16, 12), (-160, 10, 16, 12), (-196, -36, 16, 12), (-196, 14, 16, 12)]
walls, buildings, homes = [], [], []
for i, (x, z, wide, deep) in enumerate(far_houses):
    c = [[x, z], [x + wide, z], [x + wide, z + deep], [x, z + deep]]
    walls += [{"from": c[k], "to": c[(k + 1) % 4], "height": 5.5, "kind": "house", "hides": True, "stops": True} for k in range(4)]
    buildings.append(dict(id=f"house_{i + 1}", name="", rect=[x, z, wide, deep], enter=False, height=5.5, rooms=[]))

eve = dict(scene)
eve.update(
    id="echo_eve", name="OP Echo, the first evening", size=[-230, -60, 90, 60], light=dict(hour=16.5, dark=0.35),
    start=[[-10, 2, P], [-10, 4, P], [-10, 6, P], [-10, 0, P]],
    ground=[dict(kind="grass", rect=[-230, -60, 320, 120]), dict(kind="yard", rect=[-32, -22.5, 64, 46.5]), dict(kind="pavement", rect=[-230, -11.5, 196, 14]),
            dict(kind="road", rect=[-230, -8.1, 198, 7.2]), dict(kind="road", rect=[32, 8.5, 58, 7])],
    walls=walls, buildings=buildings,
    doors=[{"id": "gate_town", "from": [-32, -8], "to": [-33, 1.3], "open": True, "kind": "gate", "label": "The wire at the gate"}],
    props=[x for x in props if x["id"] != "bus"],
    cars=[dict(id="empty_1", kind="small_car", at=[-104, -1.2], facing=0.3, state="damaged", doors=True)],
    roads=dict(points=dict(town=[-230, -4.5], bend=[-120, -4.5], gate=[-42, -4.5]), ways=[dict(**{"from": "town", "to": "bend"}, speed=10), dict(**{"from": "bend", "to": "gate"}, speed=8)],
               **{"in": ["town"], "out": ["town"]}, flee="town", dead_ends=["gate"], moving=0, every=[9999, 9999], stops=[], parking=[], lines=[]),
    town=dict(tension=20, keep=0, places={}, homes=[], queues=[], away=[[88, 12], [84, 30]]),
    refugees=dict(door="gate_town", before=[-42, -2], inside=[-8, 9], leave=[], round=[-22, 34], round_far=[60, 26], waits=25, road_from="town", road_to="gate", **{"from": [-118, 1]},
                  groups=[dict(after=20, many=4), dict(after=50, many=5, car="small_car"), dict(after=80, many=7, car="small_car", bitten=1, falls=100), dict(after=110, many=4)]),
    crew=dict(words="echo_words", points=dict(gate_town=[-32, -4], watch_post=[-28, -13], yard=[-8, 9]), folk=eve_folk),
    places=dict(yard=dict(rect=[-32, -22.5, 64, 46.5], name="OP Echo")),
    course=[dict(id="begin", when=dict(after=1), do=[dict(talk="marsh", at=[-21, 2], hear=40), dict(goal="hold", text="Hold Echo")])])


def dump(o, ind=0):
    pad = " " * (ind + 1)
    if isinstance(o, dict) and ind < 2:
        return "{\n" + ",\n".join(pad + json.dumps(k) + ": " + dump(v, ind + 1) for k, v in o.items()) + "\n" + " " * ind + "}"
    if isinstance(o, list) and o and isinstance(o[0], dict):
        return "[\n" + ",\n".join(pad + json.dumps(v, ensure_ascii=False) for v in o) + "\n" + " " * ind + "]"
    return json.dumps(o, ensure_ascii=False)


for one_scene in (scene, eve):
    with open(os.path.join(HERE, "..", "dead_ground", "data", "scenes", one_scene["id"] + ".json"), "w", encoding="utf-8") as f:
        f.write(dump(one_scene) + "\n")
