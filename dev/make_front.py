#!/usr/bin/env python3
"""Writes dead_ground/data/scenes/front.json: the front line. Crossroads with both armies, a birch wood, a lone post, a river with a
bridge that two posts fight over. Change it here, not in the .json. Its words are in front.words.json.

    python3 dev/make_front.py

Metres, x to the east, z to the south.
"""
import json
import math
import os
import random

HERE = os.path.dirname(os.path.abspath(__file__))
H = 1.571
SIZE = [-90, -12, 90, 638]

# who: place, side, where they look in degrees (-90 is north)
folk = {
    "nance": ([-1.5, 118], "west", -90),
    "west_n2": ([3, 118], "west", -60),
    "west_n3": ([7, 122], "west", 90),
    "west_n4": ([-4, 121], "west", 180),
    "gurin": ([1.2, 117.5], "ru", -90),
    "ru_g2": ([6, 126], "ru", 0),
    "ru_g3": ([4.2, 125.5], "ru", 45),
    "ru_g4": ([-6, 124], "ru", 135),
    "lone": ([0.5, 300.4], "west", -90),
    "pryce": ([0.8, 507.5], "west", -90),
    "west_1": ([-6, 508.5], "west", 90),
    "west_p3": ([-4, 508.5], "west", 90),
    "west_p4": ([4, 508.5], "west", 90),
    "west_p5": ([6, 508.5], "west", 90),
    "west_p6": ([9, 509], "west", 45),
    "sadov": ([-0.8, 572], "ru", -90),
    "ru_1": ([-6, 571.5], "ru", -90),
    "ru_s3": ([-4, 571.5], "ru", -90),
    "ru_s4": ([4, 571.5], "ru", -90),
    "ru_s5": ([6, 571.5], "ru", -90),
    "ru_s6": ([9, 571], "ru", -45),
}
names = dict(nance="Cpl. Nance", gurin="Sgt. Gurin", pryce="Lt. Pryce", sadov="Lt. Sadovsky")
RU = dict(clothes="soldier_east", model="man_b", coat="#5c5a46", legs="#4b4a3a", hat="#4a3f35")
for id, (at, side, look) in folk.items():
    folk[id] = dict(at=at, side=side, facing=round(math.radians(look), 3), look=dict(clothes="soldier") if side == "west" else RU, name=names.get(id, ""))

posts = {
    "mixed": {"side": "mixed", "at": [0, 118], "men": ["nance", "gurin", "west_n2", "west_n3", "west_n4", "ru_g2", "ru_g3", "ru_g4"], "begins": 30, "lines": {"friend": "mixed_call"}},
    "lone": {"side": "west", "at": [0, 300], "men": ["lone"], "begins": -100, "asks": True, "minds": {"west": 0}, "lines": {"call": "lone_warning", "others": "lone_russians", "answer": "lone_answer", "open": "lone_open"}},
    "north": {"side": "west", "at": [0, 510], "men": ["pryce", "west_1", "west_p3", "west_p4", "west_p5", "west_p6"], "begins": -20, "fights": "south", "left": 4, "lines": {"pass": "bridge_west", "stopped": "cloth", "truth": "truth_west"}},
    "south": {"side": "ru", "at": [0, 570], "men": ["sadov", "ru_1", "ru_s3", "ru_s4", "ru_s5", "ru_s6"], "begins": -10, "fights": "north", "left": 4, "lines": {"pass": "bridge_east", "man_shouts": "kostya_shouts", "truth": "truth_east"}}
}


def prop(id, kind, x, z, w, d, height, blocks="walk", turn=0, **more):
    return dict(id=id, kind=kind, at=[round(x, 1), round(z, 1)], size=[w, d], height=height, turn=turn, blocks=blocks, **more)


props = [prop("stove", "stove", 6, 124, 1.1, 1.1, 1.1), prop("bags_1", "sandbags", 6.5, 114, 4, 0.8, 1.0), prop("tent", "tent", -5.5, 111.3, 7, 2.6, 2.6, "both"),
         prop("van", "post_van", 1.3, 540.8, 2.2, 4.6, 2.2, "both", state="damaged")]
for i, (x0, x1, z) in enumerate([(-8, -3, 510), (3, 10, 510), (-8, -3, 570), (3, 10, 570)]):
    props.append(prop(f"bank_{i + 1}", "sandbags", (x0 + x1) / 2, z, x1 - x0, 0.8, 1.0))
