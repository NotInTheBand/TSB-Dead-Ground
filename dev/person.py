#!/usr/bin/env python3
"""Brings one new body into the mod: python3 dev/person.py <folder with <who>.glb and <who>_far.glb> <who>=<scale> ...
What wears a backpack (<who>_pack.glb) and lies in the same folder comes along. Afterwards run dev/pictures.gd."""
import json
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from people import KEEP, TO, smaller


def main() -> None:
    of = pathlib.Path(sys.argv[1])
    about = json.loads((TO / "people.json").read_text())
    for arg in sys.argv[2:]:
        who, scale = arg.split("=")
        about["people"].setdefault(who, {"infected": False})["scale"] = float(scale)
        for f in [f"{who}.glb", f"{who}_far.glb", f"{who}_pack.glb"]:
            if (of / f).exists():
                (TO / f).write_bytes(smaller((of / f).read_bytes()))
                (TO / (f + ".import")).write_text(KEEP)
    (TO / "people.json").write_text(json.dumps(about, separators=(",", ":")) + "\n")


if __name__ == "__main__":
    main()
