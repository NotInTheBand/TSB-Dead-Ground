#!/usr/bin/env python3
"""Makes dead_ground/data/scenes/far_try.json: one land of 3,980 m with OP Echo, Bondarnaya Street and that street twice more, far
from each other, a road between the first two and a river (docs/FAR.md). A try, no scene for players.
    python3 dev/make_far_try.py"""
import json, pathlib

SCENES = pathlib.Path(__file__).resolve().parent.parent / "dead_ground/data/scenes"
HALF = 1990
ECHO, STREET = [200, -640], [1350, 700]
WAY = [[298, -628], [700, -628], [700, 850], [1294, 850]]


def main():
    echo = json.loads((SCENES / "echo_home.json").read_text())
    street = json.loads((SCENES / "cooper_street.json").read_text())
    ground = [{"kind": "grass", "rect": [-HALF, -HALF, 2 * HALF, 2 * HALF]}]
    for a, b in zip(WAY, WAY[1:]):
        x, z = min(a[0], b[0]) - 3.5, min(a[1], b[1]) - 3.5
        ground.append({"kind": "road", "rect": [x, z, abs(a[0] - b[0]) + 7, abs(a[1] - b[1]) + 7]})
    names = ["echo", "bend_north", "bend_south", "street"]
    out = {
        "id": "far_try", "name": "Near and far", "size": [-HALF, -HALF, HALF, HALF], "light": echo["light"], "kit": echo["kit"],
        "start": [[x + ECHO[0], z + ECHO[1], f] for x, z, f in echo["start"]],
        "land": {"places": [
            {"id": "echo", "scene": "echo_home", "origin": ECHO, "turn": 0, "size": echo["size"], "crew": True},
            {"id": "street", "scene": "cooper_street", "origin": STREET, "turn": 0, "size": street["size"]},
            {"id": "west", "scene": "cooper_street", "origin": [-1500, -1500], "turn": 1, "size": street["size"], "as": "w_"},
            {"id": "south", "scene": "cooper_street", "origin": [-1400, 1400], "turn": 2, "size": street["size"], "as": "s_"}],
            "water": [[-HALF, 100, HALF + 600, 30]]},
        "ground": ground,
        "roads": {"players": 15, "points": dict(zip(names, WAY)), "ways": [{"from": a, "to": b, "speed": 15} for a, b in zip(names, names[1:])]},
        "town": {}, "cars": [{"id": "patrol", "kind": "estate", "at": [302, -626.4], "facing": 0, "look": {"paint": "#59604a"}, "players": True, "engine": True}],
        "places": {}, "tide": {"budget": 0}, "course": [], "infected": [], "people": []}
    (SCENES / "far_try.json").write_text(json.dumps(out, indent=1) + "\n")
    (SCENES / "far_try.words.json").write_text(json.dumps({"talks": {}}) + "\n")


if __name__ == "__main__":
    main()
