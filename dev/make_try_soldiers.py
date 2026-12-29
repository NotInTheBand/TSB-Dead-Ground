#!/usr/bin/env python3
"""Writes the scene and the scenario "Try soldiers": a small post at night, twenty soldiers who fight with the game's own AI, and
thirty-two unseen ones to aim at. Townspeople, infected and scenes are put there by whoever tries it. Change it here, not in the .json.

    python3 dev/make_try_soldiers.py
"""
import json, math, pathlib
root = pathlib.Path(__file__).resolve().parent.parent
H = round(math.pi / 2, 3)
AT = [42, -368]              # the middle of the field on the map
POST = [-28, 0]
scene = dict(id="try_soldiers", name="Try soldiers", size=[-40, -40, 40, 40], light=dict(hour=1, dark=0.6, night=True),
    lights=[dict(id="lamp_post", kind="lamp", at=[-24, 0], high=4.6, reach=14, **{"from": "town"}), dict(id="lamp_street", kind="lamp", at=[8, 0], high=4.6, reach=14, **{"from": "town"})],
    start=[[-36, 34, 0], [-36, 36, 0], [-38, 34, 0], [-38, 36, 0]], ground=[dict(kind="grass", rect=[-40, -40, 80, 80])],
    walls=[], windows=[], buildings=[], doors=[], props=[], spots=[],
    infected=[dict(id="sleeper", kind="stander", at=[38, 38], facing=0, lying=True, players=1)],
    soldiers=dict(posts=[dict(id="gate", side="west", at=POST, radius=6)],
        men=[dict(id=f"guard_{n + 1}", side="west", task="defend", at=[POST[0] + (2 if n < 3 else -1), (n - 1) * 2.5 if n < 3 else (n - 3.5) * 4], facing=0) for n in range(5)]),
    roads=dict(points=dict(a=[36, -40], b=[36, 40]), ways=[dict([("from", "a"), ("to", "b"), ("speed", 8)])], **{"in": ["a"], "out": ["b"]}, flee="b", moving=0, every=[1000, 2000], follow=4, stops=[], parking=[], lines=[]),
    town=dict(tension=0, keep=0, places=dict(lamp=[[7, 2], [9, 3], [6, -3], [10, -2], [8, 5], [5, 1]]), homes=[], queues=[], away=[[36, 38], [36, -38]],
        days=dict(talks=[{"do": "walk", "at": "lamp"}, {"do": "talk", "at": "lamp", "seconds": [20, 40]}])),
    people=[], cars=[], places=dict(yard=dict(rect=[-40, -40, 80, 80], name="The field")), tide=dict(budget=0), course=[])
(root / "dead_ground/data/scenes/try_soldiers.json").write_text("{\n" + ",\n".join(f" {json.dumps(k)}: {json.dumps(v)}" for k, v in scene.items()) + "\n}\n", encoding="utf-8")

missions = root / "dead_ground_missions"
s = json.loads((missions / "scenarios/try_people.json").read_text(encoding="utf-8"))
s["title"], s["about"] = "@soldiers.title", "@soldiers.about"
s["note"] = "For trying soldiers who fight Dead Ground's infected with the game's own AI. Those of the east are never seen: they are what the others aim at."
s["map"]["props"] = {f"wall_{n + 1}": {"kind": "stone_wall", "tall": 1.1, "points": [[AT[0] + x1, AT[1] + z1], [AT[0] + x2, AT[1] + z2]]}
    for n, (x1, z1, x2, z2) in enumerate([(-24, -7, -24, -2.5), (-24, 2.5, -24, 7), (-26, -9, -31, -9)])}      # low, to take cover behind
s["places"].update(start=dict(at=[AT[0] - 36, AT[1] + 34], radius=2), post=dict(at=[AT[0] + POST[0], AT[1] + POST[1]], radius=5), elsewhere=dict(at=[42, -560], radius=20))
s["unit_types"] = {"clothes_1": {"from": "rifles", "name": "@try.infected", "uniform": 1}}
del s["groups"]["men"], s["places"]["men"]
s["groups"]["guards"] = dict(side="west", units=["rifles:8", "rifles:8", "rifles:4"], at="post", owner="frozen")
s["groups"]["targets"] = dict(side="east", units=["clothes_1:8"] * 4, at="elsewhere", owner="frozen")
s["groups"]["enemies"] = dict(side="east", units=["rifles:4"], at="elsewhere", owner="frozen")        # for guards who turn hostile
s["with_mods"]["dead_ground"].update(scene="try_soldiers", soldiers={"west": "guards", "against": "enemies"}, targets="targets")
(missions / "scenarios/try_soldiers.json").write_text(json.dumps(s, indent="\t", ensure_ascii=False) + "\n", encoding="utf-8")
p = json.loads((missions / "pack.json").read_text(encoding="utf-8"))
if "try_soldiers" not in p["scenarios"]:
    p["scenarios"].append("try_soldiers")
    (missions / "pack.json").write_text(json.dumps(p, indent="\t") + "\n", encoding="utf-8")
t = json.loads((missions / "text/en.json").read_text(encoding="utf-8"))
t.update({"soldiers.title": "Try soldiers", "soldiers.about": "A small post at night, held against the infected. A small scene for trying Dead Ground."})
(missions / "text/en.json").write_text(json.dumps(t, indent="\t", ensure_ascii=False) + "\n", encoding="utf-8")
