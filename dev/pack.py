#!/usr/bin/env python3
"""Makes build/DeadGround-Yard-windows.zip: one program, a short README and the licences.

    python3 dev/pack.py [path of Godot 4.7.1]

Needs the export templates of the same Godot. Works in a copy, so nothing here changes. The card reads its pictures and
fonts as they are, so in that copy Godot is told to keep them and not to turn them into its own kind of file.
"""
import pathlib
import shutil
import subprocess
import sys
import tempfile
import zipfile

from lean import lean

HERE = pathlib.Path(__file__).resolve().parent.parent
GODOT = sys.argv[1] if len(sys.argv) > 1 else "godot"
NEEDED = ["lib.gd", "rules/world.gd", "data", "screen/screen.gd", "body_yard/ground.gd", "body_yard/yard.tscn"]


def godot(work, *args):
    done = subprocess.run([GODOT, "--headless", "--path", str(work), *args], capture_output=True, text=True)
    text = done.stdout + done.stderr
    if done.returncode or "SCRIPT ERROR" in text or "\nERROR" in text:
        sys.exit("Godot failed:\n" + text[-4000:])
    return done.stdout


def main():
    missing = [n for n in NEEDED if not (HERE / "dead_ground" / n).exists()]
    if missing:
        sys.exit("Not all parts are here: " + ", ".join(missing))
    build = HERE / "build"
    build.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        work = pathlib.Path(tmp) / "yard"
        shutil.copytree(HERE, work, ignore=shutil.ignore_patterns(".git", ".godot", "build", "*.import", "__pycache__"))
        for p in (work / "dead_ground" / "art").rglob("*"):
            if p.suffix in (".svg", ".png", ".woff2", ".glb"):
                p.with_name(p.name + ".import").write_text('[remap]\n\nimporter="keep"\n')
        models = {str(p): p.read_bytes() for p in (work / "dead_ground" / "art").rglob("*") if p.name.endswith((".glb", ".gz"))}
        lean(models)
        for p, b in models.items():
            pathlib.Path(p).write_bytes(b)
        (work / "build").mkdir()
        godot(work, "--import")
        licences = godot(work, "--no-header", "--script", "dev/licences.gd")
        godot(work, "--export-release", "Windows", str(work / "build" / "DeadGround-Yard.exe"))
        godot(work, "--export-pack", "Windows", str(build / "yard.pck"))     # the same content, to try it on Linux
        # what is missing in the program is only missed quietly there: people of glb once became simple figures for three zips
        wanted = sorted(str(p.relative_to(work)) for p in (work / "dead_ground").rglob("*") if p.is_file() and p.suffix not in (".import", ".uid", ".gd", ".tscn", ""))
        looks = pathlib.Path(tmp) / "looks"
        looks.mkdir()
        (looks / "looks.gd").write_text("extends SceneTree\nfunc _init():\n\tfor f in %s:\n\t\tif FileAccess.get_file_as_bytes('res://' + f).is_empty():\n\t\t\tprint('GONE ', f)\n\tquit()\n" % wanted)
        said = subprocess.run(["godot", "--headless", "--main-pack", str(build / "yard.pck"), "--script", str(looks / "looks.gd")], cwd=looks, capture_output=True, text=True).stdout
        gone = [l[5:] for l in said.splitlines() if l.startswith("GONE ")]
        if gone:
            sys.exit("Not in the program: " + ", ".join(gone))
        fonts = (work / "dead_ground/art/fonts/OFL.txt").read_text()
        own = (HERE / "LICENSE").read_text()
        texts = {
            "README.txt": (HERE / "dev/README-yard.txt").read_text(),
            "LICENSES.txt": "=== DEAD GROUND ===\n\n" + own + "\n\n=== OPEN SANS ===\n\n" + fonts + "\n\n" + licences,
        }
        # for a PC whose Vulkan is there but broken: where it is missing, Godot goes on by itself
        texts["If nothing shows, start this.bat"] = '@echo off\nstart "" "%~dp0DeadGround-Yard.exe" --rendering-method gl_compatibility\n'
        out = build / "DeadGround-Yard-windows.zip"
        with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
            z.write(work / "build" / "DeadGround-Yard.exe", "DeadGround-Yard/DeadGround-Yard.exe")
            for n, t in texts.items():
                z.writestr("DeadGround-Yard/" + n, t.replace("\r\n", "\n").replace("\n", "\r\n"))
    print(out, "%.1f MB" % (out.stat().st_size / 1e6))


main()
