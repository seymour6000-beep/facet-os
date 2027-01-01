#!/usr/bin/env python3
"""Aphelion's boot screen pictures, and its mark for the shell.

The scene is the sign-in screen's own: the Far Sun background, with the line of light on its
horizon. The line lights up from the middle out as the PC starts, and the planet goes round its
star. Curtain.qml draws the same scene after you sign in, so one runs into the other.
Drawn for a 1440-line screen; the script scales.

Run:  python3 tools/make_aphelion_boot.py     (needs Pillow and numpy)
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "system_files", "usr", "share")
PLY = os.path.join(ROOT, "plymouth", "themes", "facet")
SHELL = os.path.join(ROOT, "vertex", "quickshell", "facet")
TOGETHER, FRAMES, SLICES = 15, 80, 24          # the same in facet.script
ORBIT = [(0, (31, 159, 208)), (.55, (127, 227, 245)), (1, (232, 253, 255))]                        # FacetLogo.qml, `colored`
LINE = [(0, (10, 74, 102)), (.1, (26, 90, 122)), (.66, (85, 210, 236)), (1, (233, 251, 254))]      # Theme.lineAt
BANDS = [(44, .030), (30, .045), (19, .07), (11, .13), (6, .30), (2.6, 1.0)]                       # LightLine.qml


def ramp(stops, t):
    for (a, p), (b, q) in zip(stops, stops[1:]):
        if t <= b:
            k = max(0, (t - a) / (b - a))
            return tuple(p[i] + (q[i] - p[i]) * k for i in range(3))
    return stops[-1][1]


def spin(x, y, deg=-32):
    a = math.radians(deg)
    x, y = x - 50, y - 50
    return 50 + x * math.cos(a) - y * math.sin(a), 50 + x * math.sin(a) + y * math.cos(a)


def on_orbit(t):
    return spin(48 + 45 * math.cos(t), 50 + 29 * math.sin(t))


def mark(w, h, k, go=1., up=1., planet=0.):
    """`k` pixels to one unit of FacetLogo.qml's 100; drawn four times as big and made smaller."""
    q = 4
    def at(x, y): return ((x - 50) * k + w / 2) * q, ((y - 50) * k + h / 2) * q
    im = Image.new("RGBA", (w * q, h * q), (127, 227, 245, 0))
    d = ImageDraw.Draw(im)
    def dot(x, y, r, c):
        x, y = at(x, y); r *= k * q
        d.ellipse((x - r, y - r, x + r, y + r), fill=c)
    # the orbit, open around the planet: the same gap wherever it is
    n, step = 1400, 2 * math.pi / 1400
    def far(s):
        run, t = 0., planet
        while run < 11.2:
            t += s * step
            run += math.hypot(45 * math.sin(t), 29 * math.cos(t)) * step
        return t
    a, z = far(1), far(-1) + 2 * math.pi
    for i in range(int(n * go) + 1 if go > 0 else 0):
        t = a + (z - a) * i / n
        x, y = on_orbit(t)
        c = ramp(ORBIT, max(0, min(1, ((x - 26) * 48 + (92 - y) * 84) / (48 ** 2 + 84 ** 2))))
        dot(x, y, 3.25, tuple(round(v) for v in c) + (255,))
    if up > 0:
        top = Image.new("RGBA", im.size, (255, 255, 255, 0))
        d = ImageDraw.Draw(top)
        x, y = on_orbit(planet)
        dot(x, y, 8, (255, 255, 255, 255))
        pts = []
        for (ax, ay), (cx, cy), (bx, by) in (((0, -18), (2, -2), (18, 0)), ((18, 0), (2, 2), (0, 18)), ((0, 18), (-2, 2), (-18, 0)), ((-18, 0), (-2, -2), (0, -18))):
            pts += [at(34 + (1 - s) ** 2 * ax + 2 * s * (1 - s) * cx + s * s * bx, 60 + (1 - s) ** 2 * ay + 2 * s * (1 - s) * cy + s * s * by) for s in (j / 24 for j in range(24))]
        d.polygon(pts, fill=(255, 255, 255, 255))
        top.putalpha(top.getchannel("A").point(lambda v: int(v * up)))
        im.alpha_composite(top)
    return im.resize((w, h), Image.LANCZOS)


