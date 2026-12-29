#!/usr/bin/env python3
"""Alloy 2.0's backgrounds: sheets of satin metal laid over each other on Alloy's slant, one of
them in petrol. Drawn with numpy.   python3 tools/renders/blades.py [light|night] [WxH]
Writes every size and the thumbnail into system_files/usr/share/wallpapers."""
import json
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "system_files/usr/share/wallpapers")
SIZES = [(3440, 1440), (5120, 1440), (2560, 1080), (3840, 2160), (2560, 1600), (2048, 1536), (1440, 2560), (2160, 3840)]
SETS = {"light": ("AlloyBlades", "Blades"), "night": ("AlloyBladesNight", "Blades Night")}
# each sheet: where its edge crosses the middle (part of the width), how it bows, its colour at the edge and further in
SHEETS = {
    "light": [(None, 0, "#dfe9ec", "#b4cdd4"), (.15, .10, "#7cc4d0", "#2b7f90"), (.31, .15, "#f1f5f6", "#b7c8ce"), (.52, .20, "#1d8596", "#08404c"), (.66, .24, "#f2b48c", "#b8623a"), (.75, .26, "#f4f7f8", "#b3c6cd"), (.92, .30, "#8fcdd7", "#3b8a9a")],
    "night": [(None, 0, "#17262d", "#0c1519"), (.15, .10, "#1c6b7a", "#07262e"), (.31, .15, "#2b363c", "#11181c"), (.52, .20, "#1b8497", "#063039"), (.66, .24, "#c9784c", "#53230f"), (.75, .26, "#2f3c43", "#10171b"), (.92, .30, "#1a5f6d", "#06222a")]}


def rgb(h):
    return np.array([int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)], "f4")


def satin(u, v, seed):
    """very fine brushing along v"""
    r = np.random.default_rng(seed).random((512, 64)).astype("f4")
    out = 0
    for fu, fv, a in ((1 / 1.6, 1 / 700, .6), (1 / 5, 1 / 1500, .4)):
        x, y = u * fu, v * fv
        i, j = np.floor(x).astype(int), np.floor(y).astype(int)
        s, t = x - i, y - j
        s, t = s * s * (3 - 2 * s), t * t * (3 - 2 * t)
        g = lambda di, dj: r[(i + di) % 512, (j + dj) % 64]
        out = out + a * ((g(0, 0) * (1 - s) + g(1, 0) * s) * (1 - t) + (g(0, 1) * (1 - s) + g(1, 1) * s) * t)
    return out - .5


def draw(kind, w, h):
    yy, xx = np.mgrid[0:h, 0:w].astype("f4")
    k = min(w / 3440, h / 1440) if w > h else h / 2560
    lean, night = .55, kind == "night"
    im = None
    for n, (at, bow, near, far) in enumerate(SHEETS[kind]):
        near, far = rgb(near), rgb(far)
        if at is None:
            d = xx + yy * .4
            t = np.clip(d / (w * .5), 0, 1)
        else:
            m = (yy - h / 2)
            edge = at * w - m * lean + bow * m * np.abs(m) / h * .55 + bow * h * .1
            d = (xx - edge) / np.sqrt(1 + lean * lean)
            t = 1 - np.exp(-np.clip(d, 0, None) / (430 * k))
        sheet = near + (far - near) * t[..., None]
        light = .5 + .5 * np.cos((yy / h - .12) * 2.3 + n * .5)            # brighter towards the top
        sheet = sheet * (.90 + .13 * light)[..., None]
        sheet += (satin(d / k, (yy + xx * .5) / k, 7 + n) * (.016 if night else .02))[..., None]
        if at is None:
            im = sheet
            continue
        o = np.clip(-d, 0, None) / k                                      # what it throws on the sheet below
        im = im * (1 - (np.exp(-o / 16) * .30 + np.exp(-o / 85) * .30) * (1.25 if night else .8))[..., None]
        lip = np.exp(-((d / k - 2.2) / 1.5) ** 2) * (.42 if night else .8)  # its polished edge
        sheet = sheet + (1 - sheet) * lip[..., None]
        a = np.clip(d + .5, 0, 1)[..., None]
        im = im * (1 - a) + sheet * a
    im = im * 255 + (np.random.default_rng(3).random(im.shape) - .5) * 1.4
    return Image.fromarray(np.clip(im + .5, 0, 255).astype("u1"))


def main():
    kinds = [a for a in sys.argv[1:] if a in SETS] or list(SETS)
    only = [tuple(map(int, a.split("x"))) for a in sys.argv[1:] if a[0].isdigit()]
    for kind in kinds:
        d, name = SETS[kind]
        os.makedirs(os.path.join(OUT, d, "contents/images"), exist_ok=True)
        for w, h in only or SIZES:
            draw(kind, w, h).save(os.path.join(OUT, d, "contents/images/%dx%d.jpg" % (w, h)), quality=92, subsampling=0)
        w, h = (only or SIZES)[0]
        im = Image.open(os.path.join(OUT, d, "contents/images/%dx%d.jpg" % (w, h)))
        cw = h * 16 // 9
        im.crop(((w - cw) // 2, 0, (w + cw) // 2, h)).resize((640, 360), Image.LANCZOS).save(os.path.join(OUT, d, "contents/screenshot.jpg"), quality=90)
        meta = json.load(open(os.path.join(OUT, "AlloyNight/metadata.json")))
        meta["KPlugin"].update(Id=d, Name=name)
        json.dump(meta, open(os.path.join(OUT, d, "metadata.json"), "w"), indent=2)


if __name__ == "__main__":
    main()
