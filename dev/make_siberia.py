#!/usr/bin/env python3
"""Writes the scenario "Siberia": map 2, the large land, inside of Defilade, for one to four people. The scene is
dead_ground/data/scenes/map_2.json, the same one that the Yard plays. The game draws the land, the roads, the river and the woods; every
house, wall, lamp, car and person is ours. Run it after make_map_2.py. Change this file, not the .json.

    python3 dev/make_siberia.py <land>
"""
import json, pathlib, sys
import make_box_land as box
root = pathlib.Path(__file__).resolve().parent.parent
missions = root / "dead_ground_missions"
scene = json.loads((root / "dead_ground/data/scenes/map_2.json").read_text(encoding="utf-8"))
AT = (0, -int(box.MID))             # where the scene's 0, 0 lies: the land is 3,800 m from north to south, the map's middle is its middle
ROLES = ("medic", "driver", "scout", "signaller")
land, roads = box.drawn(json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")), box.all_cities())
land["roads"].update(box.longest(roads, list(roads), box.MOST_ROADS - len(land["roads"])))      # shorter streets stay snow
land["hills"] = {}                  # our houses stand level, and the Box doesn't know where they are
# nobody of the game starts anywhere, but its soldiers have to stand on dry ground until ours take over
s = json.loads((missions / "scenarios/cooper_street.json").read_text(encoding="utf-8"))
s.update(title="@siberia.title", about="@siberia.about", minutes=240)
s["note"] = "Dead Ground's large land in Defilade, from OP Echo to the far south. Written by dev/make_siberia.py."
s["map"] = dict(code="W3-0C3T-R0H0W1-F-DEAD1", across=3980, country=land)
s["places"] = dict(land=dict(at=list(AT), radius=20))
for seat, (x, y, _) in zip(ROLES, scene["start"]):
    s["places"]["start_" + seat] = dict(at=[round(x + AT[0], 1), round(y + AT[1], 1)], radius=2)
s["values"] = {n: v for n, v in s["values"].items() if n not in ("took_pistol", "said_her_name")}
s["goals"], s["events"] = {}, {n: e for n, e in s["events"].items() if n != "through"}
s["events"]["through"] = dict(when=dict(value="dead_ground_done", equals=True), do=[{"end": "through"}])
s["endings"] = {"through": dict(result="won", title="@siberia.done", text="@cooper.told")}
part = s["with_mods"]["dead_ground"]
part.update(scene="map_2", at="land", counts={n: w for n, w in part["counts"].items() if n in s["values"]})
(missions / "scenarios/siberia.json").write_text(json.dumps(s, indent="\t", ensure_ascii=False) + "\n", encoding="utf-8")

p = json.loads((missions / "pack.json").read_text(encoding="utf-8"))
if "siberia" not in p["scenarios"]:
    p["scenarios"].append("siberia")
    (missions / "pack.json").write_text(json.dumps(p, indent="\t") + "\n", encoding="utf-8")
t = json.loads((missions / "text/en.json").read_text(encoding="utf-8"))
t.update({"siberia.title": "Siberia", "siberia.about": "The large land around OP Echo: two cities, villages, farms and a front, 3.8 kilometres from north to south. Being built, and never played in Defilade by anybody yet.",
    "siberia.done": "You are through."})
(missions / "text/en.json").write_text(json.dumps(t, indent="\t", ensure_ascii=False) + "\n", encoding="utf-8")
