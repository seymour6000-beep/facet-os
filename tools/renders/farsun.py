#!/usr/bin/env python3
"""Draws Aphelion's own background, "Far Sun": a tiny cold sun low over dark water.
Every size is drawn afresh, so nothing is stretched or cut. Needs numpy, scipy, Pillow.
    tools/renders/farsun.py            into system_files/usr/share/wallpapers/AphelionFarSun"""
import json, os, sys
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
SIZES = [(3440, 1440), (5120, 1440), (2560, 1080), (3840, 2160), (2560, 1600), (2048, 1536), (1440, 2560), (2160, 3840)]
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../system_files/usr/share/wallpapers/AphelionFarSun")
c3 = lambda h: np.array([int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)], "f4") ** 2.2


def draw(W, H):
    r = np.random.default_rng(8)
    s = min(H / 1440, W / 2100)                     # how big things are
    y, x = np.mgrid[0:H, 0:W].astype("f4")
    hy, sx = round(H * .555), W * (.72 if W > H else .62)
    im = np.ones((H, W, 3), "f4") * c3("#04060f") * .5
    up, dy, dx = y < hy, np.abs(y - hy) / s, (x - sx) / s
    im += c3("#0f5f8a") * (np.where(up, np.exp(-dy / 210), 0) * (.10 + .75 * np.exp(-(dx / 1150) ** 2)))[..., None]
    im += c3("#7fe0f2") * (np.where(up, np.exp(-dy / 46), 0) * .55 * np.exp(-(dx / 620) ** 2))[..., None]
    d = np.hypot(dx, (y - hy) / s + 58)
    im += c3("#effcff") * (np.where(up, np.exp(-(d / 13) ** 2) * 4 + np.exp(-d / 40) * .75, 0))[..., None]
    im += c3("#1f8fc0") * (np.where(up, np.exp(-d / 240) * .5, 0))[..., None]
    dep = np.clip((y - hy) / (H - hy), 1e-3, 1)     # the water: ripples longer and softer the nearer they are
    noise, rip = r.normal(size=(H, W)).astype("f4"), np.zeros((H, W), "f4")
    for lo, hi, a, b in [(0, .12, 60, .8), (.12, .4, 110, 1.8), (.4, 1.01, 210, 4.5)]:
        z = gaussian_filter(noise, (max(.6, b * s), a * s))
        rip += z / z.std() * np.clip(1 - np.abs((dep - (lo + hi) / 2) / ((hi - lo) * .8)), 0, 1)
    rip = np.clip(rip, 0, None)
    shine = np.exp(-(dx / (60 + dep * 520)) ** 2)
    im += np.where(up, 0, 1)[..., None] * (c3("#9be9f7") * ((.10 + rip) * shine * .75 * np.exp(-dep * 1.1))[..., None]
                                           + c3("#0e5577") * ((.20 + rip * .5) * np.exp(-(dx / 1500) ** 2) * np.exp(-dep * 2.0) * .55)[..., None])
    im += c3("#d8f8ff") * (np.exp(-(dy * s / max(1.2, 1.7 * s)) ** 2) * (.08 + 1.1 * np.exp(-np.abs(dx) / 520)))[..., None]
    for _ in range(int(520 * W * H / 4.95e6)):       # stars, high up
        px, py = int(r.integers(2, W - 3)), int(r.integers(2, H - 3))
        if py < hy - 210 * s:
            im[py:py + 2, px:px + 2] += r.uniform(.03, .42) ** 1.6
    im = np.clip(1 - np.exp(-im * 1.25), 0, 1) ** (1 / 2.2) * 255 + (r.random(im.shape) - .5) * 2.2      # (the noise hides bands)
    return Image.fromarray(np.clip(im, 0, 255).astype("u1"))


if __name__ == "__main__":
    os.makedirs(os.path.join(OUT, "contents/images"), exist_ok=True)
    for w, h in SIZES:
        pic = draw(w, h)
        pic.save(os.path.join(OUT, "contents/images/%dx%d.jpg" % (w, h)), quality=90, subsampling=0, optimize=True)
        if (w, h) == (3840, 2160):
            pic.resize((640, 360), Image.LANCZOS).save(os.path.join(OUT, "contents/screenshot.jpg"), quality=88)
    with open(os.path.join(OUT, "metadata.json"), "w") as f:
        json.dump({"KPlugin": {"Id": "AphelionFarSun", "Name": "Far Sun", "Authors": [{"Name": "Aphelion"}], "License": "CC-BY-SA-4.0"}}, f, indent=2)
