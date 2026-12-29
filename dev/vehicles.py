#!/usr/bin/env python3
"""Makes the vehicles small enough for the mod: python3 dev/vehicles.py <folder with the .glb files> [name ...]
Needs numpy and Pillow. Writes dead_ground/art/vehicles/<name>.glb.gz: the same file, with the picture as a JPEG, numbers
rounded, one mesh for all wheels, and for each part a second mesh "<part>_edge" from which the edge around a thing is
drawn: closed, and without what is small. A boot that opens is cut in by boots.py."""
import gzip, io, json, struct, sys
from pathlib import Path
import numpy as np
from PIL import Image
import boots

FROM = Path(sys.argv[1])
TO = Path(__file__).resolve().parent.parent / "dead_ground/art/vehicles"
KIND = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}
PICTURE = 768


def read(path):
    b = path.read_bytes()
    n = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + n])
    data = b[28 + n:]

    def get(i):
        a = j["accessors"][i]
        v = j["bufferViews"][a["bufferView"]]
        at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(data, KIND[a["componentType"]], a["count"] * WIDE[a["type"]], at).reshape(a["count"], -1)
    nodes = []
    for x in j["nodes"]:
        if "mesh" in x:
            p = j["meshes"][x["mesh"]]["primitives"][0]
            t = p["attributes"]
            nodes.append((x["name"], x.get("translation", [0, 0, 0]), x.get("rotation"), get(t["POSITION"]), get(t["NORMAL"]),
                          get(t["TEXCOORD_0"]) if "TEXCOORD_0" in t else None, get(p["indices"]).ravel()))
    picture = None
    if j.get("images"):
        t = j["materials"][0]["pbrMetallicRoughness"]["baseColorTexture"]["index"]
        v = j["bufferViews"][j["images"][j["textures"][t]["source"]]["bufferView"]]
        picture = Image.open(io.BytesIO(data[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]])).convert("RGB")
    return nodes, picture


def edge(pos, nor, tri, least):
    """One corner for each place, looking the way all faces there look together."""
    key, to = np.unique(np.round(pos / 0.004).astype(int), axis=0, return_inverse=True)
    to = to.ravel()
    t = to[tri].reshape(-1, 3)
    t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]
    group = np.arange(len(key))
    while True:         # what hangs together
        low = group[t].min(1)
        new = group.copy()
        for c in range(3):
            np.minimum.at(new, t[:, c], low)
        new = new[new]
        if (new == group).all():
            break
        group = new
    p = np.zeros((len(key), 3))
    p[to] = pos
    keep = np.zeros(len(key), bool)
    for g in np.unique(group):
        m = group == g
        keep[m] = np.linalg.norm(np.ptp(p[m], axis=0)) >= least
    t = t[keep[t[:, 0]]]
    n = np.zeros((len(key), 3))
    np.add.at(n, to, nor)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6)
    used, back = np.unique(t, return_inverse=True)
    return p[used], n[used], back.reshape(-1, 3).ravel()


