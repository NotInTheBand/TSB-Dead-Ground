#!/usr/bin/env python3
"""Writes the scenario "Cooper Street": the street of the Yard inside of Defilade, with our own houses, for one to four
people. The scene itself is dead_ground/data/scenes/cooper_street.json, the same one that the Yard plays: nothing about it
stands here a second time. Change this file, not the .json.

    python3 dev/make_cooper_street.py
"""
import json, pathlib
root = pathlib.Path(__file__).resolve().parent.parent
missions = root / "dead_ground_missions"
scene = json.loads((root / "dead_ground/data/scenes/cooper_street.json").read_text(encoding="utf-8"))
AT = (0, -98)                       # where the scene's 0, 0 lies, so that the street is in the middle of the map
left, top, right, bottom = [v + AT[i % 2] for i, v in enumerate(scene["size"])]
ROLES = ("medic", "driver", "scout", "signaller")

def wood(x0, y0, x1, y1): return {"outline": [[x0, y0], [x1, y0], [x1, y1], [x0, y1]], "density": 60}

GAP, DEEP = 14, 90                  # the wood begins a little behind our own ground
x0, x1, y0, y1 = left - GAP, right + GAP, top - GAP, bottom + GAP
s = json.loads((missions / "scenarios/try_yard_friends.json").read_text(encoding="utf-8"))
s.update(title="@cooper.title", about="@cooper.about", minutes=25, difficulty={"easy": {}, "hard": {}, "says": {
    "easy": "They notice you late, and you get up again. Begin here if you are new.",
    "normal": "They come faster and hurt more. A mistake costs you something.",
    "hard": "Your person does only what you say, and every noise counts."}})
s["note"] = "The Yard's Cooper Street in Defilade. The land is empty but for a wood, because every house, wall, lamp, car and person is Dead Ground's own. Easy, Normal and Hard are Dead Ground's levels, so they change nothing in the game's own men. Written by dev/make_cooper_street.py."
del s["unit_types"], s["groups"]["infected"]
s["map"]["country"] = dict(towns={}, roads={}, rivers={}, plateaus={}, hills={}, fields={}, lakes={},
    woods=dict(west=wood(x0 - DEEP, y0 - DEEP, x0, y1 + DEEP), east=wood(x1, y0 - DEEP, x1 + DEEP, y1 + DEEP), north=wood(x0, y0 - DEEP, x1, y0), south=wood(x0, y1, x1, y1 + DEEP)),
    starts=dict(west=dict(side="west", at=[-420, 0]), east=dict(side="east", at=[420, 0])))
s["places"] = dict(street=dict(at=list(AT), radius=20))
for seat, (x, y, _) in zip(ROLES, scene["start"]):
    s["places"]["start_" + seat] = dict(at=[round(x + AT[0], 1), round(y + AT[1], 1)], radius=2)
    s["groups"]["hero_" + seat]["at"] = "start_" + seat
# What the closing screen tells. The mod sets these values right before it says that the scene is over.
s["values"].update({"infected_down": dict(type="number", start=0), "times_down": dict(type="number", start=0), "shots_fired": dict(type="number", start=0),
    "took_pistol": dict(type="switch", start=False), "said_her_name": dict(type="switch", start=False)})
s["goals"] = {"through": dict(do="story", waits=True, text="@cooper.goal.through"), "pistol": dict(do="story", waits=True, text="@cooper.goal.pistol", optional=True),
    "on_your_feet": dict(do="story", waits=True, text="@cooper.goal.feet", optional=True), "her_name": dict(do="story", waits=True, text="@cooper.goal.name", optional=True)}
s["endings"] = {"through": dict(result="won", title="@cooper.done", text="@cooper.told")}
def said(goal): return [{"start": goal}, {"finish": goal}]
s["events"]["through"]["do"] = said("through") + [
    {"start": "pistol"}, {"if": {"value": "took_pistol"}, "then": [{"finish": "pistol"}], "else": [{"fail": "pistol"}]},
    {"start": "on_your_feet"}, {"if": {"value": "times_down", "equals": 0}, "then": [{"finish": "on_your_feet"}], "else": [{"fail": "on_your_feet"}]},
    {"if": {"value": "said_her_name"}, "then": said("her_name")}, {"end": "through"}]
part = s["with_mods"]["dead_ground"]
s["losses"] = False              # nobody of ours is one of the game's soldiers, so the Box has nothing to count
s["colours"] = "by_side"          # The Scenario Box paints nobody yellow: our own screen shows whom one leads
del part["infected"]
part.update(scene="cooper_street", at="street", level="chosen", models=True, homes=True,
    counts=dict(infected_down="killed", times_down="down", shots_fired="shots", took_pistol="course gun", said_her_name="goal ilka"))
(missions / "scenarios/cooper_street.json").write_text(json.dumps(s, indent="\t", ensure_ascii=False) + "\n", encoding="utf-8")

p = json.loads((missions / "pack.json").read_text(encoding="utf-8"))
if "cooper_street" not in p["scenarios"]:
    p["scenarios"].insert(0, "cooper_street")
    (missions / "pack.json").write_text(json.dumps(p, indent="\t") + "\n", encoding="utf-8")
t = json.loads((missions / "text/en.json").read_text(encoding="utf-8"))
t.update({"cooper.title": "Cooper Street", "cooper.about": "Night in a small town. One to four of you look for a way through the street, its houses and what walks between them. New since the first version: F does whatever is beside you, left click uses and right click moves, hold Alt to look somewhere, F1 brings the camera back, Space stops the time.",
    "cooper.done": "You are through the street.",
    "cooper.told": "Infected put down: {infected_down}. Shots fired: {shots_fired}. Times somebody went down: {times_down}.",
    "cooper.goal.through": "Get through Cooper Street", "cooper.goal.pistol": "Find a pistol: one lies on the bench by the gate",
    "cooper.goal.feet": "Nobody goes down", "cooper.goal.name": "Say Lidia's name on the radio"})
(missions / "text/en.json").write_text(json.dumps(t, indent="\t", ensure_ascii=False) + "\n", encoding="utf-8")
