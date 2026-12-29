#!/usr/bin/env python3
"""Makes the models of things small enough for the mod: python3 dev/things.py <folder with the .glb files>
Works like dev/vehicles.py and with its functions. Writes dead_ground/art/things_3d/<name>.glb.gz for every name that
things.json names."""
import re, sys, tempfile
from pathlib import Path
import numpy as np

FROM = Path(sys.argv[1])
with tempfile.TemporaryDirectory() as empty:        # it works through a folder as soon as it is loaded
    sys.argv = [sys.argv[0], empty]
    import vehicles
TO = Path(__file__).resolve().parent.parent / "dead_ground/art/things_3d"
BIG = {"rail_track", "log_stack", "saw_bench", "field_kitchen", "table", "radio_table", "shelf", "shelf_b", "counter", "counter_b", "sandwall", "barricade", "workbench", "tent", "shed", "hut", "post_boxes", "fountain", "lookout", "roof_net", "store_rack", "car_place"}
WHOLE = {"wire_wing": ("wire_door", "door")}        # one part of a file
# Made of many boards, which would all get an edge: these get that of plain boxes instead, up to this height, ...
BOXES = {"tin_target": 0.148, "crate_plain": 9, "cupboard": 9, "shelf": 9, "shelf_b": 9, "counter": 1.03, "counter_b": 1.03, "post_boxes": 9}
# ... and these one for their top, between these heights. What lies on it has none, legs and chairs keep theirs.
TOPS = {"table": (0.74, 0.80), "radio_table": (0.74, 0.80), "workbench": (0.79, 0.87)}
closed = vehicles.edge


def box(low, high):
    p = np.array([[(low, high)[k >> a & 1][a] for a in range(3)] for k in range(8)], float)
    q = [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)]
    n = np.sign(p - (np.array(low) + high) / 2) / 3 ** 0.5
    return p, n, np.array([[a, b, c, a, c, d] for a, b, c, d in q]).ravel()


def edge(name, pos, nor, tri, least):
    if name in BOXES:
        in_it = pos[pos[:, 1] <= BOXES[name]]
        return box(in_it.min(0), in_it.max(0))
    if name in TOPS:
        lo, hi = TOPS[name]
        p, n, t = closed(pos, nor, tri, least)
        t = t.reshape(-1, 3)
        part = pos[(pos[:, 1] > lo) & (pos[:, 1] < hi)]
        keep = (p[t][:, :, 1].max(1) < hi) & (p[t][:, :, 1].min(1) < lo - 0.13)
        used, back = np.unique(t[keep], return_inverse=True)
        a, b, c = box([part[:, 0].min(), lo, max(part[:, 2].min(), -0.46)], [part[:, 0].max(), hi, min(part[:, 2].max(), 0.46)])
        return np.concatenate([p[used], a]), np.concatenate([n[used], b]), np.concatenate([back.ravel(), c + len(used)])
    return closed(pos, nor, tri, least)


total = 0
names = set(re.findall(r'"([a-z_0-9]+)"', (TO / "things.json").read_text())) | set(WHOLE)
for name in sorted(names):
    file, part = WHOLE.get(name, (name, None))
    if not (FROM / (file + ".glb")).exists():
        continue
    nodes, picture = vehicles.read(FROM / (file + ".glb"))
    if part:
        nodes = [("body", [0, 0, 0], None) + n[3:] for n in nodes if n[0] == part]
    else:       # nothing opens: one mesh
        at = np.cumsum([0] + [len(n[3]) for n in nodes])
        nodes = [("room" if name.startswith("room_") else "body", [0, 0, 0], None, np.concatenate([n[3] + np.array(n[1], np.float32) for n in nodes]), np.concatenate([n[4] for n in nodes]),
                  np.concatenate([n[5] for n in nodes]), np.concatenate([n[6].astype(int) + a for n, a in zip(nodes, at)]))]
    high = max(n[3][:, 1].max() for n in nodes)
    # small parts have no edge of their own, or there would be more edge than thing
    vehicles.edge = lambda p, n, t, least: edge(name, p, n, t, 0.3 if high < 1.3 else 0.45)
    vehicles.PICTURE = 1024 if name.startswith("room_") or name in {"wagon", "fire_tower", "factory_chimney", "ferris_wheel"} else 768 if name in BIG else 384
    to = TO / (name + ".glb.gz")
    big = vehicles.write(to, nodes, picture)
    total += to.stat().st_size
    print(f"{name:20}{to.stat().st_size / 1e3:7.0f} KB{big / 1e3:7.0f}  {sum(len(n[6]) for n in nodes) // 3} triangles, {[n[0] for n in nodes]}")
print(round(total / 1e6, 2), "MB")