def write(path, nodes, picture):
    out = {"asset": {"version": "2.0", "generator": "Dead Ground dev/vehicles.py"}, "scene": 0, "scenes": [{"nodes": []}], "nodes": [], "meshes": [],
           "accessors": [], "bufferViews": [], "materials": [{"name": "own", "doubleSided": True, "pbrMetallicRoughness": {}}]}
    body = bytearray()

    def view(raw):
        while len(body) % 4:
            body.append(0)
        out["bufferViews"].append({"buffer": 0, "byteOffset": len(body), "byteLength": len(raw)})
        body.extend(raw)
        return len(out["bufferViews"]) - 1

    def put(a, what):
        got = {"bufferView": view(a.tobytes()), "componentType": 5126 if a.dtype == np.float32 else 5123, "count": len(a), "type": what}
        if what == "VEC3":
            got["min"], got["max"] = [float(x) for x in a.min(0)], [float(x) for x in a.max(0)]
        out["accessors"].append(got)
        return len(out["accessors"]) - 1

    def mesh(name, pos, nor, uv, tri):
        t = {"POSITION": put((np.round(pos * 1024) / 1024).astype(np.float32), "VEC3"), "NORMAL": put((np.round(nor * 32) / 32).astype(np.float32), "VEC3")}
        if uv is not None:
            t["TEXCOORD_0"] = put((np.round(uv * 2048) / 2048).astype(np.float32), "VEC2")
        out["meshes"].append({"name": name, "primitives": [{"attributes": t, "indices": put(tri.astype(np.uint16), "SCALAR"), "material": 0}]})
        return len(out["meshes"]) - 1

    wheel = None
    for name, at, turn, pos, nor, uv, tri in nodes:
        assert len(pos) < 65536
        if name.startswith("snow"):
            pos = pos + np.array([0, 0.018, 0], np.float32)       # or the roof comes through where it is thin
        if name.startswith("wheel"):
            if name[-1] != "l":
                turn = [0, 1, 0, 0]         # the same one, turned round
            elif name != "wheel_fl":
                turn = None
            if wheel is None:
                left = next(n for n in nodes if n[0].startswith("wheel") and n[0][-1] == "l")
                wheel = (mesh("wheel", *left[3:]), mesh("wheel_edge", *(lambda e: (e[0], e[1], None, e[2]))(edge(left[3], left[4], left[6], 0.2))))
            both = wheel
        else:
            both = (mesh(name, pos, nor, uv, tri),)
            if name not in ("snow", "snow_boot", "room"):        # nobody picks out a whole room
                p, n, t = edge(pos, nor, tri, 0.9 if name == "body" else 0.3)
                both += (mesh(name + "_edge", p, n, None, t),)
        for m, more in zip(both, ("", "_edge")):
            x = {"name": name + more, "mesh": m, "translation": [round(float(v), 4) for v in at]}
            if turn is not None:
                x["rotation"] = [round(float(v), 5) for v in turn]
            out["scenes"][0]["nodes"].append(len(out["nodes"]))
            out["nodes"].append(x)
    if picture is not None:
        f = io.BytesIO()
        picture.resize((PICTURE, PICTURE), Image.LANCZOS).save(f, "JPEG", quality=86, optimize=True)
        out["images"] = [{"mimeType": "image/jpeg", "bufferView": view(f.getvalue())}]
        out["textures"] = [{"source": 0}]
        out["materials"][0]["pbrMetallicRoughness"] = {"baseColorTexture": {"index": 0}}
    out["buffers"] = [{"byteLength": len(body)}]
    j = json.dumps(out, separators=(",", ":")).encode()
    j += b" " * (-len(j) % 4)
    body += b"\0" * (-len(body) % 4)
    all_ = struct.pack("<4sII", b"glTF", 2, 28 + len(j) + len(body)) + struct.pack("<I4s", len(j), b"JSON") + j + struct.pack("<I4s", len(body), b"BIN\0") + bytes(body)
    path.write_bytes(gzip.compress(all_, 9, mtime=0))
    return len(all_)


TO.mkdir(parents=True, exist_ok=True)
total = 0
for f in sorted(FROM.glob("*.glb")):
    if sys.argv[2:] and f.stem not in sys.argv[2:]:
        continue
    nodes, picture = read(f)
    nodes = boots.cut(f.stem, nodes, picture)
    to = TO / (f.name + ".gz")
    big = write(to, nodes, picture)
    total += to.stat().st_size
    size = [np.concatenate([n[3] + np.array(n[1]) for n in nodes if n[0] in ("body", "snow")])]
    print(f"{f.stem:20}{to.stat().st_size / 1e3:7.0f} KB{big / 1e3:7.0f}  {np.round(size[0].min(0), 2)} {np.round(size[0].max(0), 2)}")
print(round(total / 1e6, 2), "MB")
