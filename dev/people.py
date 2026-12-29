#!/usr/bin/env python3
"""Brings our finished people into the mod: python3 dev/people.py <folder with people.json and the .glb files>
                                          python3 dev/people.py --defilade <folder>     what only a battle of Defilade needs:
the players' people in winter clothes, <who>_far.glb, simpler bodies for a look from high above, and <who>_rime.jpg, the infected with dull rime instead of white snow,
which melts into the ground there.

The pictures on them get smaller on the way (512 points are plenty from above), so that twenty different people are
loaded in a moment. What a file was called by the program that made it stays out."""
import io
import json
import pathlib
import struct
import sys

from PIL import Image

HERE = pathlib.Path(__file__).resolve().parent.parent
TO = HERE / "dead_ground/art/people"
MOST = 512
KEEP = '[remap]\n\nimporter="keep"\n'


def smaller(raw: bytes) -> bytes:
    size = struct.unpack("<I", raw[12:16])[0]
    j = json.loads(raw[20:20 + size])
    body = raw[20 + size + 8:]
    images = {i["bufferView"]: i for i in j.get("images", [])}
    out = bytearray()
    for n, v in enumerate(j["bufferViews"]):
        part = body[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
        if n in images:
            i = Image.open(io.BytesIO(part)).convert("RGB")
            i.thumbnail((MOST, MOST), Image.LANCZOS)
            to = io.BytesIO()
            i.save(to, "JPEG", quality=90)
            part = to.getvalue()
            images[n]["mimeType"] = "image/jpeg"
        while len(out) % 4:
            out.append(0)
        v["byteOffset"] = len(out)
        v["byteLength"] = len(part)
        out += part
    while len(out) % 4:
        out.append(0)
    j["buffers"] = [{"byteLength": len(out)}]
    j["asset"] = {"version": "2.0"}
    text = json.dumps(j, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    return b"".join([struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(out)), struct.pack("<I4s", len(text), b"JSON"), text,
                     struct.pack("<I4s", len(out), b"BIN\0"), bytes(out)])


def picture(raw: bytes) -> bytes:
    """The colours of a body."""
    size = struct.unpack("<I", raw[12:16])[0]
    j = json.loads(raw[20:20 + size])
    of = j["textures"][j["materials"][0]["pbrMetallicRoughness"]["baseColorTexture"]["index"]]["source"]
    v = j["bufferViews"][j["images"][of]["bufferView"]]
    at = 28 + size + v.get("byteOffset", 0)
    i = Image.open(io.BytesIO(raw[at:at + v["byteLength"]])).convert("RGB")
    i.thumbnail((MOST, MOST), Image.LANCZOS)
    to = io.BytesIO()
    i.save(to, "JPEG", quality=90)
    return to.getvalue()


def for_defilade(of: pathlib.Path) -> None:
    # the players' own people in winter clothes, whom one sees better on the game's snow than their uniforms
    about = json.loads((of / "people.json").read_text())["people"]
    ours = json.loads((TO / "people.json").read_text())
    for who, p in about.items():
        if who.endswith("_civil"):
            ours["people"][who] = {k: p[k] for k in ("scale", "infected", "clips", "lie_tilt", "lie_tilt_lift") if k in p} | {"defilade": True}
            for f in [f"{who}.glb", f"{who}_pack.glb"]:
                (TO / f).write_bytes(smaller((of / f).read_bytes()))
                (TO / (f + ".import")).write_text(KEEP)
    (TO / "people.json").write_text(json.dumps(ours, separators=(",", ":")) + "\n")
    for who, p in json.loads((TO / "people.json").read_text())["people"].items():
        far = of / f"{who}_far.glb"
        if far.exists():
            (TO / far.name).write_bytes(smaller(far.read_bytes()))
            (TO / (far.name + ".import")).write_text(KEEP)
        else:
            print("no simpler body for", who)
        if p.get("infected") and (of / f"{who}.glb").exists():
            (TO / f"{who}_rime.jpg").write_bytes(picture((of / f"{who}.glb").read_bytes()))
            (TO / f"{who}_rime.jpg.import").write_text(KEEP)


def keep_walks(out: dict, was: dict) -> None:
    if "gaits" not in was:
        return
    out["gaits"] = was["gaits"]
    out["movements"] += [m for m in was["movements"] if m not in out["movements"]]
    out["clips"] = was["clips"] | out["clips"]
    for n, p in was["people"].items():
        if n in out["people"] and "gaits" in p:
            out["people"][n]["gaits"] = p["gaits"]


def main() -> None:
    if sys.argv[1] == "--defilade":
        return for_defilade(pathlib.Path(sys.argv[2]))
    of = pathlib.Path(sys.argv[1])
    TO.mkdir(parents=True, exist_ok=True)
    about = json.loads((of / "people.json").read_text())
    held = json.loads((of / "held.json").read_text())
    people = {n: {k: p[k] for k in ("scale", "infected", "clips", "lie_tilt", "lie_tilt_lift") if k in p} for n, p in about["people"].items()}
    clips = {}
    for m in about["movements"]:
        clips.update(json.loads((of / m).with_suffix(".json").read_text())["clips"])
    clips = {n: {k: c[k] for k in ("loop", "metres_a_second") if k in c} for n, c in clips.items()}
    out = {"people": people, "clips": clips, "movements": about["movements"], "held": held["columns"], "torch": held["torch"]["columns"]}
    if (TO / "people.json").exists():  # the walks and staggers of the infected come from a file of their own
        keep_walks(out, json.loads((TO / "people.json").read_text()))
    (TO / "people.json").write_text(json.dumps(out, separators=(",", ":")) + "\n")
    for f in [p["file"] for p in about["people"].values()] + about["movements"] + ["torch.glb", "rifle.glb", "machinegun.glb"]:
        (TO / f).write_bytes(smaller((of / f).read_bytes()))
        (TO / (f + ".import")).write_text(KEEP)
    print(sum(f.stat().st_size for f in TO.iterdir()) // 1000, "KB")


if __name__ == "__main__":
    main()
