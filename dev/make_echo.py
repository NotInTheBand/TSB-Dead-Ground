#!/usr/bin/env python3
"""Writes OP Echo twice into dead_ground/data/scenes: echo_eve.json, before the first wave, with refugees on the road, and
echo_home.json, afterwards, as a safehouse. The same yard in the same metres. Change it here, not in the .json.

    python3 dev/make_echo.py

Metres around the stove, x to the east, z to the south, after the story's sketch of the place.
"""
import json
import os

import posts

HERE = os.path.dirname(os.path.abspath(__file__))
P, H = 3.142, 1.571

points = dict(
    gate_town=[-32, -4], gate_south=[31, 12], pay_table=[10, 13], counter=[10, 12], west_kitchen=[-14, -3], ru_tents=[16, -9],
    medic_tent=[21, -5.5], mother_tent=[-18, 5], generator=[-17, 17.2], generator_tank=[-19, 17.2], generator_belt=[-17, 19.7],
    generator_plug=[-14.8, 18], wire_gap=[-29, 12], wire_store=[-10, 21], watch_post=[-28, -13], bus=[-55.5, -6], last_position=[70, -20])

RU = dict(clothes="soldier_east", model="man_b", legs="#4b4a3a")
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
    if id in ("cook", "marsh", "ru_medic", "timur"):  # the others have a rifle in their hands
        who["look"] = dict(who["look"], weapon="machinegun" if id == "timur" else "hands")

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
    id="echo_home", name="OP Echo", size=[-80, -45, 90, 45], light=dict(hour=15.5, dark=0.2, night=True), kit=[], important=True,
    start=[[-3, 6, -H], [-1, 6, -H], [1, 6, -H], [3, 6, -H]],
    ground=[dict(kind="grass", rect=[-80, -45, 170, 90]), dict(kind="yard", rect=[-32, -22.5, 64, 46.5]), dict(kind="road", rect=[-80, -8.5, 48, 7]),
            dict(kind="road", rect=[32, 8.5, 58, 7])],
    walls=[], windows=[], buildings=[], props=props,
    doors=[{"id": "wire_gap", "from": [-29.8, 9.5], "to": [-28.8, 14.5], "open": True, "kind": "wire", "label": "The wire", "hides": False, "strength": 80}],
    spots=[dict(id="stove", kind="stove", at=[0, 0], label="The stove", seconds=3), dict(id="store", kind="search", boot=48, store=True, at=[8.2, -10.6], label="The store", seconds=0.5)],
    things=[dict(thing="rucksack", at=[30.2, -14.5])],         # behind the last tent, for somebody who looks everywhere
    infected=[], people=[], cars=[],
    places=dict(yard=dict(rect=[-32, -22.5, 64, 46.5], name="OP Echo"), south_gate=dict(at=[36, 12], radius=5, name="The south gate"), belova=dict(at=[14, -7], radius=5)),
    tide=dict(budget=0), next="cooper_street",
    crew=dict(sight="owner", words="echo_words", jobs="jobs_echo", no_jobs=["names"], points=points, folk=folk, comes_from=[[-70, -30], [-74, -6], [-66, 24]]),
    course=[dict(id="begin", when=dict(start=True), do=[dict(goal="south", text="Go on south when you are ready", at=[36, 12]), dict(goal="belova", text="If you like: hire men at the table, or work for their pay")]),
            dict(id="met_belova", when=dict(hired=1), do=[dict(goal_done="belova")]),
            dict(id="wire_shut", when=dict(job=["wire", "done"]), do=[dict(shut="wire_gap")]),
            # jobs lead through this gate, too, so nobody leaves without having said so
            dict(id="at_gate", when=dict(enters=["any", "south_gate"]), do=[dict(offer="leave", near=[36, 12, 7], label="Leave Echo for good and go on south", do=[dict(flag="leaves")])]),
            dict(id="out", when=dict(flag="leaves", enters=["all_up", "south_gate"]), do=[dict(goal_done="south"), dict(end="through")])])


# ---------------------------------------------------------------- the eve: West alone, the gate has its frames, people on the road