for i, x in enumerate((-3.4, 3.4)):
    props.append(prop(f"rail_{i + 1}", "railing", x, 540, 44, 0.3, 1.1, "walk", H))
for i, (x, z) in enumerate(((-5, 507), (5, 507), (-5, 573), (5, 573))):
    props.append(prop(f"lamp_post_{i + 1}", "lamp_post", x, z, 0.3, 0.3, 3.0))
dice = random.Random(4)
# Between the posts: what others left on the road, with something in it for whoever stops to look
props += [prop("truck", "army_truck", 1.6, 208, 2.6, 7, 2.8, "both", 0.25, state="damaged"), prop("truck_crates", "crates", -2.6, 212.5, 1.8, 1.6, 1.4, "both", 0.3),
          prop("wreck", "small_car", -1.7, 404, 1.7, 3.8, 1.5, "both", 0.5, state="damaged"), prop("bags_road", "sandbags", 3.6, 409, 3.4, 0.8, 1.0)]
birches = []
while len(birches) < 170:
    x, z = dice.uniform(-79, -31), dice.uniform(201, 379)
    if all(math.dist((x, z), b) > 4.2 for b in birches) and abs(x + 55) > 1.5:
        birches.append((x, z))
props += [prop(f"birch_{i + 1}", "tree", x, z, 0.5, 0.5, 9, "both" if i % 3 == 0 else "walk") for i, (x, z) in enumerate(birches)]

farm = [-6, 301, 12, 8]
x, z, w, d = farm
corners = [[x, z], [x + w, z], [x + w, z + d], [x, z + d]]
walls = [{"from": corners[k], "to": corners[(k + 1) % 4], "height": 5, "kind": "house", "hides": True, "stops": True} for k in range(4)]
standers = [[17, 219], [-18, 398], [-48, 236], [-66, 268], [-44, 322], [-62, 352], [30, 170], [44, 178], [-46, 22], [52, 92], [36, 400], [44, 412]]

VAN = [-0.8, 541]
look = dict(polina=dict(model="woman_a", coat="#cfc8ba", hat="#a63a32"), anatoly=dict(model="man_b", coat="#d0702c", legs="#28344a"),
            vera=dict(model="woman_b", coat="#2f5a43", hat="#8d8f91"), ivan=dict(model="man_a", coat="#8d9095", legs="#8d9095", hat="#1f2022"))
people = [dict(id=id, name=id.capitalize(), keep=True, at=[-0.9, z], look=look[id], day=[], facing=0, fear=50) for id, z in zip(look, (538.6, 540, 541.6, 543.2))]

BRIDGE = [0, 540]
EAST = [[74, 532], [76, 540], [73, 547]]


def when(id, w, *do):
    return dict(id=id, when=w, do=list(do))


# Fires at the posts, and the lamps that each side has pointed at the other across the bridge
lights = [dict(id=f"{kind}_{i + 1}", kind=kind, at=[x, z], high=high, reach=reach) for i, (kind, x, z, high, reach) in enumerate((
    ("fire", 6, 124, 0.8, 9), ("lantern", -5.5, 114, 1.6, 8), ("lantern", 2.6, 299.6, 1.4, 7), ("lamp", -5, 507, 3, 17), ("lamp", 5, 507, 3, 17),
    ("lamp", -5, 573, 3, 17), ("lamp", 5, 573, 3, 17), ("fire", 8, 505.5, 0.8, 7), ("fire", -8, 574.5, 0.8, 7), ("lantern", 1.3, 537.4, 1.4, 6)))]

