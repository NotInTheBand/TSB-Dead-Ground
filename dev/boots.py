"""Cuts a boot that opens into our cars: what vehicles.py read from a file goes in, and comes back with more parts.
"boot", "boot_l", "boot_r": what swings, with its place at the hinge. What one sees behind it is part of the body.
How far each swings stands in vehicles.json under "boot". The cut follows the lines that were painted on the car."""
import numpy as np

# where: is a place (x, y, z) part of the lid. at: planes [axis, value] along which faces are cut, inside `near`.
# hinge: place of the lid. deep: which way the boot goes in, and to where.
HOW = {
    "small_car": {"near": [[-0.75, 0.57, 1.5], [0.75, 1.1, 2.12]], "at": [[0, -0.64], [0, 0.64], [0, -0.41], [0, 0.41], [1, 0.57], [1, 0.8], [2, 1.52]],
                  "parts": {"boot": [lambda x, y, z: (abs(x) < np.where(y > 0.8, 0.64, 0.41)) & (y > 0.57) & (z > 1.52), [0, 0.965, 1.52]]}, "deep": [1, 0.36]},
    "estate": {"near": [[-0.8, 0.6, 1.78], [0.8, 1.47, 2.36]], "at": [[0, -0.66], [0, 0.66], [1, 0.6], [2, 1.81]],
               "parts": {"boot": [lambda x, y, z: (abs(x) < 0.66) & (y > 0.6) & (z > 1.81), [0, 1.43, 1.81]]}, "deep": [2, 1.2]},
    "post_van": {"near": [[-0.8, 0.62, 2.08], [0.8, 1.86, 2.26]], "at": [[0, -0.68], [0, 0], [0, 0.68], [1, 0.62], [1, 1.82]],
                 "parts": {"boot_l": [lambda x, y, z: (x > -0.68) & (x < 0) & (y > 0.62) & (y < 1.82), [-0.68, 0.9, 2.2]],
                           "boot_r": [lambda x, y, z: (x < 0.68) & (x >= 0) & (y > 0.62) & (y < 1.82), [0.68, 0.9, 2.2]]}, "deep": [2, 0.5]},
    # a board that folds down: whole pieces, nothing is cut
    "army_truck": {"near": [[-1.215, 1.17, 3.455], [1.215, 1.82, 3.51]], "at": [], "parts": {"boot": [lambda x, y, z: x < 9, [0, 1.17, 3.49]]}},
    "trailer": {"near": [[-0.63, 0.6, 1.06], [0.63, 1.14, 1.11]], "at": [], "parts": {"boot": [lambda x, y, z: x < 9, [0, 0.6, 1.09]]}},
}
WALL, FLOOR = (62, 58, 53), (92, 84, 73)		# looked for in the car's own picture


def _split(tri, axis, value):
    """Each corner is [x, y, z, nx, ny, nz, u, v]. Cuts every triangle that lies on both sides."""
    d = tri[:, :, axis] - value
    d[abs(d) < 1e-4] = 0
    both = (d.min(1) < 0) & (d.max(1) > 0)
    out = [tri[~both]]
    for t, e in zip(tri[both], d[both]):
        sides = ([], [])
        for i in range(3):
            j = (i + 1) % 3
            if e[i] <= 0:
                sides[0].append(t[i])
            if e[i] >= 0:
                sides[1].append(t[i])
            if e[i] * e[j] < 0:
                p = t[i] + (t[j] - t[i]) * (e[i] / (e[i] - e[j]))
                p[axis] = value
                sides[0].append(p)
                sides[1].append(p)
        for s in sides:
            for k in range(1, len(s) - 1):
                out.append(np.array([[s[0], s[k], s[k + 1]]]))
    return np.concatenate(out)


def _parts(tri):
    flat = tri.reshape(-1, 8).astype(np.float32)
    one, back = np.unique(np.round(flat, 5), axis=0, return_inverse=True)
    n = one[:, 3:6] / np.maximum(np.linalg.norm(one[:, 3:6], axis=1, keepdims=True), 1e-6)
    return one[:, :3], n.astype(np.float32), one[:, 6:].astype(np.float32), back.ravel().astype(np.uint32)


def _patch(picture, colour):
    """A place in the picture that has this colour all around, as near as there is one."""
    a = np.asarray(picture.convert("RGB").resize((256, 256)), float)
    p = np.pad(a, ((2, 2), (2, 2), (0, 0)), "edge")
    far = sum(abs(p[2 + i:258 + i, 2 + j:258 + j] - colour).sum(2) for i in (-2, 0, 2) for j in (-2, 0, 2))
    y, x = np.unravel_index(far.argmin(), far.shape)
    return [(x + 0.5) / 256, (y + 0.5) / 256]


