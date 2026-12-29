#!/usr/bin/env python3
"""Brings the backpacks into the mod: python3 dev/packs.py <folder with packs.json and its .glb files>

Worn and on the ground, the four people with straps on, and what each of them has on the back in any case. The files get
smaller on the way like the people's (dev/people.py). packs.json there says where each pack hangs."""
import json
import pathlib
import sys

import people

of = pathlib.Path(sys.argv[1])
about = json.loads((of / "packs.json").read_text())
files = [p[k] for p in about["packs"].values() for k in ("worn", "ground")]
for who, packs in about["people"].items():
    files.append(who + "_pack.glb")
    if any("own_at" in p for p in packs.values()):
        files.append(f"own_{who.removesuffix('_civil')}.glb")
for f in files:
    (people.TO / f).write_bytes(people.smaller((of / f).read_bytes()))
    (people.TO / (f + ".import")).write_text(people.KEEP)
(people.TO / "packs.json").write_text(json.dumps({"bone": about["bone"], "packs": sorted(about["packs"]), "people": about["people"]}, separators=(",", ":")) + "\n")
print(sum((people.TO / f).stat().st_size for f in files) // 1000, "KB")
