#!/usr/bin/env python3
"""Writes dead_ground/data/scenes/day_before.json: the road, OP North, the way through the town, the man in the square.
Change it here, not in the .json. Its words are in day_before.words.json.

    python3 dev/make_day.py

Metres, x to the east, z to the south.
"""
import json
import math
import os

import posts

HERE = os.path.dirname(os.path.abspath(__file__))
P, H = 3.142, 1.571
SIZE = [-300, -244, 400, 90]

points = dict(start=[-300, -200], north=[-40, -200], east_end=[70, -200], corner=[-40, -40], cross=[110, -40], up=[110, -200], down=[110, 90],
              square=[215, -40], bend=[380, -40], echo=[380, 90])
ways = [("start", "north", 12), ("north", "corner", 11), ("corner", "cross", 10), ("cross", "square", 9), ("square", "bend", 9), ("bend", "echo", 11),
        ("cross", "up", 10), ("cross", "down", 10), ("north", "east_end", 11)]


def strip(a, b, half):
    (x0, z0), (x1, z1) = points[a], points[b]
    return [min(x0, x1) - half, min(z0, z1) - half, abs(x1 - x0) + 2 * half, abs(z1 - z0) + 2 * half]


# Houses: x, z, wide, deep, and on which side the door is
houses = [
    (-132, -238, 18, 14, "s"), (-104, -238, 16, 14, "s"), (-132, -186, 18, 12, "n"), (-24, -186, 18, 12, "n"), (0, -238, 18, 14, "s"),
    (-66, -150, 14, 14, "e"), (-26, -140, 12, 16, "w"), (-66, -110, 14, 16, "e"), (-26, -100, 12, 16, "w"),
    (-20, -66, 18, 14, "s"), (4, -66, 16, 14, "s"), (28, -66, 18, 14, "s"), (54, -66, 16, 14, "s"), (78, -66, 18, 14, "s"),
    (-16, -30, 18, 14, "n"), (10, -30, 16, 14, "n"), (34, -30, 18, 14, "n"), (60, -30, 16, 14, "n"), (82, -30, 16, 14, "n"),
    (122, -66, 16, 14, "s"), (144, -66, 18, 14, "s"), (168, -66, 16, 14, "s"), (190, -66, 18, 14, "s"),
    (122, -30, 16, 14, "n"), (144, -30, 18, 14, "n"), (168, -30, 18, 14, "n"),
    (214, -66, 16, 14, "s"), (236, -66, 18, 14, "s"), (260, -66, 16, 14, "s"), (282, -66, 18, 14, "s"),
    (186, -8, 14, 18, "e"), (186, 16, 14, 18, "e"), (206, 42, 18, 14, "n"), (230, 42, 18, 14, "n"), (254, 42, 18, 14, "n"),
    (288, -28, 14, 18, "w"), (288, -4, 14, 18, "w"), (288, 20, 14, 18, "w"),
    (84, 2, 14, 16, "e"), (84, 26, 14, 16, "e"), (122, 2, 14, 16, "w"), (122, 26, 14, 16, "w"),
    (84, -100, 14, 16, "e"), (84, -130, 14, 16, "e"), (122, -100, 14, 16, "w"), (122, -130, 14, 16, "w"), (330, -66, 16, 14, "s"), (346, 0, 14, 18, "e")]
walls, buildings, homes = [], [], []
for i, (x, z, w, d, side) in enumerate(houses):
    id = f"house_{i + 1}"
    c = [[x, z], [x + w, z], [x + w, z + d], [x, z + d]]
    walls += [{"from": c[k], "to": c[(k + 1) % 4], "height": 6.0, "kind": "house", "hides": True, "stops": True} for k in range(4)]
    buildings.append(dict(id=id, name="", rect=[x, z, w, d], enter=False, height=6.0, rooms=[]))
    at, facing = {"n": ([x + w / 2, z - 0.8], -H), "s": ([x + w / 2, z + d + 0.8], H), "w": ([x - 0.8, z + d / 2], P), "e": ([x + w + 0.8, z + d / 2], 0)}[side]
    homes.append(dict(id=id, at=at, facing=facing, room=5))
