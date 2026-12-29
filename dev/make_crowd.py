"""Lines in the streets of the large map along which infected walk (`crowd` in a scene, docs/BODY.md). dev/make_map_2.py calls it.

Each line keeps clear of houses, cars, fences and trees over its whole width. How many walk there comes from `filled` in the
story's land-2.json; what a quarter says about its streets counts more (STREETS). All numbers are guesses, tried by nobody yet."""
import json, math, pathlib

DATA = pathlib.Path(__file__).resolve().parent.parent / "dead_ground" / "data"
FULL = {"full": 26, "many": 15, "some": 7, "few": 2}     # for 100 m of street
STREETS = {"hospital": 0, "theatre": 2, "new_blocks": 7, "works": 20, "park": 4}      # shut in, seated, below the living, by turns
VILLAGE = 6                                              # in villages lost for 0.5 and more
LANES = 0.5                                              # a small way has fewer, so there is always one around
MAIN = 0.5                                               # on the main road of a city, so that a car gets through. The others go into the
YARDS = 12                                               # yards beside it (metres; no line there is shorter) and into the side streets
QUIET = 90                                               # metres around where people hold out or a match begins
SHORT = 24                                               # metres; no line is shorter
RINGS = [("lipki_chapel", (957, 1816), 11.5, 14, 0.35)]    # around the bell (dev/make_city.py, ADDED): id, middle, metres, how many, how long lost
ROOM = 0.4                                               # between the line's edge and whatever stands there
r = lambda v: round(v, 2)


def solid(city, plans):
    """Everything one can't walk through, as (x0, z0, x1, z1)."""
    out = []
    for p in city["plots"]:
        w, h = plans[p["plan"]]["size"]
        if p["turn"] % 2: w, h = h, w
        out.append((p["at"][0] - w / 2, p["at"][1] - h / 2, p["at"][0] + w / 2, p["at"][1] + h / 2))
    for p in city["props"]:
        if p["blocks"] == "none": continue
        w, h = p["size"]
        if p.get("turn"): w = h = math.hypot(w, h)
        out.append((p["at"][0] - w / 2, p["at"][1] - h / 2, p["at"][0] + w / 2, p["at"][1] + h / 2))
    for f in city["fences"]:
        (a, b), (c, d) = f["from"], f["to"]
        out.append((min(a, c), min(b, d), max(a, c), max(b, d)))
    return out


