"""Turns a .glb of a tool or weapon into the small plain file that kit.gd draws: python3 dev/take_tool.py <file.glb> ...

The picture on it becomes one colour for each face, because from above more can't be seen, and because the thing then
wears the same paint as everything else: it goes dark, fades and gets snow like the rest.
Writes dead_ground/art/tools/<name>.json: places in tenths of a millimetre, faces as [a, b, c, colour]."""
import io
import json
import struct
import sys
from pathlib import Path

from PIL import Image

OUT = Path(__file__).resolve().parent.parent / "dead_ground" / "art" / "tools"
KIND = {5126: ("f", 4), 5123: ("H", 2), 5125: ("I", 4)}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}


def read(path):
    raw = path.read_bytes()
    size = struct.unpack("<I", raw[12:16])[0]
    head = json.loads(raw[20:20 + size])
    data = raw[28 + size:]

    def part(view):
        v = head["bufferViews"][view]
        return data[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]

    def rows(n):
        a = head["accessors"][n]
        letter, _ = KIND[a["componentType"]]
        wide = WIDE[a["type"]]
        flat = struct.unpack_from("<%d%s" % (a["count"] * wide, letter), part(a["bufferView"]), a.get("byteOffset", 0))
        return [flat[i:i + wide] for i in range(0, len(flat), wide)]

    p = head["meshes"][0]["primitives"][0]
    picture = Image.open(io.BytesIO(part(head["images"][0]["bufferView"]))).convert("RGB")
    return rows(p["attributes"]["POSITION"]), rows(p["attributes"]["TEXCOORD_0"]), [r[0] for r in rows(p["indices"])], picture


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name in sys.argv[1:]:
        path = Path(name)
        points, spots, index, picture = read(path)
        w, h = picture.size
        places, faces, tints = {}, [], []
        for i in range(0, len(index), 3):
            corner = index[i:i + 3]
            tint = [0, 0, 0]
            shares = [(1 / 3, 1 / 3, 1 / 3), (.6, .2, .2), (.2, .6, .2), (.2, .2, .6)]
            for s in shares:
                u = sum(k * spots[c][0] for k, c in zip(s, corner)) % 1.0
                v = sum(k * spots[c][1] for k, c in zip(s, corner)) % 1.0
                for n, x in enumerate(picture.getpixel((min(int(u * w), w - 1), min(int(v * h), h - 1)))):
                    tint[n] += x / len(shares)
            # corners the other way round: Godot's front is clockwise
            at = [places.setdefault(tuple(round(x * 10000) for x in points[c]), len(places)) for c in (corner[0], corner[2], corner[1])]
            if len(set(at)) == 3:
                faces.append(at)
                tints.append(tint)
        few = Image.new("RGB", (len(tints), 1))
        few.putdata([tuple(round(x) for x in t) for t in tints])
        few = few.quantize(24)
        colours = few.getpalette()[:24 * 3]
        out = {"colours": ["%02x%02x%02x" % tuple(colours[i:i + 3]) for i in range(0, len(colours), 3)],
               "points": [x for p in places for x in p], "faces": [x for f, c in zip(faces, few.tobytes()) for x in (*f, c)]}
        (OUT / (path.stem + ".json")).write_text(json.dumps(out, separators=(",", ":")) + "\n", "utf-8")
        print(path.stem, len(faces), "faces")


main()