eve_folk = dict(
    marsh=one(-21, 2, "west", P), doyle=one(-35.5, -7, "west", P), cook=one(-15, -4, "west", 0.8),
    gate_1=one(-29.5, -9, "west", P), gate_2=one(-30.5, 2.5, "west", P), corner_1=one(-26.5, -12, "west", 3.6), corner_2=one(-25, -14.5, "west", 3.8),
    wire_1=one(-26.5, 11, "west", P), wire_2=one(-25.5, 14, "west", P), south_1=one(28, 9.5, "west", 0), south_2=one(26.5, 14, "west", 0))
for who in eve_folk.values():
    who["look"] = WEST
eve_folk["cook"]["look"] = dict(WEST, weapon="hands")
far_houses = [(-90, -34, 14, 12), (-128, -40, 16, 12), (-110, 12, 14, 12), (-160, -44, 16, 12), (-160, 10, 16, 12), (-196, -36, 16, 12), (-196, 14, 16, 12)]
walls, buildings, homes = [], [], []
for i, (x, z, wide, deep) in enumerate(far_houses):
    c = [[x, z], [x + wide, z], [x + wide, z + deep], [x, z + deep]]
    walls += [{"from": c[k], "to": c[(k + 1) % 4], "height": 5.5, "kind": "house", "hides": True, "stops": True} for k in range(4)]
    buildings.append(dict(id=f"house_{i + 1}", name="", rect=[x, z, wide, deep], enter=False, height=5.5, rooms=[]))

GATE, CORNER, GAP = [-26, -4], [-25, -13], [-24, 12]
AT_MARSH = dict(at=[-21, 2], hear=60)
THE_SIX = dict(belova=[29, 15], zakhar=[27, 11], timur=[29, 10], lyosha=[25, 14], kostya=[24, 17], lapin=[22, 12])


