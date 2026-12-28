"""What the scene makers share: a house is easier to say as "a rectangle with a door here" than as forty walls."""
import json, os

SCENES = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "dead_ground", "data", "scenes")
E, S, W, N = 0.0, 1.571, 3.142, -1.571
walls, windows, buildings, doors, props, spots, infected, ground = [], [], [], [], [], [], [], []


def r(v):
    v = round(float(v), 3)
    return int(v) if v == int(v) else v


def line(x0, z0, x1, z1, kind="house", height=2.8, gaps=(), hides=True, stops=True):
    """A straight wall along x or z, left open at gaps [(from, to)] along its direction."""
    along_x = z0 == z1
    a, b = (min(x0, x1), max(x0, x1)) if along_x else (min(z0, z1), max(z0, z1))
    for g0, g1 in sorted(gaps) + [(b, b)]:
        if g0 - a > 0.01:
            p = [[r(a), r(z0)], [r(g0), r(z0)]] if along_x else [[r(x0), r(a)], [r(x0), r(g0)]]
            walls.append({"from": p[0], "to": p[1], "height": height, "kind": kind, "hides": hides, "stops": stops})
        a = g1


def door(id, x, z, wide, along, **more):
    h = wide / 2
    d = {"id": id, "from": [r(x - h), r(z)] if along == "x" else [r(x), r(z - h)],
         "to": [r(x + h), r(z)] if along == "x" else [r(x), r(z + h)],
         "open": False, "locked": False, "key": "", "bar": False, "kind": "door"}
    d.update(more)
    doors.append(d)


def house(id, name, x0, z0, x1, z1, enter=False, height=6.5, gaps=None, rooms=None, look="brick", front=None, floors=2):
    """gaps: {"n"|"s"|"w"|"e": [(from, to, "door"|"window")]}. A house nobody enters gets painted windows."""
    gaps = gaps or {}
    for side, l in (("n", (x0, z0, x1, z0)), ("s", (x0, z1, x1, z1)), ("w", (x0, z0, x0, z1)), ("e", (x1, z0, x1, z1))):
        gs = gaps.get(side, [])
        line(*l, kind="house", height=2.8 if enter else height, gaps=[(g[0], g[1]) for g in gs])
        for g in gs:
            if g[2] == "window":
                a, b = ([g[0], l[1]], [g[1], l[1]]) if side in "ns" else ([l[0], g[0]], [l[0], g[1]])
                windows.append({"from": [r(v) for v in a], "to": [r(v) for v in b], "building": id, "lamp": False, "floor": 0, "shut": False})
    b = {"id": id, "name": name, "rect": [r(x0), r(z0), r(x1 - x0), r(z1 - z0)], "enter": enter, "height": height, "look": look, "floors": floors,
         "rooms": rooms or []}
    buildings.append(b)
    if front:
        x = x1 if front == "e" else x0
        z = z0 + 1.6
        while z + 1.2 < z1 - 0.6:
            for f in range(0 if not enter else 1, floors):
                windows.append({"from": [r(x), r(z)], "to": [r(x), r(z + 1.2)], "building": id, "lamp": False, "floor": f, "shut": True})
            z += 3.4


n_prop = [0]


def prop(kind, x, z, w, d, height, turn=0.0, blocks="walk", id=None, **more):
    n_prop[0] += 1
    p = {"id": id or "%s_%d" % (kind, n_prop[0]), "kind": kind, "at": [r(x), r(z)], "size": [r(w), r(d)], "height": height, "turn": r(turn), "blocks": blocks}
    p.update(more)
    props.append(p)


def spot(id, kind, x, z, label, seconds=3, holds=(), **more):
    s = {"id": id, "kind": kind, "at": [r(x), r(z)], "label": label, "seconds": seconds,
         "holds": [{"thing": t, "count": c} for t, c in holds], "for_each_two": False}
    s.update(more)
    spots.append(s)


def dead(id, x, z, facing, kind="stander", players=1, lying=False, **look):
    infected.append({"id": id, "kind": kind, "at": [r(x), r(z)], "facing": facing, "lying": lying, "players": players, "look": look})


def floor(kind, x0, z0, x1, z1):
    ground.append({"kind": kind, "rect": [r(x0), r(z0), r(x1 - x0), r(z1 - z0)]})


def write(scene):
    ids = [x["id"] for l in (buildings, doors, props, infected) for x in l]
    assert len(ids) == len(set(ids)), [i for i in ids if ids.count(i) > 1]
    with open(os.path.join(SCENES, scene["id"] + ".json"), "w", encoding="utf-8") as f:
        f.write("{\n")
        for i, (k, v) in enumerate(scene.items()):
            end = "\n" if i == len(scene) - 1 else ",\n"
            if isinstance(v, list) and v and isinstance(v[0], dict):
                f.write(json.dumps(k) + ": [\n" + ",\n".join("  " + json.dumps(e) for e in v) + "]" + end)
            else:
                f.write(json.dumps(k) + ": " + json.dumps(v) + end)
        f.write("}\n")
    print(len(walls), "walls", len(props), "props", len(spots), "spots", len([i for i in infected if i["players"] == 1]), "infected alone")
