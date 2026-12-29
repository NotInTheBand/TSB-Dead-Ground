#!/usr/bin/env python3
"""Writes dead_ground/data/scenes/the_van.json and its words: the second scene, behind the post office of the first. It
keeps the first one's places, so No. 15 and the post office stand where they stood. Change it here, not in the .json.

    python3 dev/make_van.py
"""
import json, os
from houses import *

SOUTH = 600

# ---------------------------------------------------------------- the ground
floor("grass", -62, 143, 62, SOUTH)
floor("yard", -9, 200, 9, 213)
floor("pavement", -9, 213, 9, 219)
floor("road", -62, 219, 62, 226)                # Mill Street, across
floor("road", -37, 143, -31, 219)               # the lane behind No. 15
floor("yard", -31, 157, -24, 187)
floor("road", -3.5, 226, 3.5, 306)
floor("pavement", -8, 226, -3.5, 300)
floor("pavement", 3.5, 226, 8, 300)
floor("road", -3.5, 306, 3.5, SOUTH)

# ---------------------------------------------------------------- the post office and its yard
house("post_office", "Post office", -9, 184, 9, 200, enter=True, height=7.5, look="official", rooms=[
    {"id": "post_hall", "rect": [-9, 184, 18, 9]}, {"id": "post_back", "rect": [-9, 193, 18, 7]}],
    gaps={"n": [(-6.5, -4, "window"), (4, 6.5, "window")], "s": [(5.4, 6.6, "door")]})
door("post_yard_door", 6, 200, 1.2, "x", open=True, bar=True, label="Door to the yard")
line(-9, 193, 9, 193, "inner", 2.8, gaps=[(-3, 3)])
prop("counter", -5.6, 190, 5.0, 0.9, 1.05)
prop("post_boxes", 8.5, 188.5, 0.7, 5.0, 2.0, blocks="both")
prop("stove", -7.8, 198.6, 1.0, 1.0, 1.3, id="post_stove", light=True)
prop("radio_table", 0, 199, 2.4, 1.0, 0.9, id="radio_table")
spot("stove_2", "stove", -7.8, 198.6, "Stove, still warm", 6)
line(-9, 200, -9, 213, "yard", 2.4)
line(9, 200, 9, 213, "yard", 2.4)
line(-9, 213, 9, 213, "yard", 2.4, gaps=[(-3, 3)])
door("yard_gate", 0, 213, 6, "x", kind="gate", label="The yard gate", strength=70, swings=[1.0, 1.5])
prop("bins", -7.8, 202, 1.2, 2.2, 1.2, blocks="both")
prop("crates", 7.6, 211.4, 1.8, 1.6, 1.4, blocks="both")
prop("handcart", 6.8, 205.5, 1.3, 2.2, 0.9, turn=0.4)
spot("van_look", "read", 0, 204, "The post van", 1, reads="van")
spot("mail_sacks", "search", 7.6, 211.2, "Sacks and crates", 3, [("pistol_rounds", 8), ("dressing", 1)], for_each_two=True)

# ---------------------------------------------------------------- No. 15 and the lane behind it
house("no_15", "No. 15", -24, 157, -8, 181, enter=True, front="e", rooms=[
    {"id": "no_15_steps", "rect": [-24, 166, 5, 15]}, {"id": "cellar", "rect": [-19, 157, 11, 24]}, {"id": "no_15_wash", "rect": [-24, 157, 5, 9]}],
    gaps={"w": [(171.4, 172.6, "door")]})
door("cellar_door", -24, 172, 1.2, "z", label="The way down")
line(-19, 157, -19, 181, "inner", 2.8, gaps=[(177.4, 178.6)])
line(-24, 166, -19, 166, "inner", 2.8, gaps=[(-22.1, -20.9)])
door("ward_door", -19, 178, 1.2, "z", open=True, label="Door")
prop("crates", -22.8, 180, 1.8, 1.4, 1.4, blocks="both")
prop("shelf", -23.4, 160.5, 0.7, 5.0, 2.0, blocks="both")
prop("wash_trough", -20, 158, 1.2, 1.4, 0.9)
spot("wash_shelf", "search", -23.2, 160.5, "Shelf with bandages", 4, [("dressing", 2), ("stim", 1)])
beds = [(x, z) for z in (175.5, 172, 168.5, 165) for x in (-16.8, -10.2)] + [(-16.8, 161.5), (-10.2, 161.5)]
for i, (x, z) in enumerate(beds):               # ten empty ones, their straps undone, in good order
    prop("bed", x, z, 2.2, 1.0, 0.6, id="cot_%d" % (i + 1))