def course():
    """After the story's page about the first defence. `after` counts from the start, or from another entry."""
    after = lambda s, since: {"after": s, "from": since}
    west, corner, field = [[-74, -8], [-76, -2], [-72, -14]], [[-62, -28], [-58, -34]], [[-66, 24], [-62, 30]]
    six = {id: dict(at=[70 + 2 * i, -20 - 1.5 * (i % 3)], side="ru", look=folk[id]["look"] if id in folk else RU, name="", to=THE_SIX[id], look_to=-0.5) for i, id in enumerate(THE_SIX)}
    return [
        dict(id="begin", when=dict(after=1), do=[dict(talk="prep_arms", **AT_MARSH), dict(talk="marsh", **AT_MARSH), dict(talk="prep", **AT_MARSH), dict(goal="hold", text="A box of rounds to each side: gate, corner, gap, south gate"), dict(goal="arms", text="Take a pistol and a torch", at=[-9.6, 1.9]),
                                                 dict(gives=[["spade", 1], ["dressing", 1]])]),
        dict(id="armed", when=dict(done="arms_table"), do=[dict(goal_done="arms")]),
        dict(id="no_gun", when=dict(gun="none", **after(19, "town_dark")), do=[dict(talk="marsh_no_gun", **AT_MARSH)]),
        dict(id="ready", when=after(19, "town_dark"), do=[dict(goal_done="arms"), dict(goal_gone="arms"), dict(gives=[["pistol", 1], ["pistol_rounds", 16]], lacking=True), dict(gives=[["torch", 1]], lacking=True), dict(keep=True)]),
        # the town goes dark first
        dict(id="all_brought", when=dict(boxes_out=True, after=75), do=[dict(flag="dusk")]),
        dict(id="dusk", when=dict(after=100), do=[dict(flag="dusk")]),
        dict(id="town_dark", when=dict(flag="dusk"), do=[dict(lights_out="town"), dict(talk="town_dark", **AT_MARSH)]),
        # 1. two who look as if they need help
        dict(id="two", when=after(20, "town_dark"), do=[dict(goal_says="hold", text="Hold Echo: somebody comes from the town", at=[-28, -3]), dict(hold_fire=True), dict(press=True), dict(talk="marsh_calls", **AT_MARSH), dict(come=[
            dict(id="first_1", at=[-75, -6], to=GATE, look=dict(clothes="work_yellow")), dict(id="first_2", at=[-78, -4], to=GATE, look=dict(clothes="coat_white"))])]),
        dict(id="doyle_goes", when=dict(near=["first_1", [-62, -5], 9]), do=[dict(talk="doyle_goes", at=[-35.5, -7], hear=30), dict(medic="goes", to="first_1")]),
        dict(id="two_down", when=dict(fallen=["first_1", "first_2"]), do=[]),
        # 2. the bus and its horn
        dict(id="soon", when=after(20, "two_down"), do=[dict(flag="bus")]),
        dict(id="latest", when=after(80, "two"), do=[dict(flag="bus")]),
        dict(id="bus", when=dict(flag="bus"), do=[{"rides": "bus", "id": "the_bus", "from": [-118, -6], "to": [-58, -6], "speed": 8}]),
        dict(id="horn", when=dict(rode="the_bus"), do=[dict(come=[dict(id="bus_driver", at=[-53.4, -6], lying=True, look=dict(clothes="work_blue"))]), dict(horn=True),
             {"send": 7, "each_more": 2, "from": [[-58, -3.6], [-60, -8.6]], "to": GATE, "within": 40}, {"send": 3, "each_more": 1, "from": [[-60, -8.6]], "to": CORNER, "within": 20}]),
        dict(id="horn_heard", when=after(4, "horn"), do=[dict(goal_says="hold", text="Hold Echo: the horn of the bus calls them", at=[-28, -3]), dict(talk="horn", **AT_MARSH)]),
        dict(id="horn_off", when=dict(after(0, "horn"), sounds=False), do=[dict(talk="horn_off", **AT_MARSH)]),
        dict(id="quiet", when=dict(after(62, "horn"), left=1), do=[dict(flag="quiet")]),
        dict(id="quiet_latest", when=after(130, "horn"), do=[dict(flag="quiet")]),
        dict(id="pause", when=dict(flag="quiet"), do=[dict(goal_says="hold", text="Hold Echo: quiet for now. More will come", at=[-22, -3]), dict(talk="base_once", at=[-17.5, -8.6], hear=30)]),
        # one who was there all along, where the boxes are carried to
        # one gets close to each of the moments when nobody looks there
        dict(id="one_of_ours", when=after(30, "horn"), do=[dict(come=[dict(id="near_1", at=[-16, 21.5], to="player", look=dict(clothes="coat_green"))]), dict(noise=["scream", -16, 21], loud=30)]),
        dict(id="another", when=after(64, "many"), do=[dict(come=[dict(id="near_2", at=[-14, -21], to="player", look=dict(clothes="soldier"))]), dict(noise=["scream", -14, -21], loud=30)]),
        dict(id="alone", when=after(16, "pause"), do=[dict(come=[dict(id="lone", at=[-33, 19], to="player", look=dict(clothes="coat_brown"))]), dict(noise=["scream", -30, 16], loud=40)]),
        # 3. many
        dict(id="many", when=after(32, "pause"), do=[dict(goal_says="hold", text="Hold Echo: many come to the gate", at=[-28, -3]), {"send": 10, "each_more": 3, "from": west, "to": GATE, "within": 14}]),
        dict(id="many_more", when=dict(after(0, "many"), sounds=True), do=[{"send": 12, "from": west + corner, "to": GATE, "within": 70}]),
        dict(id="behind", when=after(40, "many"), do=[{"send": 9, "each_more": 3, "from": corner, "to": CORNER, "within": 12}, dict(medic="turns"), dict(goal_says="hold", text="Hold Echo: they are at the gate and at the corner", at=[-25, -9])]),
        dict(id="car", when=after(88, "many"), do=[dict(talk="car", **AT_MARSH), {"rides": "small_car", "id": "the_car", "from": [-90, 14], "to": [-20.0, 15.6], "speed": 15, "breaks": "wire_gap"},
             {"send": 9, "each_more": 2, "from": field, "to": GAP, "within": 10}]),
        # it stops in the generator, and that was all the light there was
        dict(id="dark", when=dict(rode="the_car"), do=[dict(goal_says="hold", text="Hold Echo: the wire is down at the gap", at=[-24, 11]), dict(lights_out="echo"), dict(talk="lights_out", **AT_MARSH)]),
        # and those who come running
        dict(id="few", when=dict(after(130, "many"), left=9), do=[dict(flag="east")]),
        dict(id="long", when=after(240, "many"), do=[dict(flag="east")]),
        dict(id="east", when=dict(flag="east"), do=[dict(goal_says="hold", text="Hold Echo: the last ones. Russians come in at the south gate, hold your fire there", at=[24, 11]), {"noise": ["shot", 66, -18], "loud": 90}, {"run": six}, dict(talk="russians", at=[28, 12], hear=90),
             {"send": 12, "from": [[84, -24], [88, -20]], "to": [28, 13], "within": 12}]),
        dict(id="opens", when=after(9, "east"), do=[{"swing": "gate_south", "open": True}]),
        dict(id="last", when=dict(after(35, "east"), left=0), do=[dict(flag="held")]),
        dict(id="last_latest", when=dict(after(120, "east"), left=3), do=[dict(flag="held")]),
        dict(id="held", when=dict(flag="held"), do=[dict(talk="held", at=None), dict(horn=False), dict(goal_done="hold")]),
        dict(id="over", when=dict(talk_over="held"), do=[dict(end="through")])]