scene = dict(
    id="front", name="The front line", size=SIZE, light=dict(hour=20.0, dark=0.5, night=True), lights=lights, kit=["pistol", "torch"], start=[[-1, 44, H], [1, 44, H], [-1, 42, H], [1, 42, H]], yaw=round(math.pi, 4),
    ground=[dict(kind="grass", rect=[SIZE[0], SIZE[1], 180, 650]), dict(kind="road", rect=[-3.5, SIZE[1], 7, 650]), dict(kind="road", rect=[-90, 116.5, 180, 7]),
            dict(kind="yard", rect=[-12, 106, 24, 24]), dict(kind="ice", rect=[-90, 520, 180, 40]), dict(kind="road", rect=[-3.5, 518, 7, 44])],
    walls=walls, windows=[], buildings=[dict(id="farm", name="", rect=farm, enter=False, height=5, rooms=[])], doors=[], props=props,
    spots=[dict(id="stove", kind="stove", at=[6, 124], label="The stove", seconds=3),
           dict(id="crates", kind="search", at=[-2.6, 211.9], label="Crates off the truck", seconds=3, holds=[dict(thing="pistol_rounds", count=8), dict(thing="dressing", count=1)], for_each_two=True),
           dict(id="wreck_car", kind="search", at=[-1.2, 402.2], label="The car", seconds=3, holds=[dict(thing="tin", count=1), dict(thing="bottle", count=1), dict(thing="pistol_rounds", count=6)], for_each_two=True)],
    infected=[dict(id=f"stander_{i + 1}", kind="stander", at=at, facing=1.0, look=dict(clothes=["soldier", "soldier_east", "coat_grey", "work_blue"][i % 4])) for i, at in enumerate(standers)],
    people=people, cars=[], roads={},
    town=dict(tension=0, keep=0, places={}, homes=[], queues=[], away=[[0, 634]]),
    crew=dict(sight="owner", points=dict(crossroads=[0, 120], bridge=BRIDGE), folk=folk, posts=posts, ice=[-90, 520, 180, 40], deck=[-3.5, 518, 7, 44]),
    places=dict(crossroads=dict(at=[0, 120], radius=11, name="The crossroads"), lone=dict(at=[0, 299], radius=7), river=dict(at=BRIDGE, radius=78), bridge=dict(at=BRIDGE, radius=45, name="The bridge"),
                road_on=dict(at=[0, 604], radius=12, name="The road south")),
    tide=dict(budget=0),
    course=[
        when("begin", dict(after=1), dict(goal="signs"), dict(goal="front", at=[0, 604], by=[[0, 105], [0, 290], [0, 490]], open=True), *[dict(tell=id, what=dict(act="cower")) for id in look]),
        when("gift", dict(post=["mixed", "may_pass"], enters=["any", "crossroads"]), dict(talk="mixed", at=[0, 118], hear=25), dict(talk="mixed_leave", at=[0, 118], hear=25),
             dict(give="white_cloth", near=[0, 118, 25]), dict(goal_done="signs")),
        # the front fights: both armies shoot in the same direction, and whoever is there sees it
        when("held", {"after": 9, "from": "gift"}, dict(send=7, each_more=3, within=22, to=[0, 121], **{"from": [[72, 116], [76, 121], [-74, 118]]})),
        when("lone_gift", dict(post=["lone", "may_pass"], enters=["any", "lone"]), dict(give="triage_kit", near=[0, 299, 9])),
        when("hear_river", dict(enters=["any", "river"])),
        when("bridge_people", dict(enters=["any", "bridge"]), dict(talk="bridge_people", at=VAN, hear=70)),
        when("quiet", dict(peace=True), *[dict(tell=id, what=dict(walk=[0, 632])) for id in look]),
        # first what each of them answers to the truth
        when("both_quiet", {"peace": True, "after": 10, "from": "quiet"}, dict(talk="both_quiet", at=BRIDGE, hear=70)),
        when("wave_peace", {"peace": True, "after": 21, "from": "quiet"}, dict(talk="both_turn", at=[0, 570], hear=90)),
        # the same wave comes once, whether they have stopped shooting at each other or not
        when("wave_near", {"peace": True, "after": 21, "from": "quiet"}, dict(flag="wave")),
        when("wave_late", {"after": 150, "from": "hear_river"}, dict(flag="wave")),
        when("wave", dict(flag="wave"), dict(send=18, each_more=4, within=35, to=BRIDGE, **{"from": EAST})),
        when("over", dict(enters=["all_up", "road_on"]), dict(goal_done="front"), dict(end="through"))])


def dump(o, ind=0):
    pad = " " * (ind + 1)
    if isinstance(o, dict) and ind < 2:
        return "{\n" + ",\n".join(pad + json.dumps(k) + ": " + dump(v, ind + 1) for k, v in o.items()) + "\n" + " " * ind + "}"
    if isinstance(o, list) and o and isinstance(o[0], dict):
        return "[\n" + ",\n".join(pad + json.dumps(v, ensure_ascii=False) for v in o) + "\n" + " " * ind + "]"
    return json.dumps(o, ensure_ascii=False)


with open(os.path.join(HERE, "..", "dead_ground", "data", "scenes", "front.json"), "w", encoding="utf-8") as f:
    f.write(dump(scene) + "\n")
