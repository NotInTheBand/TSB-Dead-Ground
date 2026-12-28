#!/usr/bin/env python3
"""Writes dead_ground/data/scenes/echo_home.json: OP Echo as a safehouse. Change it here, not in the .json.

    python3 dev/make_echo.py

Metres around the stove, x to the east, z to the south, after the story's sketch of the place.
"""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
H = 1.571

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


def dump(o, ind=0):
    pad = " " * (ind + 1)
    if isinstance(o, dict) and ind < 2:
        return "{\n" + ",\n".join(pad + json.dumps(k) + ": " + dump(v, ind + 1) for k, v in o.items()) + "\n" + " " * ind + "}"
    if isinstance(o, list) and o and isinstance(o[0], dict):
        return "[\n" + ",\n".join(pad + json.dumps(v, ensure_ascii=False) for v in o) + "\n" + " " * ind + "]"
    return json.dumps(o, ensure_ascii=False)


with open(os.path.join(HERE, "..", "dead_ground", "data", "scenes", "echo_home.json"), "w", encoding="utf-8") as f:
    f.write(dump(scene) + "\n")