prop("stretcher", -13.4, 159.4, 0.9, 2.2, 0.1, blocks="none", id="cot_11")        # low, or it would hide who lies on it
prop("lamp_on_battery", -13.4, 157.7, 0.6, 0.4, 0.8, id="cellar_lamp", light=True)
infected.append({"id": "tied", "kind": "tied", "at": [-13.4, 159.4], "facing": N, "lying": False, "players": 1, "look": {"clothes": "soldier"}})
spot("cellar_beds", "read", -13.5, 173.6, "The beds", 1, reads="cellar_beds")
spot("tied_look", "read", -14.6, 160.6, "The last bed", 1, reads="tied")
spot("battery", "search", -12.4, 157.9, "The battery under the lamp", 3, [("battery", 1)], verb="Take")
line(-31, 157, -24, 157, "yard", 2.2)
line(-31, 157, -31, 187, "fence", 1.5, gaps=[(168, 175)], hides=False, stops=False)
line(-31, 187, -24, 187, "yard", 2.2)
line(-24, 181, -24, 213, "yard", 2.4)
line(-24, 213, -9, 213, "yard", 2.4)
line(-24, 143, -24, 157, "yard", 2.4)
prop("army_truck", -28.6, 162.5, 2.6, 7.0, 2.8, blocks="both", id="aid_truck", state="damaged")
spot("aid_truck_load", "search", -28.6, 166.6, "Back of the truck", 4, [("tin", 1), ("bottle", 1), ("pistol_rounds", 4)], loud=5)
line(-37, 143, -37, 219, "yard", 2.2)
line(-31, 187, -31, 213, "yard", 2.2)
line(-31, 213, -24, 213, "yard", 2.2)
for x, z, w, d in ((-36, 152, 1.6, 3), (-32, 193, 1.5, 2.4), (-36.1, 207, 1.4, 2.2)):
    prop("crates", x, z, w, d, 1.5, blocks="both")

# ---------------------------------------------------------------- Mill Street
house("no_1_mill", "No. 1", -30, 230, -10, 244, look="plaster", floors=2)
house("no_3_mill", "No. 3", -56, 230, -36, 246)
house("baths", "Baths", 34, 196, 56, 215, look="official", height=7.5)
line(9, 213, 34, 213, "yard", 2.4)
line(-62, 213, -37, 213, "yard", 2.4)
house("garage", "Garage", 11, 230, 27, 243, enter=True, height=4.5, floors=1, look="shed", rooms=[{"id": "garage_hall", "rect": [11, 230, 16, 13]}],
      gaps={"n": [(17.5, 20.5, "door")]})
door("garage_gate", 19, 230, 3, "x", kind="gate", label="The garage")
prop("workbench", 25.6, 236, 1.2, 3.2, 0.95, id="garage_bench")
prop("stove", 12.2, 241.8, 1.0, 1.0, 1.3, id="garage_stove", light=True)
prop("boards", 22.5, 242.2, 3.0, 1.0, 0.8)
spot("garage_bench_1", "bench", 25.4, 236, "Workbench", 6, loud=8)
spot("garage_stove_1", "stove", 12.2, 241.8, "Stove", 6)
spot("garage_shelf", "search", 22.5, 242, "Tins and rags", 4, [("parts", 1), ("bottle", 2)])
prop("small_car", 30, 220.6, 3.8, 1.7, 1.5, blocks="both", state="damaged")
prop("small_car", -47, 224.4, 3.8, 1.7, 1.5, blocks="both", state="whole")
spot("mill_car", "search", 27.6, 220.6, "Boot of the car", 4, [("tin", 1), ("pistol_rounds", 6)], loud=5, boot=6)
for x, z in ((-20, 217.8), (12, 217.8), (40, 217.8), (-7.2, 250), (7.2, 280)):
    prop("lamp_post", x, z, 0.3, 0.3, 5.0)

# ---------------------------------------------------------------- the way south: the last houses, then fields
house("no_2_south", "No. 2", 8, 250, 24, 266, front="w", look="plaster")
house("no_4_south", "No. 4", 8, 272, 24, 288, front="w")
house("no_1_south", "No. 1", -24, 250, -8, 268, front="e")
house("no_3_south", "No. 3", -24, 274, -8, 292, front="e", look="plaster")
prop("small_car", 5.6, 262, 1.7, 3.8, 1.5, blocks="both", state="damaged")
prop("small_car", -5.7, 284, 1.7, 3.8, 1.5, blocks="both", state="whole")
for z in range(312, SOUTH - 60, 24):
    line(-9, z, -9, z + 17, "fence", 1.2, hides=False, stops=False)
    line(9, z + 5, 9, z + 22, "fence", 1.2, hides=False, stops=False)
