#!/usr/bin/env python3
"""Writes the scene and the scenario "Try people": forty of our own people, infected and cars on an open field of
Defilade, to see how they look there and what they cost. Change it here, not in the .json.

    python3 dev/make_try_people.py
"""
import json, math, pathlib, random
root = pathlib.Path(__file__).resolve().parent.parent
P, H = round(math.pi, 3), round(math.pi / 2, 3)
dice = random.Random(4)
CLOTHES = ["soldier", "soldier_east", "sheepskin", "coat_white", "work_blue", "work_yellow", "coat_green", "coat_grey", "coat_brown", "coat_red"]
infected = [dict(id=f"walker_{n + 1}", kind="stander", at=[round(-15 + (n % 7) * 5 + dice.uniform(-1, 1), 1), round(-30 + (n // 7) * 6 + dice.uniform(-1, 1), 1)],
    facing=round(dice.uniform(-P, P), 2), lying=n in (3, 9), players=1, look=dict(clothes=CLOTHES[n % len(CLOTHES)])) for n in range(14)]
scene = dict(id="try_people", name="Try people", size=[-40, -40, 40, 40], light=dict(hour=1, dark=0.6, night=True),
    lights=[dict(id="lamp_west", kind="lamp", at=[-9, 20], high=4.6, reach=13, **{"from": "town"}), dict(id="lamp_east", kind="lamp", at=[11, 4], high=4.6, reach=13, **{"from": "town"}),
        dict(id="fire", kind="fire", at=[14, 26], high=0.4, reach=7)],
    start=[[0, 32, -H], [3, 32, -H], [-3, 32, -H], [6, 32, -H]], ground=[dict(kind="grass", rect=[-40, -40, 80, 80])],
    walls=[], windows=[], buildings=[], doors=[], props=[],
    spots=[dict(id="crate", kind="search", at=[3, 27], label="Crate", seconds=2, for_each_two=False,
        holds=[dict(thing=t, count=n) for t, n in (("spade", 1), ("pistol", 1), ("pistol_rounds", 32), ("dressing", 2), ("torch", 1))])],
    infected=infected,
    roads=dict(points=dict(north_a=[-22, -40], mid_a=[-22, 0], south_a=[-22, 40], north_b=[22, -40], mid_b=[22, 0], south_b=[22, 40]),
        ways=[dict([("from", a), ("to", b), ("speed", 8)]) for a, b in (("north_a", "mid_a"), ("mid_a", "south_a"), ("north_b", "mid_b"), ("mid_b", "south_b"), ("mid_a", "mid_b"))],
        **{"in": ["north_a", "south_b"], "out": ["south_a", "north_b"]}, flee="south_a", gate=dict(point="south_a", every=[1.8, 3.0]), moving=4, every=[1.0, 3.0], follow=4,
        stops=[], parking=[], lines=[]),
    town=dict(tension=0, keep=0, places=dict(field=[[-9, 20], [-8, 20], [8, 18], [9, 18], [-4, 12], [-3, 12.4], [10, 26], [10.8, 26.5]], corners=[[-14, 24], [14, 10], [-14, 8], [14, 30], [0, 6]]),
        homes=[], queues=[], away=[[-14, 39], [14, 39]],
        days=dict(talks=[{"do": "walk", "at": "corners"}, {"do": "talk", "at": "field", "seconds": [8, 20]}], strolls=[{"do": "walk", "at": "corners"}, {"do": "stand", "at": "corners", "seconds": [2, 6]}])),
    people=[dict(count=10, day="talks"), dict(count=9, day="strolls"), dict(id="zakhar", name="Zakhar", at=[4, 24], facing=H, day=[])],
    cars=[dict(id="beige_car", kind="small_car", at=[-6, 26], facing=0.4, look=dict(paint="#c8b88f"), players=True, fuel=20), dict(id="old_van", kind="van", at=[12, 22], facing=2.0, players=True),
        dict(id="wreck", kind="estate", at=[-12, 14], facing=1.2, state="burnt")],
    places=dict(yard=dict(rect=[-40, -40, 80, 80], name="The field")), tide=dict(budget=0), course=[])
(root / "dead_ground/data/scenes/try_people.json").write_text("{\n" + ",\n".join(f" {json.dumps(k)}: {json.dumps(v)}" for k, v in scene.items()) + "\n}\n", encoding="utf-8")

missions = root / "dead_ground_missions"
s = json.loads((missions / "scenarios/try_yard.json").read_text(encoding="utf-8"))
s["title"], s["about"] = "@people.title", "@people.about"
s["note"] = "For trying Dead Ground's own people, infected and cars in the game: no soldier of the game is below them. They are all in the mod's part."
del s["unit_types"], s["groups"]["infected"], s["places"]["elsewhere"]
s["sides"]["east"] = dict(led_by="story")
s["places"]["men"] = {"at": [46, -345], "radius": 3}
s["groups"]["men"] = dict(side="west", units=["rifles:4"], at="men", owner="frozen")      # the game's own, to look at beside ours
del s["with_mods"]["dead_ground"]["infected"]
s["with_mods"]["dead_ground"].update(scene="try_people", models=True)
(missions / "scenarios/try_people.json").write_text(json.dumps(s, indent="\t", ensure_ascii=False) + "\n", encoding="utf-8")
p = json.loads((missions / "pack.json").read_text(encoding="utf-8"))
if "try_people" not in p["scenarios"]:
    p["scenarios"].append("try_people")
    (missions / "pack.json").write_text(json.dumps(p, indent="\t") + "\n", encoding="utf-8")
t = json.loads((missions / "text/en.json").read_text(encoding="utf-8"))
t.update({"people.title": "Try people", "people.about": "Townspeople, cars and the infected of our own on an open field. A small scene for trying Dead Ground."})
(missions / "text/en.json").write_text(json.dumps(t, indent="\t", ensure_ascii=False) + "\n", encoding="utf-8")
