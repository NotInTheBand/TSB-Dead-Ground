#!/usr/bin/env python3
"""Brings our finished people into the mod: python3 dev/people.py <folder with people.json and the .glb files>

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


def main() -> None:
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
    (TO / "people.json").write_text(json.dumps(out, separators=(",", ":")) + "\n")
    for f in [p["file"] for p in about["people"].values()] + about["movements"] + ["torch.glb", "rifle.glb", "machinegun.glb"]:
        (TO / f).write_bytes(smaller((of / f).read_bytes()))
        (TO / (f + ".import")).write_text(KEEP)
    print(sum(f.stat().st_size for f in TO.iterdir()) // 1000, "KB")


main()