prop("shed", -18, 372, 5, 4, 2.4, blocks="both")
prop("shed", 22, 446, 6, 4, 2.6, blocks="both")
prop("handcart", 6.4, 338, 1.4, 2.4, 0.9, turn=0.7)
for x in (-6.4, 6.4):                           # the barrier: somebody has left it open
    prop("sandbags", x, 556, 4.0, 1.0, 1.1)
prop("barricade", -9.5, 554, 4.0, 0.8, 1.2, turn=0.3)
prop("barricade", 9.5, 554, 4.0, 0.8, 1.2, turn=-0.2)

# ---------------------------------------------------------------- those who stand, those who lie, and one who pretends
dead("street_1", -20, 222.5, W, clothes="coat_grey")
dead("street_2", 14, 223, E, clothes="work_blue")
dead("street_3", 2, 246, S, clothes="coat_brown")
dead("street_4", -47, 221, W, players=3, clothes="work_yellow")
dead("street_5", 44, 222, W, players=3, clothes="coat_white")
# they stand where nobody has to pass, and come when the engine turns over
for i, (x, z, n) in enumerate(((27, 224.5, 1), (32, 217, 1), (24, 216, 1), (-4, 247, 1), (4.5, 252, 1), (38, 224, 3), (-7, 262, 3), (47, 219, 3), (6, 268, 4))):
    dead("near_%d" % (i + 1), x, z, [E, N, E, S][i % 4], players=n, clothes=["coat_brown", "work_blue", "coat_grey", "coat_white"][i % 4])
dead("lane_1", -34, 186, N, clothes="work_blue")
dead("lane_2", -34.6, 163, N, clothes="soldier")
dead("lane_3", -33, 153, S, players=3, clothes="coat_grey")
dead("lane_4", -35, 176, N, players=4, clothes="coat_brown")
dead("court_1", -26.5, 179.5, E, clothes="soldier")
for i, (x, z, n) in enumerate(((1.2, 262, 1), (-1.5, 296, 1), (0.8, 330, 1), (-2, 334, 1), (2, 392, 1), (-0.6, 396, 1), (0.4, 401, 2), (-1.4, 462, 1), (1.6, 466, 3))):
    dead("south_%d" % (i + 1), x, z, [S, N, E, W][i % 4], players=n, clothes=["coat_grey", "work_blue", "coat_brown", "soldier"][i % 4])
for i, (x, z, f) in enumerate(((-24, 224.6, 0.4), (-33.2, 216, 1.9), (-35, 210, -0.8), (-32.8, 178, 2.7), (-35.4, 170, 0.2), (-29.6, 183.5, 1.2), (4.6, 221, 2.2), (-22.2, 169, 0.9))):
    infected.append({"id": "body_%d" % (i + 1), "kind": "stander", "at": [x, z], "facing": f, "dead": True, "players": 1, "look": {"clothes": "soldier"}})
# first met in the open, from the corner of Mill Street, among others who really are dead
infected.append({"id": "liar_1", "kind": "liar", "at": [-34.2, 199], "facing": 1.3, "lying": True, "players": 1, "look": {"clothes": "soldier"}})
infected.append({"id": "liar_2", "kind": "liar", "at": [10.5, 220.5], "facing": -2.0, "lying": True, "players": 3, "look": {"clothes": "soldier"}})