POSTS = [(-30.4, -8.6, 26, 1.6), (0.5, -9, 13, 0), (25, 7.6, 20, -1.6)]  # the west gate, the yard, the south gate: a lamp means somebody is there
scene["props"] += [prop(f"post_{i + 1}", "lamp_post", x, z, 0.3, 0.3, 4.7, "walk", turn) for i, (x, z, _, turn) in enumerate(POSTS)]


def lamps(town):
    """What burns at Echo hangs on its generator, and the street's lamps on the town."""
    out = [dict(id=f"lamp_{i + 1}", kind="lamp", at=[x, z], high=4.5, reach=far, **{"from": "echo"}) for i, (x, z, far, _) in enumerate(POSTS)]
    if town:
        out += [dict(id=f"street_{i + 1}", kind="lamp", at=[x, 2.4], high=5, reach=13, **{"from": "town"}) for i, x in enumerate(range(-76, -220, -30))]
    return out + [dict(id="stove_light", kind="fire", at=[0, 0], high=0.8, reach=6), dict(id="kitchen_light", kind="lantern", at=[-15.6, -2.4], high=1.6, reach=6)]


# Echo stays dark afterwards until somebody has mended the generator, which nobody has to
scene["lights"] = lamps(False)
scene["course"].insert(0, dict(id="still_dark", when=dict(start=True), do=[dict(lights_out="echo")]))
scene["course"].insert(1, dict(id="light_again", when=dict(job=["generator", "done"]), do=[dict(lights_on="echo")]))

# what one needs lies on a table by the mast, for each player. Whoever leaves it there is handed it before the first ones come
eve_props = props + [prop("mast", "mast", -8.4, -0.6, 0.4, 0.4, 7, "walk"), prop("arms", "table", -9.6, 1.2, 1.8, 0.8, 0.8, "walk")]
eve_spots = [x for x in scene["spots"] if x["id"] != "store"] + [dict(id="arms_table", kind="search", at=[-9.6, 1.9], label="Pistols and torches", sign="Pistols and torches", seconds=1.5, for_each=True, in_hand=True,
                                   holds=[dict(thing="pistol", count=1), dict(thing="pistol_rounds", count=16), dict(thing="torch", count=1)])]

