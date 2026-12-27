"""Vertex OS artwork that isn't a wallpaper or a small icon: the Vertex mark (6.4: the split
chevron, cut like a gem), as the app icon and for the browser, and the boot screen's pictures.
Usage: python3 tools/make_assets.py system_files   (needs numpy, Pillow and the Inter font)
FacetLogo.qml draws the same shape in your accent colours; tests/test_640.py compares them."""
import glob
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

root = sys.argv[1]
# viewBox 64: [points], colour at the start, colour at the end, from (x, y), to (x, y)
MARK = [
    ([(3, 9), (10.5, 9), (30.9, 47.5), (30.9, 59)], "#b9a6ff", "#7c4df0", (5, 9), (30, 58)),            # left, outer face
    ([(10.5, 9), (19, 9), (30.9, 34.5), (30.9, 47.5)], "#8d6af7", "#4d2fb8", (14, 9), (30, 47)),         # left, inner face
    ([(61, 9), (53.5, 9), (33.1, 47.5), (33.1, 59)], "#7fa4ff", "#3f6df0", (59, 9), (34, 58)),           # right, outer
    ([(53.5, 9), (45, 9), (33.1, 34.5), (33.1, 47.5)], "#c3d6ff", "#7ea6ff", (50, 9), (34, 47)),         # right, inner
    ([(32, 5), (25.5, 13.5), (32, 13.5)], "#cfc3ff", "#cfc3ff", (32, 5), (32, 14)),                      # the gem
    ([(32, 5), (38.5, 13.5), (32, 13.5)], "#eaf1ff", "#eaf1ff", (32, 5), (32, 14)),
    ([(25.5, 13.5), (32, 13.5), (32, 26)], "#7f5cf3", "#7f5cf3", (32, 13), (32, 26)),
    ([(38.5, 13.5), (32, 13.5), (32, 26)], "#6f9bff", "#6f9bff", (32, 13), (32, 26)),
]


def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], float)


def mark(size, parts=range(len(MARK)), over=4):
    n = size * over
    yy, xx = np.mgrid[0:n, 0:n] * 64.0 / n
    col, alpha = np.zeros((n, n, 3)), np.zeros((n, n))
    for i in parts:
        pts, a, b, (x0, y0), (x1, y1) = MARK[i]
        m = Image.new("L", (n, n), 0)
        ImageDraw.Draw(m).polygon([(x * n / 64, y * n / 64) for x, y in pts], fill=255)
        m = np.asarray(m) > 0
        d2 = (x1 - x0) ** 2 + (y1 - y0) ** 2
        t = np.clip(((xx - x0) * (x1 - x0) + (yy - y0) * (y1 - y0)) / d2, 0, 1)[..., None]
        col = np.where(m[..., None], rgb(a) * (1 - t) + rgb(b) * t, col)
        alpha[m] = 255
    pre = np.dstack([col * alpha[..., None] / 255, alpha]).reshape(size, over, size, over, 4).mean((1, 3))
    a = pre[..., 3:4]
    return Image.fromarray(np.dstack([np.where(a > 0, pre[..., :3] * 255 / np.maximum(a, 1e-6), 0), a]).clip(0, 255).astype("uint8"), "RGBA")


def svg():
    defs, body = [], []
    for i, (pts, a, b, p, q) in enumerate(MARK):
        fill = a
        if a != b:
            defs.append('<linearGradient id="v%d" gradientUnits="userSpaceOnUse" x1="%g" y1="%g" x2="%g" y2="%g"><stop offset="0" stop-color="%s"/><stop offset="1" stop-color="%s"/></linearGradient>' % (i, *p, *q, a, b))
            fill = "url(#v%d)" % i
        body.append('<polygon points="%s" fill="%s"/>' % (" ".join("%g,%g" % xy for xy in pts), fill))
    return '<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">\n<defs>%s</defs>\n%s\n</svg>\n' % ("".join(defs), "\n".join(body))


for f in ("usr/share/icons/hicolor/scalable/apps/facet.svg", "usr/share/vertex/browser/logo.svg"):
    with open(os.path.join(root, f), "w") as fh:
        fh.write(svg())

