#!/usr/bin/env python3
"""python3 dev/pack_play.py <The Scenario Box repository> <its commit> <what was tried, one or two lines> [zip]
Packs what a player needs to play Cooper Street in Defilade: Dead Ground, its mission, The Scenario Box, and a page to read.
Both mods come from what is committed. Our own test scenes stay out."""
import io, json, pathlib, subprocess, sys, tarfile, tempfile, zipfile

HERE = pathlib.Path(__file__).resolve().parent.parent
PLAY = ["echo_home", "cooper_street"]
WHEN = (2026, 1, 1, 0, 0, 0)


def git(repo, *a):
    return subprocess.check_output(["git", "-C", str(repo), *a])


def main():
    box, of_box, tried = sys.argv[1:4]
    to = pathlib.Path(sys.argv[4]) if len(sys.argv) > 4 else HERE / "build/DeadGround-in-Defilade.zip"
    if git(HERE, "status", "--porcelain").strip():
        sys.exit("There are changes that aren't committed")
    top, files = to.stem, {}
    with tempfile.TemporaryDirectory() as d:
        small = pathlib.Path(d) / "mod.zip"
        subprocess.run([sys.executable, str(HERE / "dev/pack_mod.py"), str(small)], check=True)
        with zipfile.ZipFile(small) as m:
            files.update({n: m.read(n) for n in m.namelist()})
    ours = "dead_ground_missions/scenarios/"
    files = {n: b for n, b in files.items() if not n.startswith(ours) or n[len(ours):].split("/")[0].removesuffix(".json") in PLAY}
    pack = json.loads(files["dead_ground_missions/pack.json"])
    pack["scenarios"] = PLAY
    files["dead_ground_missions/pack.json"] = json.dumps(pack, indent="\t").encode()
    files["dead_ground_missions/LICENSE"] = (HERE / "LICENSE").read_bytes()
    with tarfile.open(fileobj=io.BytesIO(git(box, "archive", of_box, "scenario_box"))) as t:
        files.update({f.name: t.extractfile(f).read() for f in t.getmembers() if f.isfile()})
    said = lambda repo, at: git(repo, "log", "-1", "--format=%h, %cs", at).decode().strip()
    versions = f"This download: Dead Ground {said(HERE, 'HEAD')}, The Scenario Box {said(box, of_box)}\n"
    page = (HERE / "dev/README-defilade.txt").read_text("utf-8").replace("@TRIED@", tried) + versions
    files["README.txt"] = page.replace("\n", "\r\n").encode("utf-8")
    files["CREDITS.md"] = (HERE / "CREDITS.md").read_bytes()
    to.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(to, "w", zipfile.ZIP_DEFLATED) as z:
        for n in sorted(files):
            z.writestr(zipfile.ZipInfo(f"{top}/{n}", WHEN), files[n], zipfile.ZIP_DEFLATED)
    print(f"{to}: {len(files)} files, {to.stat().st_size // 1024} KB. {versions}", end="")


if __name__ == "__main__":
    main()
