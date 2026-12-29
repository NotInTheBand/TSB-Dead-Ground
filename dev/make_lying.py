#!/usr/bin/env python3
"""What things look like that lie on the ground: python3 dev/make_lying.py [name ...]
Writes dead_ground/art/tools/<thing>_lies.json, the same small plain files as dev/take_tool.py: one colour for each face.
Everything is larger than in life, or nobody would find it from above. Metres, y is up, 0 is the ground."""
import json, math, random, sys
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "dead_ground/art/tools"
TAU = math.tau


class Shape:
    def __init__(self):
        self.points, self.faces, self.move = [], [], lambda p: p

    def poly(self, pts, colour):        # seen from outside, counter-clockwise; Godot wants it the other way round
        n = len(self.points)
        self.points += [self.move(p) for p in pts]
        self.faces += [(n, n + i + 1, n + i, colour) for i in range(1, len(pts) - 1)]

    def at(self, x=0, y=0, z=0, turn=0, roll=0, tip=0):
        """turn round y, tip round x (forward), roll round z; first roll, then tip, then turn."""
        a, b, c = (math.radians(v) for v in (turn, tip, roll))

        def f(p):
            u, v, w = p
            u, v = u * math.cos(c) - v * math.sin(c), u * math.sin(c) + v * math.cos(c)
            v, w = v * math.cos(b) - w * math.sin(b), v * math.sin(b) + w * math.cos(b)
            u, w = u * math.cos(a) + w * math.sin(a), -u * math.sin(a) + w * math.cos(a)
            return u + x, v + y, w + z
        self.move = f
        return self

    def box(self, c, d, colour, top=None, cut=0.0):
        """`cut`: how much smaller the top is on each side."""
        (x, y, z), (w, h, l) = c, [v / 2 for v in d]
        q = [(x + i * (w - (cut if j > 0 else 0)), y + j * h, z + k * (l - (cut if j > 0 else 0))) for j in (-1, 1) for i, k in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        for f, t in (((0, 1, 2, 3), 0), ((7, 6, 5, 4), 1), ((3, 2, 6, 7), 0), ((1, 0, 4, 5), 0), ((2, 1, 5, 6), 0), ((0, 3, 7, 4), 0)):
            self.poly([q[i] for i in f], top if t and top else colour)

    def turned(self, line, n=12, squash=1.0):
        """line: [radius, y, colour of the band up to the next], round the upright axis, from below."""
        ring = lambda r, y: [(r * math.cos(TAU * k / n), y, -r * squash * math.sin(TAU * k / n)) for k in range(n)]
        for (r, y, c), (r2, y2, _) in zip(line, line[1:]):
            a, b = ring(r, y), ring(r2, y2)
            for k in range(n):
                m = (k + 1) % n
                f = [a[k], a[m], b[m], b[k]]
                if r == 0: f = [a[0], b[m], b[k]]
                if r2 == 0: f = [a[k], a[m], b[0]]
                self.poly(f, c)
        if line[0][0] > 0: self.poly(ring(line[0][0], line[0][1])[::-1], line[0][2])
        if line[-1][0] > 0: self.poly(ring(line[-1][0], line[-1][1]), line[-1][2])

    def rod(self, a, b, r, colour, n=6):
        d = [q - p for p, q in zip(a, b)]
        l = math.hypot(*d)
        d = [v / l for v in d]
        s = (0, 1, 0) if abs(d[1]) < .9 else (1, 0, 0)
        u = [d[1] * s[2] - d[2] * s[1], d[2] * s[0] - d[0] * s[2], d[0] * s[1] - d[1] * s[0]]
        k = math.hypot(*u)
        u = [v / k for v in u]
        w = [d[1] * u[2] - d[2] * u[1], d[2] * u[0] - d[0] * u[2], d[0] * u[1] - d[1] * u[0]]
        ring = lambda p: [tuple(p[i] + r * (math.cos(TAU * j / n) * u[i] + math.sin(TAU * j / n) * w[i]) for i in range(3)) for j in range(n)]
        p, q = ring(a), ring(b)
        for j in range(n):
            m = (j + 1) % n
            self.poly([p[j], p[m], q[m], q[j]], colour)
        self.poly(p[::-1], colour)
        self.poly(q, colour)

    def write(self, name):
        tints = sorted({f[3] for f in self.faces})
        seen, places = {}, []
        for p in self.points:
            key = tuple(round(v * 10000) for v in p)
            places.append(seen.setdefault(key, len(seen)))
        out = {"colours": [t.lstrip("#") for t in tints], "points": [v for p in seen for v in p],
               "faces": [v for a, b, c, t in self.faces if len({places[a], places[b], places[c]}) == 3 for v in (places[a], places[b], places[c], tints.index(t))]}
        (OUT / f"{name}_lies.json").write_text(json.dumps(out, separators=(",", ":")) + "\n", "utf-8")
        print(f"{name:14}{len(out['faces']) // 4:5} faces")


BRASS, BRASS2, COPPER = "#a9843f", "#c29a50", "#a5613c"
LINEN, LINEN2 = "#d3cdb8", "#b3ab93"
IRON, IRON2, STEEL = "#33373a", "#23272a", "#81878a"
OLIVE, OLIVE2, STRAP = "#5b6140", "#474c32", "#7d7552"


def dressing(s):
    s.at(0, .085, 0, roll=90)
    s.turned([(.085, -.10, LINEN2), (.085, .10, LINEN2)], 14)
    for r, c in ((.068, LINEN), (.050, LINEN2), (.034, LINEN), (.018, "#8d866f")):
        for y in (-1, 1):
            q = [(r * math.cos(TAU * k / 12), y * (.1 + .0006 * (1 + (.085 - r) * 60)), -r * math.sin(TAU * k / 12)) for k in range(12)]
            s.poly(q if y > 0 else q[::-1], c)
    s.at()
    s.poly([(-.10, .004, .02), (-.10, .012, .24), (.10, .006, .26), (.10, .004, .02)], LINEN)
    s.poly([(-.10, .012, .24), (-.10, .004, .27), (.06, .004, .30), (.10, .006, .26)], LINEN2)


def triage_kit(s):
    s.at(0, 0, 0, tip=-6)
    s.box((0, .11, 0), (.44, .20, .30), OLIVE2, cut=.015)
    s.box((0, .225, -.005), (.46, .05, .33), OLIVE, "#69704b", .01)
    s.box((0, .16, .162), (.45, .13, .02), OLIVE)
    s.box((0, .252, .0), (.17, .008, .12), LINEN)
    for x in (-.14, .14):
        s.box((x, .252, 0), (.035, .008, .335), STRAP); s.box((x, .15, .176), (.035, .19, .010), STRAP); s.box((x, .10, .184), (.05, .035, .010), STEEL)
    s.at()


def white_cloth(s):
    for k in range(4):
        s.at(.004 * k, 0, 0, turn=(3, -2, 2, -1)[k])
        s.box((0, .016 + .024 * k, 0), (.40 - .010 * k, .021, .30 - .008 * k), "#aeb0ac" if k % 2 else "#c3c5c1", "#d9dad6", .006)
    s.at()
    s.box((0, .099, 0), (.012, .003, .27), "#bfc1bd")


def stim(s):
    s.at(0, .045, 0, tip=90)
    o, o2, cap = "#c07428", "#a45f1f", "#8b9092"
    s.turned([(.018, -.19, IRON), (.026, -.165, IRON), (.026, -.13, o2), (.038, -.12, o), (.040, .10, o2), (.034, .11, cap), (.044, .115, cap), (.044, .18, cap), (.036, .19, cap)], 10)
    s.at()
    s.box((0, .084, -.02), (.026, .008, .11), "#dcd5bd")


def tin(s):
    s.turned([(.10, 0, STEEL), (.104, .006, STEEL), (.10, .014, "#6f6c66"), (.10, .045, "#b06a42"), (.101, .13, "#6f6c66"), (.10, .165, "#9a9a95"), (.106, .172, "#9a9a95"), (.104, .180, "#9a9a95"), (.092, .180, "#6f6c66"), (.090, .172, "#8b8b86")], 16)
    s.turned([(.058, .173, "#a4a49e"), (.050, .177, "#a4a49e")], 14)


def bottle(s):
    s.at(0, .062, 0, tip=90)
    g, g2 = "#4c7a55", "#5f9068"
    s.turned([(.052, -.20, g), (.064, -.185, g2), (.064, .04, g2), (.056, .085, g), (.026, .125, g), (.024, .175, g2), (.031, .178, g2), (.031, .195, "#6b4f36"), (.022, .20, "#6b4f36")], 10, .8)
    s.at()
    s.box((0, .1145, .07), (.075, .003, .11), "#cfc7ab")


def torch(s):
    s.at(0, .052, 0, tip=90)
    s.turned([(.034, -.21, IRON2), (.040, -.20, IRON), (.040, -.10, IRON2), (.043, -.095, IRON), (.043, .06, IRON), (.066, .12, IRON2), (.068, .165, STEEL), (.066, .172, "#e8dca6"), (.058, .172, "#f1e7b8"), (.0, .164, "#fff")], 12)
    s.at()
    s.box((0, .100, .015), (.024, .016, .06), STEEL)


def overshoes(s):
    f, f2, f3 = "#6b6a66", "#5a5955", "#3a3936"
    for i, (x, z, turn) in enumerate(((-.115, 0, 6), (.115, .03, -9))):
        s.at(x, 0, z, turn=turn)
        s.box((0, .012, .02), (.155, .024, .40), f3)
        s.box((0, .065, .11), (.15, .085, .22), f, "#7a7974", .035)
        s.box((0, .13, -.085), (.145, .215, .17), f2, f3, .008)
        s.box((0, .243, -.085), (.15, .02, .175), f)
        s.box((0, .2545, -.085), (.105, .003, .125), "#1d1c1b")
    s.at()


def parts(s):
    rng = random.Random(4)
    for k in range(6):
        x = -.085 + k * .034
        s.rod((x, .03 + .022 * (k % 2), -.19 + rng.uniform(-.03, .03)), (x + rng.uniform(-.02, .02), .035 + .025 * (k % 3), .18 + rng.uniform(-.03, .03)), rng.uniform(.013, .020), ("#5e6262", "#4a4744", "#777b7b")[k % 3], 6)
    s.at(.02, .088, .0, tip=90, roll=0)
    s.turned([(.033, -.17, "#54585a"), (.033, .15, "#6d7173"), (.042, .152, "#6d7173"), (.042, .18, "#2a2c2d"), (.024, .181, "#1a1b1c")], 10)
    s.at()
    s.box((-.07, .092, .05), (.09, .014, .10), STEEL, "#92979a")
    s.box((-.07, .101, .05), (.03, .006, .03), IRON)
    for z in (-.06, .07):
        s.at(0, 0, z, turn=9 if z > 0 else -7); s.box((0, .062, 0), (.25, .125, .014), "#8b7f68", None, .06)
    s.at()


def battery(s):
    s.box((0, .13, 0), (.34, .24, .22), IRON2, IRON, .008)
    s.box((0, .255, 0), (.35, .03, .23), IRON, "#40454a", .008)
    for x, c in ((-.115, "#8d8f8c"), (.115, "#8d8f8c")):
        s.at(x, .268, -.05); s.turned([(.026, 0, c), (.022, .035, "#aeb0ab"), (.0, .036, "#aeb0ab")], 8)
    s.at()
    s.rod((-.15, .26, .06), (-.10, .345, .06), .012, "#4a3b2c"); s.rod((-.10, .345, .06), (.10, .345, .06), .016, "#5a4835"); s.rod((.10, .345, .06), (.15, .26, .06), .012, "#4a3b2c")
    s.box((0, .13, .111), (.18, .09, .004), "#6d6a60")


def chemist_key(s):
    m, m2 = "#8a8478", "#6f6a60"
    n = 14
    for k in range(n):
        a, b = TAU * k / n, TAU * (k + 1) / n
        s.rod((.058 * math.cos(a), .022, -.13 + .058 * math.sin(a)), (.058 * math.cos(b), .022, -.13 + .058 * math.sin(b)), .015, m, 5)
    s.rod((0, .022, -.075), (0, .022, .17), .016, m, 6)
    for z, l in ((.095, .06), (.13, .045), (.16, .065)): s.box((l / 2, .022, z), (l, .018, .018), m2)
    b = "#3f5f86"
    s.poly([(-.02, .040, -.19), (-.15, .010, -.30), (-.10, .010, -.34), (.02, .040, -.20)], b)
    s.poly([(.0, .040, -.20), (.10, .010, -.33), (.15, .010, -.28), (.025, .040, -.185)], "#4b6f99")
    s.box((0, .036, -.192), (.05, .024, .03), b)


def _round(s, r, long, tip, n=6, whole=True):
    if not whole:       # stands in a box: only what looks out
        s.turned([(r * .95, long * .5, BRASS2), (r * .95, long, BRASS2), (r * .75, long + tip * .5, COPPER), (0, long + tip, COPPER)], 5)
        return
    s.turned([(r, 0, BRASS), (r, long * .06, "#6f5527"), (r * .97, long * .09, BRASS2), (r * .95, long, BRASS2), (r * .8, long * 1.01, COPPER), (r * .72, long + tip * .5, COPPER), (r * .2, long + tip, COPPER)], n)


def pistol_rounds(s):
    s.box((0, .035, 0), (.25, .07, .17), "#8d7a55", "#4a3f2c", .0)
    for i in range(5):
        for j in range(3):
            s.at(-.092 + i * .046, .040, -.050 + j * .050); _round(s, .020, .055, .034, whole=False)
    s.at(.20, .020, .05, tip=90, turn=50); _round(s, .021, .075, .04)
    s.at(.17, .020, .13, tip=90, turn=130); _round(s, .021, .075, .04)
    s.at()


def rifle_rounds(s):
    s.box((0, .055, 0), (.30, .11, .18), "#5f6347", "#33362a")
    for i in range(6):
        for j in range(3):
            s.at(-.115 + i * .046, .062, -.054 + j * .054); _round(s, .019, .085, .060, whole=False)
    for x, z, t in ((.235, -.03, 20), (.215, .09, 75), (-.23, .06, -30)):
        s.at(x, .019, z, tip=90, turn=t); _round(s, .019, .115, .062)
    s.at()


def belt(s):
    n = 22
    for k in range(n):
        t = k / (n - 1)
        x, y, z = -.33 + .66 * t, .024 + .030 * max(0, math.sin(t * 9)), .10 * math.sin(t * 6.2)
        a = -math.degrees(math.atan2(.10 * 6.2 * math.cos(t * 6.2), .66))
        s.at(x, y, z, turn=a, tip=90); _round_low(s)
        s.at(x, y, z, turn=a)
        s.box((0, .0, -.028), (.032, .034, .022), "#3b3f41", "#565b5d"); s.box((0, .0, .020), (.032, .034, .022), "#3b3f41", "#565b5d")
    s.at()


def _round_low(s):
    s.turned([(.0135, -.075, BRASS2), (.0135, .035, COPPER), (0, .100, COPPER)], 5)


def the_set(s):
    d = "#1f2322"
    s.box((0, .20, 0), (.36, .40, .16), OLIVE2, OLIVE, .008)
    s.box((0, .30, .083), (.32, .15, .012), d); s.box((-.085, .325, .091), (.10, .05, .004), "#d9c98a")
    for x in (.02, .085, .135): s.box((x, .325, .095), (.034, .034, .014), STEEL)
    for z in (.06, .11, .16): s.box((0, z, .083), (.30, .016, .010), OLIVE)
    s.rod((.14, .40, -.03), (.21, .78, -.03), .006, d, 5); s.rod((.14, .40, -.03), (.148, .45, -.03), .013, d, 6)
    s.rod((-.13, .44, .02), (.05, .44, .02), .020, d); s.box((-.14, .425, .02), (.06, .05, .06), d); s.box((.06, .425, .02), (.06, .05, .06), d)


def car_box(s):
    b, b2, t = "#8a6843", "#9d7a50", "#b49a68"
    s.box((0, .22, 0), (.68, .44, .50), b, b2, .004)
    s.box((0, .441, 0), (.68, .004, .010), "#4a3722"); s.box((0, .444, 0), (.685, .006, .085), t)
    for x in (-1, 1): s.box((x * .342, .375, 0), (.006, .14, .085), t)
    s.box((.15, .20, .2515), (.17, .11, .004), "#cfc6ac")


def rubles(s):
    for k in range(5):
        s.at(.006 * (k % 3), 0, .004 * (k % 2), turn=(4, -5, 2, 7, -3)[k])
        s.box((0, .010 + .018 * k, 0), (.30, .017, .15), "#b9b39c", ("#7f8f78", "#8a7f90", "#8f8168")[k % 3])
    s.at(turn=-3)
    s.box((0, .050, 0), (.022, .105, .160), "#8b7f68"); s.box((0, .050, 0), (.310, .105, .018), "#8b7f68")
    s.at()


ALL = {f.__name__: f for f in (dressing, triage_kit, white_cloth, stim, tin, bottle, torch, overshoes, parts, battery, chemist_key, pistol_rounds, rifle_rounds, belt, car_box, rubles)}
ALL["set"] = the_set

if __name__ == "__main__":
    for name in sys.argv[1:] or ALL:
        shape = Shape()
        ALL[name](shape)
        shape.write(name)