# ── the boot screen (sizes for a 1440-line screen; facet.script scales them) ──
ply = f"{root}/usr/share/plymouth/themes/facet"
for old in glob.glob(ply + "/*.png"):
    os.remove(old)
S = 260
mark(S, (0, 1)).save(f"{ply}/left.png", optimize=True)
mark(S, (2, 3)).save(f"{ply}/right.png", optimize=True)
mark(S, (4, 5, 6, 7)).save(f"{ply}/gem.png", optimize=True)
# light passing over the mark, bottom left to top right
whole = np.asarray(mark(S))[..., 3] / 255.0
yy, xx = np.mgrid[0:S, 0:S] / S
FRAMES = 24
for i in range(FRAMES):
    c = -0.35 + 1.7 * i / (FRAMES - 1)
    d = (xx * 0.85 + (1 - yy) * 0.52) - c
    a = whole * np.exp(-(d / 0.085) ** 2) * 0.80
    im = np.dstack([np.full((S, S, 3), 255.0), a * 255]).astype("uint8")
    Image.fromarray(im, "RGBA").quantize(64, method=Image.Quantize.FASTOCTREE).save(f"{ply}/shine-{i}.png", optimize=True)
# soft light behind the mark, violet on the left and blue on the right
W, H = 900, 620
yy, xx = np.mgrid[0:H, 0:W]
r = np.hypot((xx - W / 2) / (W / 2), (yy - H / 2) / (H / 2))
t = np.clip(xx / W * 1.4 - 0.2, 0, 1)[..., None]
noise = np.random.default_rng(1).uniform(-0.5, 0.5, (H, W))
a = np.clip((1 - r).clip(0) ** 2.2 * 62 + noise * (r < 1), 0, 255)
Image.fromarray(np.dstack([rgb("#8b5cf6") * (1 - t) + rgb("#5b8cff") * t, a]).astype("uint8"), "RGBA").save(f"{ply}/glow.png", optimize=True)


def line(name, w, h, strength, core):
    yy, xx = np.mgrid[0:h, 0:w]
    u = xx / (w - 1)
    fade = np.sin(np.pi * u) ** 0.55
    t = u[..., None]
    c = rgb("#8b5cf6") * (1 - t) + rgb("#5b8cff") * t
    v = np.abs(yy - (h - 1) / 2)
    a = np.where(v < core / 2, 1.0, 0.42 * np.exp(-(np.maximum(v - core / 2, 0) / (h * 0.16)) ** 1.3)) * fade * strength
    white = np.where(v < core / 2, 0.45, 0.0)[..., None] * fade[..., None]
    Image.fromarray(np.dstack([c * (1 - white) + 255 * white, a * 255]).clip(0, 255).astype("uint8"), "RGBA").save(f"{ply}/{name}.png", optimize=True)


line("track", 1600, 3, 0.20, 3)          # the whole line, dim
line("line", 1600, 41, 1.0, 3)           # the part that's done, lit


def text(name, s, size, weight, colour, gap):
    f = ImageFont.truetype(next(iter(glob.glob(f"/usr/share/fonts/**/Inter-{weight}.otf", recursive=True))), size)
    w = sum(f.getlength(c) + gap for c in s) - gap
    im = Image.new("RGBA", (int(w) + 8, int(size * 1.5)), tuple(int(v) for v in rgb(colour)) + (0,))
    d, x = ImageDraw.Draw(im), 4.0
    for c in s:
        layer = Image.new("RGBA", im.size, im.getpixel((0, 0)))
        ImageDraw.Draw(layer).text((x, size * 0.2), c, font=f, fill=colour)
        im = Image.alpha_composite(im, layer)
        x += f.getlength(c) + gap
    im.save(f"{ply}/{name}.png", optimize=True)


text("word", "VERTEX", 44, "Light", "#eef2ff", 20)
for name, s in (("off", "Shutting down"), ("restart", "Restarting"), ("update", "Updating, please keep it on")):
    text(name, s, 22, "Regular", "#a3aecb", 0.4)
print("assets ok:", sum(os.path.getsize(f) for f in glob.glob(ply + "/*")) // 1024, "KB for the boot screen")