eve = dict(scene)
scene["traders"] = dict(lapin="lapin", cook="cook")   # who: which of data/traders.json
eve["next"] = "echo_home"
eve.pop("important")               # whoever begins here has yet to find it all
eve.update(
    id="echo_eve", name="OP Echo, the first evening", size=[-230, -60, 90, 60], light=dict(hour=16.5, dark=0.35, night=True),
    start=[[-10, 2, P], [-10, 4, P], [-10, 6, P], [-10, 0, P]],
    ground=[dict(kind="grass", rect=[-230, -60, 320, 120]), dict(kind="yard", rect=[-32, -22.5, 64, 46.5]), dict(kind="pavement", rect=[-230, -11.5, 196, 14]),
            dict(kind="road", rect=[-230, -8.1, 198, 7.2]), dict(kind="road", rect=[32, 8.5, 58, 7])],
    walls=walls, buildings=buildings,
    # wire keeps nobody from seeing or shooting through it. The frames stand 30 s against ten, the corner 20 s
    doors=[{"id": "gate_town", "from": [-32, -8], "to": [-33, 1.3], "open": True, "kind": "gate", "label": "The wire at the gate", "hides": False, "strength": 120, "swings": [6, 12]},
           {"id": "wire_corner", "from": [-32, -8], "to": [-27.5, -22.5], "kind": "wire", "label": "The wire", "hides": False, "strength": 80},
           {"id": "wire_gap", "from": [-29.8, 9.5], "to": [-28.8, 14.5], "kind": "wire", "label": "The wire", "hides": False, "strength": 80},
           {"id": "gate_south", "from": [31.8, 8.5], "to": [23.6, 20], "kind": "gate", "label": "The south gate", "hides": False, "strength": 160, "swings": [3, 3]}],
    kit=[], things=[], spots=eve_spots, props=[x for x in eve_props if x["id"] not in ("bus", "wire_0_0")] + [prop("boxes", "crates", 0, 9.8, 2.2, 1.2, 0.9, "walk", counted=True)],
    cars=[dict(id="empty_1", kind="small_car", at=[-104, -1.2], facing=0.3, state="damaged", doors=True)],
    roads=dict(points=dict(town=[-230, -4.5], bend=[-120, -4.5], gate=[-42, -4.5]), ways=[dict(**{"from": "town", "to": "bend"}, speed=10), dict(**{"from": "bend", "to": "gate"}, speed=8)],
               **{"in": ["town"], "out": ["town"]}, flee="town", dead_ends=["gate"], stays_running=0, moving=0, every=[9999, 9999], stops=[], parking=[], lines=[]),
    town=dict(tension=20, keep=0, places={}, homes=[], queues=[], away=[[88, 12], [84, 30]]),
    refugees=dict(door="gate_town", before=[-42, -2], inside=[-8, 9], groups_stand=[[-9.5, 6.5], [-4, 11.5], [-11.5, 11.5], [-5, 6]], leave=[], round=[-22, 34], round_far=[60, 26], waits=25, road_from="town", road_to="gate", **{"from": [-118, 1]},
                  groups=[dict(after=20, many=4), dict(after=50, many=5, car="small_car"), dict(after=65, many=7, car="small_car", bitten=1, falls=100), dict(after=85, many=4)]),
    crew=dict(words="echo_words", hits=0.25,
              levels=dict(easy=dict(send=0.45, awake=6, awake_more=3, hits=1.5, hurts=0.4), normal=dict(send=0.55, awake=8, awake_more=3, hits=1.2, hurts=0.7)), points=dict(gate_town=[-32, -4], watch_post=[-28, -13], yard=[-8, 9]), folk=eve_folk),
    places=dict(yard=dict(rect=[-32, -22.5, 64, 46.5], name="OP Echo")),
    defence=dict(
        levels=dict(easy=dict(rounds=2.0), normal=dict(rounds=1.4)),
        rounds=8, box_rounds=10, boxes=dict(at=[0, 8], many=4, for_players=32),
        sides=dict(gate=dict(at=[-32, -4], door="gate_town", men=["gate_1", "gate_2"], box=[-27.5, -4]), corner=dict(at=[-29.5, -15], door="wire_corner", men=["corner_1", "corner_2"], box=[-24.5, -12.7]),
                   wire=dict(at=[-29.3, 12], door="wire_gap", men=["wire_1", "wire_2"], box=[-24, 12]), south=dict(at=[28, 14], door="gate_south", men=["south_1", "south_2"], box=[24, 11])),
        runs=list(THE_SIX), crank={"at": [-17, 19.8], "from": "echo", "seconds": 10, "gives": 30},
        horn=dict(by="bus_driver", at=[-53.4, -6], loud=60, every=2.5),
        medic=dict(who="doyle", gate="gate_town", stands=[-20, -1], sits=[-17, 20.2], turns=[-17, -7.8], tells="marsh")),
    lights=lamps(True), course=course())

posts.put(eve, posts.echo())
posts.put(scene, posts.echo(truck=False))
posts.put(scene, posts.home())


def dump(o, ind=0):
    pad = " " * (ind + 1)
    if isinstance(o, dict) and ind < 2:
        return "{\n" + ",\n".join(pad + json.dumps(k) + ": " + dump(v, ind + 1) for k, v in o.items()) + "\n" + " " * ind + "}"
    if isinstance(o, list) and o and isinstance(o[0], dict):
        return "[\n" + ",\n".join(pad + json.dumps(v, ensure_ascii=False) for v in o) + "\n" + " " * ind + "]"
    return json.dumps(o, ensure_ascii=False)


if __name__ == "__main__":         # make_first_night.py takes the yard from here, too
    for one_scene in (scene, eve):
        with open(os.path.join(HERE, "..", "dead_ground", "data", "scenes", one_scene["id"] + ".json"), "w", encoding="utf-8") as f:
            f.write(dump(one_scene) + "\n")