buildings[4]["name"] = "Bread"
homes[4].update(id="bakery", shop=True)
buildings[28]["name"] = "Chemist"  # shut early: nobody's home


def prop(id, kind, x, z, w, d, height, blocks="walk", turn=0, **more):
    return dict(id=id, kind=kind, at=[x, z], size=[w, d], height=height, turn=turn, blocks=blocks, **more)


props = [
    prop("shelter", "bus_shelter", -76, -191.6, 2.4, 0.8, 2.4), prop("sandbags_1", "sandbags", -58, -208, 8, 0.8, 1.0), prop("sandbags_2", "sandbags", -47, -208, 8, 0.8, 1.0),
    prop("gate_hut", "hut", -29, -210.5, 2.4, 2.4, 2.5, "both"), prop("tent_1", "tent", -56, -228, 10, 6, 2.8, "both"), prop("tent_2", "tent", -40, -228, 10, 6, 2.8, "both"),
    prop("drum", "drums", -86.5, -169.5, 0.8, 0.8, 0.9), prop("parcels", "crates", -109, -173, 2, 1.2, 1.1),
    prop("fountain", "fountain", 262, 18, 5, 5, 0.8), prop("tree_1", "tree", 214, 34, 0.5, 0.5, 7), prop("tree_2", "tree", 280, 34, 0.5, 0.5, 7), prop("tree_3", "tree", 280, -26, 0.5, 0.5, 7),
    prop("bench_1", "bench", 226, 34, 1.8, 0.5, 0.5, "none"), prop("bench_2", "bench", 262, 34, 1.8, 0.5, 0.5, "none")]
wire = [[[-66, -240], [-66, -208]], [[-66, -208], [-62, -208]], [[-42, -208], [-34.5, -208]], [[-27.5, -208], [-20, -208]], [[-20, -208], [-20, -240]]]
for i, ((x0, z0), (x1, z1)) in enumerate(wire):
    props.append(prop(f"wire_{i + 1}", "wire", (x0 + x1) / 2, (z0 + z1) / 2, round(math.dist([x0, z0], [x1, z1]), 2), 0.5, 1.1, "walk", round(math.atan2(z1 - z0, x1 - x0), 3)))

# It is evening, and the last one on which everything burns: a lamp every 40 m along the roads, light in the windows, floods at the post
lights = []


def light(kind, x, z, high, reach, of="town"):
    lights.append(dict(id=f"{kind}_{len(lights) + 1}", kind=kind, at=[round(x, 1), round(z, 1)], high=high, reach=reach, **({"from": of} if of else {})))


