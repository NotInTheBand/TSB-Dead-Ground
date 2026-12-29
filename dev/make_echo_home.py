#!/usr/bin/env python3
"""Writes the scenario "The Safehouse": the Yard's OP Echo after the night inside of Defilade, for one to four people. Whoever
goes out through its south gate finds Cooper Street next, with everything they carry and whoever they hired. The scene itself is
dead_ground/data/scenes/echo_home.json, the same one that the Yard plays. Change this file, not the .json.

    python3 dev/make_echo_home.py          after dev/make_cooper_street.py, whose scenario it begins from
"""
import json, pathlib, sys
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import closing
root = pathlib.Path(__file__).resolve().parent.parent
missions = root / "dead_ground_missions"
scene = json.loads((root / "dead_ground/data/scenes/echo_home.json").read_text(encoding="utf-8"))
AT = (0, 0)                         # where the scene's 0, 0 lies: in the middle of the map
left, top, right, bottom = [v + AT[i % 2] for i, v in enumerate(scene["size"])]

def wood(x0, y0, x1, y1): return {"outline": [[x0, y0], [x1, y0], [x1, y1], [x0, y1]], "density": 60}

GAP, DEEP = 14, 90                  # the wood begins a little behind our own ground
x0, x1, y0, y1 = left - GAP, right + GAP, top - GAP, bottom + GAP
s = json.loads((missions / "scenarios/cooper_street.json").read_text(encoding="utf-8"))
s.update(title="@echo.title", about="@echo.about", minutes=20)
s["difficulty"]["says"] = {
    "easy": "A quiet place to begin. Work for rubles, hire men, or just go on.",
    "normal": "The same work for the same pay. Outside the fence they are faster.",
    "hard": "The same work for the same pay. Outside the fence every noise counts."}
s["note"] = "The Yard's safehouse in Defilade. What people have on them when they leave goes on into Cooper Street (rules/onward.gd in Dead Ground), so that one comes next in pack.json. Written by dev/make_echo_home.py."
s["map"]["country"]["woods"] = dict(west=wood(x0 - DEEP, y0 - DEEP, x0, y1 + DEEP), east=wood(x1, y0 - DEEP, x1 + DEEP, y1 + DEEP), north=wood(x0, y0 - DEEP, x1, y0), south=wood(x0, y1, x1, y1 + DEEP))
s["places"] = dict(echo=dict(at=list(AT), radius=20))
for seat, (x, y, _) in zip(("medic", "driver", "scout", "signaller"), scene["start"]):
    s["places"]["start_" + seat] = dict(at=[round(x + AT[0], 1), round(y + AT[1], 1)], radius=2)
closing.ends_with(s, "@echo.goal", "@echo.title", "@echo.done")
s["with_mods"]["dead_ground"].update(scene="echo_home", at="echo")
(missions / "scenarios/echo_home.json").write_text(json.dumps(s, indent="\t", ensure_ascii=False) + "\n", encoding="utf-8")

p = json.loads((missions / "pack.json").read_text(encoding="utf-8"))
if "echo_home" not in p["scenarios"]:
    p["scenarios"].insert(p["scenarios"].index("cooper_street"), "echo_home")
    (missions / "pack.json").write_text(json.dumps(p, indent="\t") + "\n", encoding="utf-8")
t = json.loads((missions / "text/en.json").read_text(encoding="utf-8"))
t.update({"echo.title": "The Safehouse", "echo.about": "A post behind a fence, with a stove, a counter and work for whoever wants it. One to four of you. What you carry and whom you hire comes along to Cooper Street. You can begin here: whoever hasn't played the night before gets all the important things.",
    "echo.goal": "Set out from the safehouse",
    "echo.done": "You leave the post behind. Next is Cooper Street, and what you carry and whom you hired is kept for it."})
(missions / "text/en.json").write_text(json.dumps(t, indent="\t", ensure_ascii=False) + "\n", encoding="utf-8")
