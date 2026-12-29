#!/usr/bin/env python3
"""Puts a set of painted faces in everywhere at once: the bar, the sheet, talks, lists, the worn photos and the black eyes.

    python3 dev/faces.py <folder with <who>.png> [--ending _ink] [--page look.jpg]
    python3 dev/faces.py --page look.jpg        only the page to look through what is there

A face is a portrait on a clear ground, any size in 5:6 (300 x 360 is kept). With --ending only files like anatoly_ink.png count.
Where the head and the nearer eye are stands in dead_ground/art/faces/where.json. For a new picture both follow the head, as far as
it lies elsewhere than in the old one. Look at the page: a cross stands on each eye. If one is wrong, put it into where.json by hand.
Whoever isn't in the folder keeps their old face, and the names of those are said, so that no two styles stay side by side unnoticed."""
import argparse
import json
import pathlib
import zlib

import numpy as np
from PIL import Image, ImageDraw

ART = pathlib.Path(__file__).resolve().parent.parent / "dead_ground/art"
KEEP = '[remap]\n\nimporter="keep"\n'
W, H, E = 600, 720, 26


def head(i: Image.Image) -> tuple[float, float]:
    """The middle of the head from the left, and where it begins above."""
    a = np.asarray(i.getchannel("A")) > 100
    if a.all() or not a.any():
        return 150.0, 0.0
    top = int(np.argmax(a.any(1)))
    return float(np.nonzero(a[top + 20:top + 110])[1].mean()), float(top)


