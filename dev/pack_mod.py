#!/usr/bin/env python3
"""Packs Dead Ground for the mods folder of Defilade: python3 dev/pack_mod.py [zip]. Both mods are in it, unpack it into `mods`.

The Yard's own files stay out, apart from those that a battle uses, too. Which ones those are is read from the scripts: it begins
at main.gd and follows every name of a file of ours. A name that leads nowhere stops the packing, because the game would only
show that something is missing once somebody plays."""
import pathlib, re, sys, zipfile

from lean import lean

HERE = pathlib.Path(__file__).resolve().parent.parent
MOD = HERE / "dead_ground"
NEVER = {".import", ".uid", ".tscn"}
ONLY_IF_USED = ("body_yard/", "together/")
FOLDERS = "art|body_defilade|body_yard|data|rules|screen|together"
NAMED = re.compile(r'"((?:%s)/[a-z0-9_/]+(?:\.[a-z]+)?)"' % FOLDERS)


def used():
    """Every script and shader that main.gd leads to, by the names in them."""
    found, open_ = set(), ["main.gd", "lib.gd"] + [f.relative_to(MOD).as_posix() for d in ("rules", "screen", "body_defilade") for f in sorted((MOD / d).glob("*.gd"))]
    lost = []
    while open_:
        n = open_.pop()
        if n in found:
            continue
        found.add(n)
        for line in (MOD / n).read_text("utf-8").splitlines() if n.endswith((".gd", ".gdshader", ".gdshaderinc")) else []:
            if line.lstrip().startswith("#"):
                continue
            for name in NAMED.findall(line):
                at = [f for f in (name, name + ".gd", name + ".json") if (MOD / f).is_file()]
                if at:
                    open_.append(at[0])
                elif not (MOD / name).is_dir():
                    lost.append(f"{n} names {name}, which isn't there")
    if lost:
        sys.exit("\n".join(lost))
    return found


def main():
    to = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else HERE / "build/dead-ground-mod.zip"
    need, files = used(), []
    for top in ["dead_ground", "dead_ground_missions"]:
        for f in sorted((HERE / top).rglob("*")):
            part = f.relative_to(HERE / top).as_posix()
            if f.is_file() and f.suffix not in NEVER and (not part.startswith(ONLY_IF_USED) or part in need):
                files.append((f, f"{top}/{part}"))
    whole = {name: f.read_bytes() for f, name in files}
    lean(whole)
    to.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(to, "w", zipfile.ZIP_DEFLATED) as z:
        for name, b in whole.items():
            z.writestr(zipfile.ZipInfo(name, (2026, 1, 1, 0, 0, 0)), b, zipfile.ZIP_DEFLATED)
    print(f"{to}: {len(files)} files, {to.stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
