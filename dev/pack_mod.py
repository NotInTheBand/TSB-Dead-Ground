#!/usr/bin/env python3
"""Packs Dead Ground for the mods folder of Defilade: python3 dev/pack_mod.py [zip]. Both mods are in it, unpack it into `mods`."""
import pathlib, sys, zipfile

HERE = pathlib.Path(__file__).resolve().parent.parent
to = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else HERE / "build/dead-ground-mod.zip"
NEVER = {".import", ".uid", ".tscn"}
YARD = {"body_yard/voices.gd"}          # the only file of the Yard that a battle needs, too

files = []
for top in ["dead_ground", "dead_ground_missions"]:
    for f in sorted((HERE / top).rglob("*")):
        part = f.relative_to(HERE / top).as_posix()
        if f.is_file() and f.suffix not in NEVER and (not part.startswith("body_yard/") or part in YARD):
            files.append((f, f"{top}/{part}"))
to.parent.mkdir(parents=True, exist_ok=True)
with zipfile.ZipFile(to, "w", zipfile.ZIP_DEFLATED) as z:
    for f, name in files:
        z.writestr(zipfile.ZipInfo(name, (2026, 1, 1, 0, 0, 0)), f.read_bytes(), zipfile.ZIP_DEFLATED)
print(f"{to}: {len(files)} files, {to.stat().st_size // 1024} KB")