for a, b, _ in ways:
    (x0, z0), (x1, z1) = points[a], points[b]
    long = math.dist(points[a], points[b])
    if a == "start":
        continue  # the road in from outside is dark
    for k in range(int(long // 40)):
        t = (k * 40 + 24) / long
        side = 5.2 if k % 2 else -5.2
        x, z = x0 + (x1 - x0) * t - (z1 - z0) / long * side, z0 + (z1 - z0) * t + (x1 - x0) / long * side
        if any(math.dist((x, z), l["at"]) < 16 for l in lights):
            continue
        light("lamp", x, z, 5, 15)
        props.append(prop(f"lamp_post_{len(lights)}", "lamp_post", x, z, 0.3, 0.3, 5.0))
for x, z in ((-61, -209.5), (-34, -209.5), (-76, -190), (232, -8), (262, 26), (232, 22)):
    light("lamp", x, z, 6, 19 if z < -100 else 16)
    props.append(prop(f"lamp_post_{len(lights)}", "lamp_post", x, z, 0.3, 0.3, 6.0))
for x, z in ((373.5, 73), (386.5, 73)):
    light("lamp", x, z, 6, 16, None)
    props.append(prop(f"lamp_post_{len(lights)}", "lamp_post", x, z, 0.3, 0.3, 6.0))
props += [prop("echo_bags_1", "sandbags", 373.2, 74.4, 5, 0.8, 1.0, "walk"), prop("echo_bags_2", "sandbags", 387, 74.4, 5, 0.8, 1.0, "walk"),
          prop("echo_tent", "tent", 391, 81, 8, 6, 2.8, "both"), prop("echo_crates", "crates", 371, 78, 2, 1.2, 1.1)]
for i, h in enumerate(homes):
    if i % 5 not in (1, 3):  # two in five are already asleep, or gone
        out = (math.cos(h["facing"]), math.sin(h["facing"]))
        light("window", h["at"][0] - out[1] * 3.4, h["at"][1] + out[0] * 3.4, 1.8, 5)

RED, YELLOW = "#a63a32", "#d9a92b"
look = dict(
    polina=dict(model="woman_a", coat="#cfc8ba", hat=RED), anatoly=dict(model="man_b", coat="#d0702c", legs="#28344a"), vera=dict(model="woman_b", coat="#2f5a43", hat="#8d8f91"),
    ivan=dict(model="man_a", coat="#8d9095", legs="#8d9095", hat="#1f2022"), semyon=dict(model="man_b", coat="#7a5233", hat="#5b4632"), oleg=dict(model="man_b", coat="#6d4a48", hat="#4a4a44"),
    man=dict(model="man_a", coat=YELLOW, legs="#3a3a34", hat=""), nina=dict(model="woman_a", coat="#eeece6", legs="#3a3a3e", hat=""))


def person(id, x, z, day, **more):
    return dict(id=id, name=id.capitalize(), keep=True, at=[x, z], look=look[id], day=day, **more)


FALLS = [245, 8]
people = [
    person("polina", -78, -193, [dict(do="bus", at="north_stop")], lines=[["Опять нет связи.", "No signal again."], ["Сестра не отвечает. С утра.", "My sister isn't answering. Since this morning."]]),
    dict(count=3, at=[-74, -193.4], day=[dict(do="bus", at="north_stop"), dict(do="leave")]),
    person("vera", -33, -205.6, [dict(do="stand", at=[-33, -205.6], seconds=[40, 60]), dict(do="stand", at="beige_door", seconds=[30, 40])], facing=-H, lines=[["Что говорят по радио?", "What are they saying on the radio?"]]),
    person("ivan", -104, -181, [dict(do="load", at="van_door", seconds=[4, 7]), dict(do="stand", at="parcels", carry=True, seconds=[2, 4])], lines=[["По радио одна ругань.", "Nothing on the radio but swearing."]]),
    person("semyon", -88.6, -169.5, [], facing=0.0, lines=[["Не торопи.", "Don't rush me."]]),
    person("oleg", -84.4, -169.5, [], facing=P, lines=[["Твой ход.", "Your turn."]]),
    dict(id="man", name="", keep=True, at=[279, -33], look=look["man"], day=[], facing=H, nerve=9.0),
    dict(id="nina", name="Nina", keep=True, at=[266, -50.5], look=look["nina"], day=[], facing=H, nerve=9.0),
    dict(count=5, at=[40, -48], day="stroller"), dict(count=5, at=[150, -48], day="talker"), dict(count=3, at=[100, -48], day="stroller")]
for i in range(18):
    turn = 0.55 + i * (2 * P - 1.1) / 17 - H  # a ring that is open to the north, where he comes from
    far = 8.6 + (i % 3) * 1.1
    x, z = FALLS[0] + far * math.cos(turn), FALLS[1] + far * math.sin(turn)
    people.append(dict(id=f"crowd_{i + 1}", keep=False, at=[round(x, 1), round(z, 1)], facing=round(math.atan2(FALLS[1] - z, FALLS[0] - x), 2), day=[], nerve=3.0, home=f"house_{31 + i % 8}"))

roads = dict(
    points=points, ways=[dict(zip(("from", "to", "speed"), w)) for w in ways],
    **{"in": ["echo", "echo", "echo", "down", "start"]}, out=["start", "up", "up"], flee="up", gate=dict(point="up", every=[1.8, 3.0]),
    moving=16, every=[3.5, 7.0], follow=14, stops=[dict(id="north_stop", at=[-76, -198.4])], parking=[],
    lines=[dict(id="4", car="bus", **{"in": "start"}, out="east_end", stops=["north_stop"], first=20, every=9999, driver="anatoly", riders=3)])

cars = [
    dict(id="patrol", kind="estate", at=[-282, -198.4], facing=0, look=dict(paint="#59604a"), players=True, engine=True),
    dict(id="van", kind="post_van", at=[-103, -184.4], facing=0, owner="ivan"), dict(id="beige", kind="small_car", at=[-13, -205.4], facing=0, look=dict(paint="#c8b88f"), owner="vera"),
    dict(id="loading", kind="small_car", at=[52, -45.8], facing=0),
    dict(id="wreck_1", kind="small_car", at=[101, -38.6], facing=0.5, state="damaged"), dict(id="wreck_2", kind="van", at=[104, -42.4], facing=2.6, state="damaged"),
    dict(id="empty_1", kind="small_car", at=[156, -38.4], facing=0.1, state="damaged", doors=True), dict(id="empty_2", kind="estate", at=[161, -41.8], facing=3.0, state="damaged", doors=True),
    dict(id="ambulance", kind="ambulance", at=[204, -34.8], facing=0.05, state="damaged", doors=True)]


def when(id, w, *do):
    return dict(id=id, when=w, do=list(do))


man = dict(at=FALLS, hear=45)
course = [
    when("radio", dict(after=1), dict(goal="radio"), dict(talk="radio"), dict(offer="radio_off", label="Turn the radio off", do=[dict(flag="radio_off")])),
    when("radio_off", dict(flag="radio_off"), dict(hush=True), dict(goal_done="radio"), dict(goal="north", at=[-46, -212], by=[[-170, -199], [-60, -200]])),
    when("drives_on", dict(enters=["any", "on_the_road"]), dict(goal="north", at=[-46, -212], by=[[-170, -199], [-60, -200]])),  # with it on, too
    when("decide", {"after": 4, "from": "radio_off"}, dict(talk="decide"), dict(talk="decide_2", players=2)),
    when("book", dict(enters=["any", "gate"]), dict(talk="gate_book", at=[-31.5, -211.5], hear=22), *[dict(talk=f"gate_book_{n}", at=[-31.5, -211.5], hear=22, players=n) for n in (2, 3, 4)],
         dict(talk="gate_book_end", at=[-31.5, -211.5], hear=22)),
    when("hollis", dict(enters=["any", "op_north"]), dict(talk="hollis", at=[-46, -218], hear=22), dict(goal_done="north"), dict(goal="echo", at=[380, 70], by=[points[p] for p in ("north", "corner", "cross", "square", "bend")])),
    when("no_need_to_ask", dict(enters=["any", "upper_town"]), dict(goal_done="north"), dict(goal="echo", at=[380, 70], by=[points[p] for p in ("north", "corner", "cross", "square", "bend")])),
    when("man_comes", dict(enters=["any", "square"]), dict(tell="man", what=dict(walk=FALLS, fear=60))),
    when("man", dict(person_at=["man", FALLS, 1.5]), dict(silence="square", seconds=600), dict(tell="man", what=dict(act="kneel")), dict(talk="man", all=True, **man)),
    when("nina", dict(talk_over="man"), dict(tell="nina", what=dict(walk=[246.2, 9]))),
    when("nina_kneels", dict(person_at=["nina", [246.2, 9], 1.5]), dict(tell="nina", what=dict(act="kneel")), dict(talk="nina", all=True, **man)),
    when("crowd_goes", {"after": 8, "from": "nina_kneels"}, dict(tell="all", near=[245, 8, 16], what=dict(day=[dict(do="in")])), dict(tell="man", what=dict(act="lie")), dict(tell="nina", what=dict(act="kneel"))),
    when("over", dict(enters=["all_up", "echo_road"]), dict(goal_done="echo"), dict(end="through"))]

WEST = dict(clothes="soldier")
scene = dict(
    id="day_before", name="The day before", size=SIZE, light=dict(hour=18.5, dark=0.4, night=True), lights=lights, kit=["torch"], their_car="patrol",
    start=[[-283, -195.2, -H], [-285, -195.2, -H], [-283, -193.8, -H], [-285, -193.8, -H]],
    ground=[dict(kind="grass", rect=[SIZE[0], SIZE[1], SIZE[2] - SIZE[0], SIZE[3] - SIZE[1]]), dict(kind="yard", rect=[-66, -240, 46, 32]), dict(kind="pavement", rect=[203, -34, 82, 74])]
    + [dict(kind="pavement", rect=strip(a, b, 7)) for a, b, _ in ways[1:]] + [dict(kind="road", rect=strip(a, b, 3.6)) for a, b, _ in ways],
    walls=walls, windows=[], buildings=buildings, doors=[], props=props, spots=[], infected=[], people=people, cars=cars, roads=roads,
    town=dict(
        tension=0, keep=0,
        zones=[dict(name="square", at=[245, 8], reach=42, floor=22, words="near_square"), dict(name="near_square", at=[195, -20], reach=48, floor=24),
               dict(name="upper_town", at=[80, -45], reach=115, floor=21)],
        places=dict(north_stop=[-76, -193], van_door=[-107, -181.8], parcels=[-109, -175], beige_door=[-13, -207.6],
                    corners=[[-30, -48], [20, -48], [60, -48], [100, -48], [20, -33], [58, -33], [118, -48], [150, -48], [180, -48], [140, -33], [103, -20], [118, 20]],
                    square=[[128, -48], [129.2, -48], [160, -48], [161.2, -48], [60, -47.5], [61.2, -47.5]], bench=[[225, 34], [227, 34], [261, 34], [263, 34]]),
        homes=homes, queues=[], away=[[-296, -194], [104, -196], [104, 86]]),
    places=dict(on_the_road=dict(at=[-215, -198], radius=20), gate=dict(at=[-31, -205], radius=6), op_north=dict(at=[-46, -217], radius=9, name="OP North"), upper_town=dict(rect=[-50, -70, 160, 54], name="Ostrel"),
                square=dict(at=[245, 0], radius=34, name="The square"), echo_road=dict(at=[380, 70], radius=9, name="The road to Echo")),
    tide=dict(budget=0), next="echo_eve",
    crew=dict(folk=dict(hollis=dict(at=[-46, -219.5], side="west", facing=H, look=WEST, name="Hollis"), amory=dict(at=[-31.5, -211.5], side="west", facing=H, look=WEST, name="Amory"),
                        west_1=dict(at=[-54, -213], side="west", facing=H, look=WEST), west_2=dict(at=[-40, -214], side="west", facing=2.2, look=WEST),
                        # somebody stands where the road to Echo begins, so that the end isn't an empty road
                        echo_1=dict(at=[375.4, 75.5], side="west", facing=-H, look=WEST), echo_2=dict(at=[384.8, 76.2], side="west", facing=-H, look=WEST))),
    course=course)
posts.put(scene, posts.op_north())
posts.put(scene, posts.road([[-300, -200], [-140, -200]], power=8.6))


def dump(o, ind=0):
    pad = " " * (ind + 1)
    if isinstance(o, dict) and ind < 2:
        return "{\n" + ",\n".join(pad + json.dumps(k) + ": " + dump(v, ind + 1) for k, v in o.items()) + "\n" + " " * ind + "}"
    if isinstance(o, list) and o and isinstance(o[0], dict):
        return "[\n" + ",\n".join(pad + json.dumps(v, ensure_ascii=False) for v in o) + "\n" + " " * ind + "]"
    return json.dumps(o, ensure_ascii=False)


if __name__ == "__main__":         # make_first_night.py takes the scene from here, too
    with open(os.path.join(HERE, "..", "dead_ground", "data", "scenes", "day_before.json"), "w", encoding="utf-8") as f:
        f.write(dump(scene) + "\n")