def _longest(rim):
    """Only the edge of the hole itself: the number plate and the handles have edges of their own."""
    on = {}
    for k in rim:
        for p in k:
            on.setdefault(p, []).append(k)
    best, done = [], set()
    for k in rim:
        if k in done:
            continue
        done.add(k)
        some, wait = [], [k]
        while wait:
            one = wait.pop()
            some.append(one)
            for p in one:
                for other in on[p]:
                    if other not in done:
                        done.add(other)
                        wait.append(other)
        if len(some) > 3 and np.linalg.norm(np.ptp([p for x in some for p in x], axis=0)) > 0.9:
            best += some
    return best


def _behind(lid, deep, picture):
    """Walls from the edge of the hole inwards, and what closes them."""
    axis, to = deep
    corners = np.round(lid[:, :, :3], 3)
    count = {}
    for t in corners:
        for i in range(3):
            a, b = tuple(t[i]), tuple(t[(i + 1) % 3])
            if a != b:
                key = (min(a, b), max(a, b))
                count[key] = count.get(key, 0) + 1
    rim = _longest([k for k, n in count.items() if n == 1])
    middle = np.mean([p for k in rim for p in k], 0)
    middle[axis] = to
    wall, floor = _patch(picture, WALL), _patch(picture, FLOOR)
    out = []

    def face(a, b, c, spot):
        n = np.cross(np.subtract(b, a), np.subtract(c, a))
        if np.linalg.norm(n) < 1e-7:
            return
        n = n / np.linalg.norm(n)
        if n @ (np.array([0, middle[1] + 0.3, middle[2] + 0.3]) - np.mean([a, b, c], 0)) < 0:
            n, b, c = -n, c, b
        out.append([[*p, *n, *spot] for p in (a, b, c)])
    for a, b in rim:
        a, b = np.array(a), np.array(b)
        a2, b2 = a.copy(), b.copy()
        a2[axis] = b2[axis] = to
        lies = axis == 2 and abs(a[1] - b[1]) < 0.02 and a[1] < middle[1]		# the floor of one that is open behind
        face(a, b, b2, floor if lies else wall)
        face(a, b2, a2, floor if lies else wall)
        face(a2, b2, middle, floor if axis == 1 else wall)
    return np.array(out)


def cut(name, nodes, picture):
    """The parts of <name>_<state>, with those of the boot."""
    model, state = name.rsplit("_", 1)
    how = HOW.get(model)
    if how is None or state == "burnt" or (state == "damaged" and not how["at"]):
        return nodes
    out = []
    for node in nodes:
        part, at, turn, pos, nor, uv, tri = node
        if part == "snow" and model == "small_car":		# what lies on the lid falls off with it
            t = _split(np.concatenate([pos, nor, np.zeros((len(pos), 2))], 1).astype(float)[tri].reshape(-1, 3, 8), 2, 1.5)
            on = t[:, :, 2].mean(1) > 1.5
            for n, m in (("snow", ~on), ("snow_boot", on)):
                p, k, _, i = _parts(t[m])
                out.append((n, at, turn, p, k, None, i))
            continue
        if part != "body":
            out.append(node)
            continue
        all_ = np.concatenate([pos, nor, uv], 1).astype(float)[tri].reshape(-1, 3, 8)
        low, high = np.array(how["near"], float)
        if how["at"]:
            near = ((all_[:, :, :3].max(1) > low) & (all_[:, :, :3].min(1) < high)).all(1)
        else:
            near = ((all_[:, :, :3].min(1) > low) & (all_[:, :, :3].max(1) < high)).all(1)
        rest, some = [all_[~near]], all_[near]
        for axis, value in how["at"]:
            some = _split(some, axis, value)
        c = some[:, :, :3].mean(1)
        inside = ((c > low) & (c < high)).all(1)
        rest.append(some[~inside])
        some, c = some[inside], c[inside]
        lids = np.zeros(len(some), bool)
        for lid, (where, hinge) in how["parts"].items():
            m = where(*c.T)
            lids |= m
            p, n, u, t = _parts(some[m])
            assert len(t), (name, lid)
            out.append((lid, hinge, None, p - np.array(hinge, np.float32), n, u, t))
        rest.append(some[~lids])
        if "deep" in how:
            rest.append(_behind(some[lids], how["deep"], picture))
        out.append(("body", at, turn, *_parts(np.concatenate(rest))))
    return out
