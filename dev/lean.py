"""For the packers: takes the pictures out of models that have a small one beside them (dev/pictures.gd), or players would download both."""
import gzip, hashlib, json, struct


def without_pictures(glb):
    n = struct.unpack("<I", glb[12:16])[0]
    j, body = json.loads(glb[20:20 + n]), glb[28 + n:]
    gone = {i["bufferView"] for i in j.get("images", []) if "bufferView" in i}
    if not gone:
        return glb
    views, new, out = {}, [], bytearray()
    for i, v in enumerate(j["bufferViews"]):
        if i in gone:
            continue
        out += b"\0" * (-len(out) % 4)
        views[i] = len(new)
        at = v.get("byteOffset", 0)
        new.append({**v, "byteOffset": len(out)})
        out += body[at:at + v["byteLength"]]
    for a in j.get("accessors", []):
        if "bufferView" in a:
            a["bufferView"] = views[a["bufferView"]]
        for part in a.get("sparse", {}).values():
            if isinstance(part, dict) and "bufferView" in part:
                part["bufferView"] = views[part["bufferView"]]
    for k in ("images", "textures", "samplers"):
        j.pop(k, None)
    for m in j.get("materials", []):
        for k in ("normalTexture", "occlusionTexture", "emissiveTexture"):
            m.pop(k, None)
        for k in ("baseColorTexture", "metallicRoughnessTexture"):
            m.get("pbrMetallicRoughness", {}).pop(k, None)
    out += b"\0" * (-len(out) % 4)
    j["bufferViews"], j["buffers"] = new, [{"byteLength": len(out)}]
    text = json.dumps(j, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    return struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(out)) + struct.pack("<I4s", len(text), b"JSON") + text + struct.pack("<I4s", len(out), b"BIN\0") + bytes(out)


def lean(files):
    """files: name -> bytes, changed in place. The small pictures get the sign of the model they belong to now."""
    for name in list(files):
        packed = name.endswith(".glb.gz")
        if not packed and not name.endswith(".glb"):
            continue
        stem = name.removesuffix(".gz").removesuffix(".glb")
        small = [n for n in (stem + ".dxt.gz", stem + "_bumps.dxt.gz") if n in files]
        if stem + ".dxt.gz" not in files or stem + ".jpg" in files:      # with a .jpg beside it the small picture is that one's (many)
            continue
        raw = gzip.decompress(files[name]) if packed else files[name]
        thin = without_pictures(raw)
        if thin is raw:         # none in it: the small one belongs to a picture of that name (many.jpg)
            continue
        old, new = (hashlib.sha256(b).digest()[:4] for b in (raw, thin))
        for n in small:
            b = gzip.decompress(files[n])
            if b[4:8] != old:
                raise SystemExit(f"{n} is older than its model: godot --headless --path . --script dev/pictures.gd")
            files[n] = gzip.compress(b[:4] + new + b[8:], 9, mtime=0)
        files[name] = gzip.compress(thin, 9, mtime=0) if packed else thin