class Net:
    SIDE = 20

    def __init__(s, rects):
        s.at = {}
        for q in rects:
            for i in range(int((q[0] - 8) // s.SIDE), int((q[2] + 8) // s.SIDE) + 1):
                for j in range(int((q[1] - 8) // s.SIDE), int((q[3] + 8) // s.SIDE) + 1): s.at.setdefault((i, j), []).append(q)

    def room(s, x, z):
        """Metres to the next thing, at most 8."""
        return min((math.hypot(max(q[0] - x, 0, x - q[2]), max(q[1] - z, 0, z - q[3])) for q in s.at.get((int(x // s.SIDE), int(z // s.SIDE)), [])), default=8.0)


def beside(points, off):
    """The same line, `off` metres to its side."""
    out = []
    for i, p in enumerate(points):
        n = []
        for a, b in ((i - 1, i), (i, i + 1)):
            if a >= 0 and b < len(points):
                l = math.dist(points[a], points[b]); n.append(((points[a][1] - points[b][1]) / l, (points[b][0] - points[a][0]) / l))
        x, z = sum(v[0] for v in n), sum(v[1] for v in n); l = math.hypot(x, z) or 1
        out.append((p[0] + x / l * off, p[1] + z / l * off))
    return out


def free(points, wide, net, short=SHORT):
    """The parts of a line that are clear, each as points."""
    out, now = [], []
    for i, (a, b) in enumerate(zip(points, points[1:])):
        n = max(1, math.ceil(math.dist(a, b)))
        for k in range(n + (i == len(points) - 2)):
            p = (a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n)
            if net.room(*p) >= wide / 2 + ROOM: now.append((p, k == 0))
            elif now: out.append(now); now = []
    if now: out.append(now)
    lines = [[p for j, (p, corner) in enumerate(run) if corner or j in (0, len(run) - 1)] for run in out]
    return [l for l in lines if length(l) >= short]


def length(points): return sum(math.dist(a, b) for a, b in zip(points, points[1:]))


def crowd(land, cities, quiet):
    """`quiet`: rects (x0, z0, x1, z1) around which nobody walks."""
    plans = json.loads((DATA / "plans.json").read_text(encoding="utf-8"))
    quarters = [(q["id"], (q["rect"][0], q["rect"][2], q["rect"][1], q["rect"][3]), q["lost"], STREETS.get(q["id"], FULL.get(q["filled"].split(",")[0].split(" ")[0], 7))) for c in land["cities"] for q in c["quarters"]]
    quarters += [(v["id"], (v["at"][0] - v["radius"], v["at"][1] - v["radius"], v["at"][0] + v["radius"], v["at"][1] + v["radius"]), v["lost"], VILLAGE) for v in land["villages"] if v["lost"] >= 0.5]
    net = Net([q for c in cities for q in solid(c, plans)] + [(a - QUIET, b - QUIET, c + QUIET, d + QUIET) for a, b, c, d in quiet])
    streets, seen = [], set()
    for c in cities:
        for t in c["streets"]:
            k = (*t["from"], *t["to"])
            if k in seen: continue
            seen.add(k)
            m = [(t["from"][i] + t["to"][i]) / 2 for i in (0, 1)]
            q = next((q for q in quarters if q[0] == t["quarter"]), None) or next((q for q in quarters if q[1][0] <= m[0] <= q[1][2] and q[1][1] <= m[1] <= q[1][3]), None)
            if not q or not q[3]: continue
            last = streets[-1] if streets else None
            if last and last["points"][-1] == t["from"] and last["kind"] == t["kind"] and last["q"] is q: last["points"].append(t["to"])
            else: streets.append({"q": q, "kind": t["kind"], "width": t["width"], "points": [t["from"], t["to"]]})
    out, count, left = [], {}, {}
    for t in streets:
        best, much = [], 0
        for wide in (t["width"] + 2, t["width"], 4, 3):
            for off in (0, 1, -1, 2, -2):
                got = free(beside(t["points"], off), wide, net)
                worth = sum(map(length, got)) * min(wide, 5)
                if worth > much * 1.05: best, much = [(l, wide) for l in got], worth
        for l, wide in best:
            q = t["q"]
            many = round(length(l) / 100 * q[3] * (LANES if t["kind"] == "lane" else 1))
            if t["kind"] == "main":
                full, many = many, math.ceil(many * MAIN)
                left[q[0]] = left.get(q[0], 0) + full - many
            if many < 1: continue
            n = count[q[0]] = count.get(q[0], 0) + 1
            out.append({"id": f"{q[0]}_{n}", "along": [[r(x), r(z)] for x, z in l], "wide": wide, "count": many, "lost": q[2], **({"main": True} if t["kind"] == "main" else {})})
    for q in quarters:
        if left.get(q[0]): out += aside(q, left[q[0]], [e for e in out if e["id"].rsplit("_", 1)[0] == q[0] and "main" not in e], cities, net)
    for e in out: e.pop("main", None)
    for i, (x, z), far, many, lost in RINGS:
        out.append({"id": i, "along": [[r(x + far * math.cos(math.tau * k / 8)), r(z + far * math.sin(math.tau * k / 8))] for k in range(9)], "wide": 3, "count": many, "lost": lost})
    return out


def aside(q, many, streets, cities, net):
    """Whoever would be too many on the main road: by twos and threes into the yards, the rest into the side streets."""
    yards = []
    for c in cities:
        for b in c["blocks"]:
            x0, z0, w, h = b["rect"]
            if not (q[1][0] <= x0 + w / 2 <= q[1][2] and q[1][1] <= z0 + h / 2 <= q[1][3]): continue
            tries = [[(x0 + w * k / 12, z0 + 4), (x0 + w * k / 12, z0 + h - 4)] for k in range(1, 12)] + [[(x0 + 4, z0 + h * k / 12), (x0 + w - 4, z0 + h * k / 12)] for k in range(1, 12)]
            clear = [l for t in tries for l in free(t, 3, net, YARDS)]
            if clear: yards.append(max(clear, key=length))
    out = []
    yards.sort(key=length, reverse=True)
    while many > 0 and len(out) < len(yards):
        l = yards[len(out)]
        n = min(many, max(2, round(length(l) / 100 * q[3])))
        many -= n
        out.append({"id": f"{q[0]}_yard_{len(out) + 1}", "along": [[r(x), r(z)] for x, z in l], "wide": 3, "count": n, "lost": q[2]})
    whole = sum(length(e["along"]) for e in streets)
    for e in sorted(streets, key=lambda e: -length(e["along"])):
        n = min(many, math.ceil(many * length(e["along"]) / whole)) if whole else 0
        whole -= length(e["along"])
        e["count"] += n
        many -= n
    assert many == 0, f"{many} have no place in {q[0]}"
    return out


# Groups on their way over the land (rules/roam.gd): what they are called, z from and to, how many groups, how many in each, how long lost.
ROAMS = [("ostrel", 700, 1750, 2, (3, 6), 0.25), ("front", 1500, 2300, 3, (5, 9), 0.45), ("behind", 2230, 3250, 6, (8, 14), 0.75), ("bottom", 2900, 3800, 4, (12, 18), 0.95)]
SUPPLY = 160                                             # so many more may come once groups are gone. Dead ground gets emptier for good
HOLDS = 0.2                                              # places lost for less hold out: nobody roams there
LIVED_IN = {"lipki", "zarechye", "school"}               # and these, although they are lost for longer (dev/make_tales.py)


def roam(land, size, quiet):
    """`quiet`: rects (x0, z0, x1, z1) nobody comes near."""
    keep = [[r((a + c) / 2), r((b + d) / 2), round(math.hypot(c - a, d - b) / 2 + QUIET / 2)] for a, b, c, d in quiet]
    keep += [[*p["at"], p["radius"] + QUIET // 2] for p in land["main"] + land["optional"] + land["villages"] if (p.get("lost", 1) < HOLDS or p["id"] in LIVED_IN) and "radius" in p]
    return {"supply": SUPPLY, "keep_from": keep,
            "groups": [{"id": f"roam_{n}_{k + 1}", "count": list(many), "lost": lost, "in": [size[0], z0, size[1], z1]} for n, z0, z1, groups, many, lost in ROAMS for k in range(groups)]}