# the way to the battery, corner by corner: the mark on the map goes from one to the next
BY = [[0, 216], [-32, 220], [-26, 172], [-21.5, 173], [-20, 178], [-16.5, 178]]
scene = {
    "id": "the_van", "name": "The van", "size": [-62, 143, 62, SOUTH], "light": {"hour": 18.6, "dark": 0.55, "night": True},
    "lights": [{"id": "post_fire", "kind": "fire", "at": [-7.8, 198.6], "high": 0.8, "reach": 6}, {"id": "cellar_light", "kind": "lantern", "at": [-13.4, 157.7], "high": 1.0, "reach": 6, "from": "battery"},
               {"id": "garage_fire", "kind": "fire", "at": [12.2, 241.8], "high": 0.8, "reach": 6}],
    "start": [[4.5, 202.5, S], [5.8, 203.5, S], [3.2, 202, S], [6.4, 202, S]], "kit": ["spade", "pistol", "torch"], "their_car": "post_van",
    "ground": ground, "walls": walls, "windows": windows, "buildings": buildings, "doors": doors, "props": props, "spots": spots, "infected": infected, "people": [],
    "cars": [{"id": "post_van", "kind": "post_van", "at": [0, 206.5], "facing": S, "players": True, "needs": "battery", "cold": 20, "alarm": False}],
    "roads": {"points": {"yard": [0, 206], "cross": [0, 222.5], "west": [-60, 222.5], "east": [60, 222.5], "south": [0, 596]},
              "ways": [{"from": "yard", "to": "cross", "speed": 5}, {"from": "west", "to": "cross", "speed": 8}, {"from": "cross", "to": "east", "speed": 8},
                       {"from": "cross", "to": "south", "speed": 11}],
              "in": ["south"], "out": ["south"], "flee": "south", "moving": 0, "every": [9999, 9999], "stops": [], "parking": [], "lines": []},
    "town": {"tension": 0, "keep": 0, "places": {}, "homes": [], "queues": [], "away": [[0, 596]]},
    "tied": {"who": "tied", "house": "no_15", "loud": 48, "every": 4.5, "brings": 14},
    "places": {
        "post_yard": {"rect": [-9, 200, 18, 13], "name": "Post office yard"},
        "post_office": {"rect": [-9, 184.4, 18, 15.6], "name": "Post office"},
        "mill_street": {"rect": [-62, 219, 124, 7], "name": "Mill Street"},
        "back_lane": {"rect": [-37, 143, 6, 76], "name": "Back lane"},
        "cellar": {"rect": [-24, 157, 16, 24], "name": "No. 15, the cellar"},
        "garage": {"rect": [11, 230, 16, 13], "name": "Garage"},
        "south_road": {"rect": [-9, 226, 18, 330], "name": "South road"},
        "past": {"rect": [-20, 562, 40, 38], "name": "South of the barrier"}},
    # nobody comes by themselves: the calls out of the cellar bring them, and then the van's engine
    "next": "front", "crew": {},
    "tide": {"budget": 0, "awake_most": 22, "to": [-28, 172], "group": [1, 3], "pause": [5, 10], "wave": 60, "rest": 8,
             "from": [[-34, 146], [-58, 222], [58, 222], [2, 300]]},
    "course": [
        {"id": "begin", "when": {"start": True}, "do": [{"goal": "battery", "at": [-12.4, 157.9], "by": BY}]},
        {"id": "dark", "when": {"done": "battery"}, "do": [{"lamp_out": True}, {"lights_out": "battery"}, {"talk": "lamp_out", "at": [-13.4, 159.4], "hear": 40}, {"goal_done": "battery"}, {"goal": "start", "at": [0, 204], "by": BY[::-1]}]},
        {"id": "torch", "when": {"tied": "torch"}, "do": [{"talk": "torch_left", "at": [-13.4, 159.4], "hear": 8}]},
        {"id": "fitted", "when": {"fitted": "post_van"}, "do": [{"goal_done": "battery"}, {"goal": "start", "at": [0, 204]}, {"talk": "double", "at": [0, 206.5], "hear": 14}]},
        {"id": "runs", "when": {"runs": "post_van"}, "do": [{"goal_done": "start"}, {"goal": "out", "at": [0, 570], "by": [[0, 222], [0, 300], [0, 400], [0, 490]]}, {"tide": 4}]},
        {"id": "past", "when": {"enters": ["all_up", "past"]}, "do": [{"goal_done": "out"}, {"end": "through"}]}]}
write(scene)

words = {
    "title": "The van",
    "names": {"voice_1": "A voice", "aska": "Aska", "tied": ""},
    "goals": {"battery": "Find a battery", "start": "Get the van running", "out": "Drive south"},
    "looked_at": {"van": "No battery.", "cellar_beds": "Beds with straps on them. All empty but one.", "tied": "He isn't looking at you. He is looking at the lamp.", "battery": "The lamp hangs on it."},
    "talks": {
        "lamp_out": [["tied", "shout", "Light. Light. Light."]],
        "torch_left": [["text", "", "He has turned his face to the torch."]],
        "double": [["voice_1", "radio", "{me} here. Is the bridge still open?"], ["aska", "radio", "{me}, don't ask that on the net."],
                   ["voice_1", "radio", "Sorry. We've a cart. We're slow."], ["aska", "radio", "Then be slow. But keep on."]]},
    "end": {"card": "Out of town", "sub": "The van runs. Nobody said a word about the man in the cellar."}}
with open(os.path.join(SCENES, "the_van.words.json"), "w", encoding="utf-8") as f:
    f.write(json.dumps(words, ensure_ascii=False, indent=1) + "\n")