def ready(f: pathlib.Path) -> Image.Image:
    i = Image.open(f).convert("RGBA")
    w = min(i.width, round(i.height * 5 / 6))
    h = min(i.height, round(w * 6 / 5))
    return i.crop(((i.width - w) // 2, i.height - h, (i.width - w) // 2 + w, i.height)).resize((300, 360), Image.LANCZOS)


def photo(i: Image.Image, who: str) -> Image.Image:
    """A worn photo out of it: grey, a white edge, a bent corner and scratches. The same one each time."""
    r = np.random.default_rng(zlib.crc32(who.encode()))
    y, x = np.mgrid[0:H, 0:W].astype(float)

    def soft(scale: int) -> np.ndarray:
        g = r.normal(size=(max(3, H // scale), max(3, W // scale)))
        z = np.asarray(Image.fromarray(((g - g.min()) / np.ptp(g) * 255).astype("uint8")).resize((W, H), Image.BICUBIC)).astype(float) / 255
        return z - z.mean()
    b = Image.new("RGBA", i.size, (112, 118, 114, 255))
    b.alpha_composite(i)
    w, h = i.size
    ph = min(h, w * 1.24)
    pw = ph / 1.24
    top = max(0, min(h - ph, head(i)[1] - .05 * ph))
    p = b.crop((round((w - pw) / 2), round(top), round((w + pw) / 2), round(top + ph))).resize((W - 2 * E, H - 2 * E - 4), Image.LANCZOS)
    g = np.asarray(p.convert("L")).astype(float) / 255
    lo, hi = np.percentile(g, 1), np.percentile(g, 99)
    g = .10 + .74 * np.clip((g - lo) / max(hi - lo, .01), 0, 1) ** .92
    page = np.full((H, W), .76) + soft(200) * .05 + soft(8) * .03
    page[E:E + g.shape[0], E:E + g.shape[1]] = g
    inside = np.zeros((H, W))
    inside[E:E + g.shape[0], E:E + g.shape[1]] = 1
    page *= 1 - .13 * (((x - W / 2) / (W / 2)) ** 2 + ((y - H / 2) / (H / 2)) ** 2) * inside
    page += soft(90) * .07 + r.normal(0, .018, (H, W))
    k = r.integers(0, 4)
    d = abs(x - (0, W)[k % 2]) + abs(y - (0, H)[k // 2]) * r.uniform(.7, 1.3) - r.uniform(70, 120)
    page += .22 * np.exp(-(d / 2) ** 2) - .06 * (d < 0)
    for _ in range(5):
        a, x0, y0, long = r.uniform(0, 3.14), r.uniform(0, W), r.uniform(0, H), r.uniform(40, 170)
        t = (x - x0) * np.cos(a) + (y - y0) * np.sin(a)
        n = -(x - x0) * np.sin(a) + (y - y0) * np.cos(a) + t * t * r.uniform(-.0006, .0006)
        page += .16 * np.exp(-(n / 1.1) ** 2) * (abs(t) < long) * r.uniform(.4, 1)
    c = np.clip(page, 0, 1)[..., None] * np.array([1.0, .985, .94])
    edge = np.minimum.reduce([x, W - 1 - x, y, H - 1 - y])
    m = np.clip((edge - 1.5 - soft(24) * 5) / 2 + .5, 0, 1)
    return Image.fromarray((np.concatenate([c, m[..., None]], -1) * 255).clip(0, 255).astype("uint8")).resize((300, 360), Image.LANCZOS)


def save(i: Image.Image, to: pathlib.Path) -> None:
    to.parent.mkdir(parents=True, exist_ok=True)
    i.save(to, optimize=True)
    to.with_name(to.name + ".import").write_text(KEEP)


def look_page(where: dict, to: str) -> None:
    names = [n for n in where if (ART / f"faces/{n}.png").exists()]
    page = Image.new("RGB", (8 * 230, -(-len(names) // 8) * 200), "#59605f")
    d = ImageDraw.Draw(page)
    for k, n in enumerate(names):
        x, y = k % 8 * 230 + 5, k // 8 * 200 + 5
        i = Image.open(ART / f"faces/{n}.png").convert("RGBA").resize((150, 180))
        page.paste(i, (x, y), i)
        c = where[n]["cut"]
        d.rectangle([x + (c[2] - c[4] / 2) / 2, y + c[3] / 2, x + (c[2] + c[4] / 2) / 2, y + (c[3] + c[4]) / 2], outline="#ffd24a")
        ex, ey = (v / 2 for v in where[n]["eye"])
        d.line([x + ex - 6, y + ey, x + ex + 6, y + ey], fill="#ff3030", width=1)
        d.line([x + ex, y + ey - 6, x + ex, y + ey + 6], fill="#ff3030", width=1)
        photo_ = ART / f"photos/{n}_photo.png"
        if photo_.exists():
            i = Image.open(photo_).convert("RGBA").resize((66, 79))
            page.paste(i, (x + 152, y + 96), i)
        d.text((x + 152, y + 4), n, fill="white")
    page.save(to, quality=90)


def main() -> None:
    a = argparse.ArgumentParser()
    a.add_argument("folder", nargs="?")
    a.add_argument("--ending", default="")
    a.add_argument("--page")
    a = a.parse_args()
    file = ART / "faces/where.json"
    where = json.loads(file.read_text())
    if a.folder:
        new = {}
        for f in sorted(pathlib.Path(a.folder).glob(f"*{a.ending}.png")):
            new[f.stem.removesuffix(a.ending)] = f
        strange = [n for n in new if n not in where]
        for n in (n for n in new if n in where):
            i = ready(new[n])
            x, y = head(i)
            old = ART / f"faces/{n}.png"
            if old.exists():
                ox, oy = head(Image.open(old).convert("RGBA"))
                dx, dy = round(x - ox), round(y - oy)
                c, e = where[n]["cut"], where[n]["eye"]
                where[n] = {"cut": [c[0] + dx, c[1] + dy, c[2] + dx, max(0, c[3] + dy), c[4]], "eye": [e[0] + dx, e[1] + dy]}
            save(i, old)
            save(photo(i, n), ART / f"photos/{n}_photo.png")
        file.write_text("{\n" + ",\n".join(f'"{n}": {json.dumps(where[n])}' for n in where) + "\n}\n")
        print(len(new) - len(strange), "faces put in")
        if strange:
            print("not one of ours (a new person needs a line in where.json first):", ", ".join(strange))
        left = [n for n in where if n not in new]
        if left:
            print("still with the old face:", ", ".join(left))
    if a.page:
        look_page(where, a.page)


if __name__ == "__main__":
    main()