def words(name, text, size, colour, w, h, face):
    im = Image.new("RGBA", (w, h), colour + "00")
    ImageDraw.Draw(im).text((w / 2, h / 2), text, font=ImageFont.truetype(os.path.join(ROOT, "fonts", "barlow", "Barlow-%s.ttf" % face), size), fill=colour, anchor="mm")
    im.save(os.path.join(PLY, name), optimize=True)


def main():
    for f in os.listdir(PLY):
        if f.endswith(".png"):
            os.remove(os.path.join(PLY, f))
    back = Image.open(os.path.join(ROOT, "wallpapers", "AphelionFarSun", "contents", "images", "3440x1440.jpg")).convert("RGB").resize((1720, 720), Image.LANCZOS)
    back.save(os.path.join(PLY, "back.png"), optimize=True)
    back.save(os.path.join(SHELL, "boot-back.png"), optimize=True)
    words("word.png", "Aphelion", 60, "#eaf8fb", 400, 84, "Medium")
    for name, text in (("off.png", "Shutting down"), ("restart.png", "Restarting"), ("update.png", "Installing an update. Keep the PC on.")):
        words(name, text, 32, "#a5cbd5", 700, 50, "Medium")
    # the line, from the middle out to the edge of the screen: each slice has its own colour
    y = np.abs(np.arange(60) - 29.5)
    rest = np.ones(60)
    for thick, strong in BANDS:
        rest *= 1 - strong * np.clip(thick / 2 - y + .5, 0, 1)
    for i in range(SLICES):
        far = (i + .5) / SLICES
        k = 1 - far / .38 * .34 if far < .38 else .66 - (far - .38) / .62 * .56
        px = np.zeros((60, 4, 4), "f4")
        px[..., :3] = ramp(LINE, k)
        px[..., 3] = (1 - rest)[:, None] * 255
        Image.fromarray(px.round().astype("u1")).save(os.path.join(PLY, "line-%d.png" % i), optimize=True)
    # the bright spot at its front
    yy, xx = np.mgrid[0:80, 0:240].astype("f4")
    a = np.exp(-((xx - 119.5) / 46) ** 2 - ((yy - 39.5) / 3.2) ** 2) + .38 * np.exp(-((xx - 119.5) / 44) ** 2 - ((yy - 39.5) / 13) ** 2)
    px = np.zeros((80, 240, 4), "f4")
    px[..., :3] = (226, 251, 255)
    px[..., 3] = np.clip(a, 0, 1) * 255
    Image.fromarray(px.round().astype("u1")).save(os.path.join(PLY, "spot.png"), optimize=True)
    # the mark: it draws itself, then the planet goes round, slowest at the far end
    way, turn = [0.], FRAMES - TOGETHER
    for i in range(4000):
        way.append(way[-1] + 1 - .5 * math.cos(way[-1] / 4000 * 2 * math.pi))
    full = next(i for i, v in enumerate(way) if v >= 4000) if way[-1] >= 4000 else None
    while full is None:
        way.append(way[-1] + 1 - .5 * math.cos(way[-1] / 4000 * 2 * math.pi))
        full = len(way) - 1 if way[-1] >= 4000 else None
    for i in range(FRAMES):
        p = min(1, (i + 1) / (TOGETHER + 1))
        planet = way[round(full * (i - TOGETHER) / turn)] / 4000 * 2 * math.pi if i > TOGETHER else 0
        im = mark(320, 280, 2.8, 1 - (1 - min(1, p / .7)) ** 2, max(0, (p - .55) / .45), planet)
        im.save(os.path.join(PLY, "mark-%d.png" % i), optimize=True)
    mark(936, 700, 7).save(os.path.join(SHELL, "mark.png"), optimize=True)


if __name__ == "__main__":
    main()
