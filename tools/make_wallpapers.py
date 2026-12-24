#!/usr/bin/env python3
"""Vertex OS 3.7.0 wallpapers.

Draws the whole Vertex wallpaper set at every supported screen size, so each
size is composed for its own shape instead of cropped from another one.

    python3 tools/make_wallpapers.py [OUT_DIR] [--only NAME] [--sizes WxH,...]

Writes OUT_DIR/<Id>/metadata.json, contents/images/<W>x<H>.jpg and
contents/screenshot.jpg (OUT_DIR defaults to system_files/usr/share/wallpapers).
Needs cairocffi, numpy, opencv-python and scipy. Deterministic (fixed seeds).
"""
import json
import math
import os
import sys

import cairocffi as cairo
import cv2
import numpy as np
from scipy.spatial import Delaunay

SIZES = [(3440, 1440), (5120, 1440), (2560, 1080), (3840, 2160), (2560, 1600),
         (2048, 1536), (1440, 2560), (2160, 3840)]

# Vertex palette (Theme.qml "vertex" accent)
NAVY = (0x0b, 0x12, 0x26)
INK = (0x07, 0x0a, 0x16)
BLUE = (0x5b, 0x8c, 0xff)
VIOLET = (0x8b, 0x5c, 0xf6)
LIGHT = (0x8f, 0xb0, 0xff)
LIGHT2 = (0xa4, 0x8d, 0xfb)
MID = (0x6d, 0x95, 0xff)
DEEP = (0x2a, 0x3a, 0x8f)
DEEP2 = (0x2d, 0x1b, 0x6b)
CYAN = (0x38, 0xbd, 0xf8)
PINK = (0xe8, 0x79, 0xc9)

# The Vertex mark, viewBox 64 (FacetLogo.qml): colour, three points
MARK = [
    (LIGHT2, (4, 10), (18, 10), (32, 36)),
    (VIOLET, (4, 10), (32, 36), (32, 58)),
    (LIGHT, (60, 10), (46, 10), (32, 36)),
    (BLUE, (60, 10), (32, 36), (32, 58)),
    (MID, (23, 10), (41, 10), (32, 26)),
]

WALLPAPERS = [
    ("VertexPrism", "Vertex Prism"),
    ("VertexLattice", "Vertex Lattice"),
    ("VertexShards", "Crystal Shards"),
    ("VertexShore", "Northern Shore"),
    ("VertexGlow", "Vertex Glow"),
    ("VertexHorizon", "Vertex Horizon"),
    ("VertexConstellation", "Vertex Constellation"),
    ("VertexNeon", "Vertex Neon"),
    ("VertexPeaks", "Violet Peaks"),
    ("VertexWaves", "Silk Waves"),
    ("VertexDunes", "Moonlit Dunes"),
    ("VertexEclipse", "Eclipse"),
    ("VertexHalo", "Halo"),                # 5.0
    ("VertexHaloRise", "Halo Rise"),
]


def c(rgb, a=1.0):
    return (rgb[0] / 255, rgb[1] / 255, rgb[2] / 255, a)


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def surface(W, H):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H)
    return s, cairo.Context(s)


def to_bgr(s):
    W, H = s.get_width(), s.get_height()
    a = np.frombuffer(s.get_data(), np.uint8).reshape(H, s.get_stride() // 4, 4)[:, :W, :3]
    return np.ascontiguousarray(a)


def glow(img, k, strength):
    """Add a soft bloom: blur at quarter size, add back."""
    H, W = img.shape[:2]
    small = cv2.resize(img, (max(1, W // 4), max(1, H // 4)), interpolation=cv2.INTER_AREA)
    r = max(3, int(k / 4) | 1)
    small = cv2.GaussianBlur(small, (0, 0), r / 2.5)
    big = cv2.resize(small, (W, H), interpolation=cv2.INTER_LINEAR)
    return cv2.addWeighted(img, 1.0, big, strength, 0)


def soft(img, sigma):
    """Wide gaussian blur done at quarter size."""
    H, W = img.shape[:2]
    small = cv2.resize(img, (max(1, W // 4), max(1, H // 4)), interpolation=cv2.INTER_AREA)
    small = cv2.GaussianBlur(small, (0, 0), max(0.5, sigma / 4))
    return cv2.resize(small, (W, H), interpolation=cv2.INTER_LINEAR)


def grain(img, seed, amt=2):
    """Fine noise so gradients never band (and JPEG keeps them smooth)."""
    rng = np.random.default_rng(seed)
    n = rng.integers(-amt, amt + 1, size=img.shape[:2], dtype=np.int16)
    out = img.astype(np.int16) + n[:, :, None]
    return np.clip(out, 0, 255).astype(np.uint8)


def vignette(img, strength=0.45):
    H, W = img.shape[:2]
    y, x = np.ogrid[0:H, 0:W]
    d = np.sqrt(((x - W / 2) / (W / 2)) ** 2 + ((y - H / 2) / (H / 2)) ** 2) / math.sqrt(2)
    m = (1 - strength * np.clip(d, 0, 1) ** 1.8).astype(np.float32)
    return (img.astype(np.float32) * m[:, :, None]).astype(np.uint8)


def base_gradient(ctx, W, H, top, bottom):
    g = cairo.LinearGradient(0, 0, 0, H)
    g.add_color_stop_rgba(0, *c(top))
    g.add_color_stop_rgba(1, *c(bottom))
    ctx.set_source(g)
    ctx.paint()


def radial(ctx, x, y, r, rgb, a):
    g = cairo.RadialGradient(x, y, 0, x, y, r)
    g.add_color_stop_rgba(0, *c(rgb, a))
    g.add_color_stop_rgba(1, *c(rgb, 0))
    ctx.set_source(g)
    ctx.arc(x, y, r, 0, 2 * math.pi)
    ctx.fill()


def stars(ctx, W, H, seed, count, ymax=1.0, a=0.6):
    rng = np.random.default_rng(seed)
    u = min(W, H) / 1440
    for _ in range(count):
        x, y = rng.uniform(0, W), rng.uniform(0, H * ymax) ** 1.0
        y = (rng.uniform(0, 1) ** 1.6) * H * ymax
        r = rng.choice([0.6, 0.8, 1.0, 1.3, 1.8], p=[0.4, 0.3, 0.17, 0.09, 0.04]) * u
        ctx.set_source_rgba(1, 1, 1, rng.uniform(0.15, a) * (1 - y / (H * ymax + 1)) ** 0.5)
        ctx.arc(x, y, r, 0, 2 * math.pi)
        ctx.fill()


def mark_path(ctx, pts, x, y, s):
    ctx.move_to(x + (pts[0][0] - 32) * s, y + (pts[0][1] - 34) * s)
    for p in pts[1:]:
        ctx.line_to(x + (p[0] - 32) * s, y + (p[1] - 34) * s)
    ctx.close_path()


def focus_point(W, H):
    """Where the hero element sits: right of centre on wide screens (desktop
    icons live top-left), centred on tall ones."""
    ar = W / H
    if ar > 2.0:
        return W * 0.66, H * 0.5
    if ar > 1.3:
        return W * 0.62, H * 0.47
    return W * 0.5, H * 0.42


# ---------------------------------------------------------------- 1. Prism
def draw_prism(W, H):
    s, ctx = surface(W, H)
    base_gradient(ctx, W, H, (0x0d, 0x14, 0x2c), INK)
    u = min(W, H)
    fx, fy = focus_point(W, H)
    radial(ctx, fx, fy, u * 0.9, DEEP, 0.55)
    radial(ctx, fx + u * 0.25, fy - u * 0.1, u * 0.6, DEEP2, 0.5)
    stars(ctx, W, H, 11, int(W * H / 9000), a=0.45)

    sc = u * (0.0105 if W >= H else 0.0085)  # mark ~ half the short side
    # incoming beam from the top left onto the floating facet
    tip_x, tip_y = fx, fy + (18 - 34) * sc
    g = cairo.LinearGradient(0, 0, tip_x, tip_y)
    g.add_color_stop_rgba(0, 1, 1, 1, 0.0)
    g.add_color_stop_rgba(1, 1, 1, 1, 0.16)
    ctx.set_source(g)
    ctx.move_to(-W * 0.05, -H * 0.05 - u * 0.02)
    ctx.line_to(-W * 0.05, -H * 0.05 + u * 0.06)
    ctx.line_to(tip_x, tip_y + u * 0.004)
    ctx.line_to(tip_x, tip_y - u * 0.004)
    ctx.close_path()
    ctx.fill()
    # refracted fan to the lower right
    spectrum = [CYAN, BLUE, MID, VIOLET, LIGHT2, PINK]
    ox, oy = fx + 8 * sc, fy - 8 * sc
    for i, col in enumerate(spectrum):
        a0 = math.radians(14 + i * 4.2)
        a1 = a0 + math.radians(4.4)
        L = max(W, H) * 1.2
        g = cairo.LinearGradient(ox, oy, ox + L * math.cos(a0), oy + L * math.sin(a0))
        g.add_color_stop_rgba(0, *c(col, 0.30))
        g.add_color_stop_rgba(0.5, *c(col, 0.08))
        g.add_color_stop_rgba(1, *c(col, 0.0))
        ctx.set_source(g)
        ctx.move_to(ox, oy)
        ctx.line_to(ox + L * math.cos(a0), oy + L * math.sin(a0))
        ctx.line_to(ox + L * math.cos(a1), oy + L * math.sin(a1))
        ctx.close_path()
        ctx.fill()
    img = to_bgr(s).copy()

    # the mark as glass: soft-filled facets, lit edges
    s2, m = surface(W, H)
    for col, *pts in MARK:
        g = cairo.LinearGradient(fx - 30 * sc, fy - 30 * sc, fx + 30 * sc, fy + 30 * sc)
        g.add_color_stop_rgba(0, *c(mix(col, (255, 255, 255), 0.25), 0.92))
        g.add_color_stop_rgba(1, *c(mix(col, NAVY, 0.35), 0.85))
        m.set_source(g)
        mark_path(m, pts, fx, fy, sc)
        m.fill()
    m.set_line_join(cairo.LINE_JOIN_ROUND)
    for col, *pts in MARK:
        mark_path(m, pts, fx, fy, sc)
        m.set_source_rgba(1, 1, 1, 0.35)
        m.set_line_width(max(1.0, u / 900))
        m.stroke()
    mimg = to_bgr(s2)
    mask = np.frombuffer(s2.get_data(), np.uint8).reshape(H, s2.get_stride() // 4, 4)[:, :W, 3]
    halo = soft(mimg, u * 0.09)
    img = cv2.addWeighted(img, 1.0, halo, 0.9, 0)
    a = (mask.astype(np.float32) / 255)[:, :, None]
    img = (img * (1 - a) + mimg.astype(np.float32)).clip(0, 255).astype(np.uint8)  # premultiplied
    img = glow(img, u * 0.02, 0.25)
    return vignette(img, 0.35)


# ---------------------------------------------------------------- 2. Lattice
def draw_lattice(W, H):
    s, ctx = surface(W, H)
    base_gradient(ctx, W, H, (0x0c, 0x12, 0x28), INK)
    u = min(W, H)
    fx, fy = focus_point(W, H)
    radial(ctx, fx, fy, u * 1.0, DEEP, 0.45)
    cell = u / 15.0
    sc = cell / 64 * 0.72
    rng = np.random.default_rng(5)
    rows = int(H / (cell * 0.95)) + 2
    cols = int(W / cell) + 2
    for r in range(-1, rows):
        for q in range(-1, cols):
            x = q * cell + (cell / 2 if r % 2 else 0)
            y = r * cell * 0.95
            d = math.hypot((x - fx) / u, (y - fy) / u)
            t = math.exp(-(d / 0.55) ** 2)
            wave = 0.5 + 0.5 * math.sin(x / u * 3.1 + y / u * 2.3)
            base_a = 0.035 + 0.20 * t * (0.6 + 0.4 * wave)
            lit = rng.random() < 0.035 * (0.3 + t)
            for col, *pts in MARK:
                ctx.set_source_rgba(*c(col, min(0.95, base_a * (4.0 if lit else 1.0))))
                mark_path(ctx, pts, x, y, sc)
                ctx.fill()
    # one big, quiet mark at the focus
    for col, *pts in MARK:
        ctx.set_source_rgba(*c(col, 0.10))
        mark_path(ctx, pts, fx, fy, u * 0.0095)
        ctx.fill()
    img = to_bgr(s).copy()
    img = glow(img, u * 0.03, 0.55)
    return vignette(img, 0.45)


# ---------------------------------------------------------------- 3. Shards
def draw_shards(W, H):
    s, ctx = surface(W, H)
    u = min(W, H)
    rng = np.random.default_rng(21)
    step = u / 7.5
    pts = []
    ny, nx = int(H / step) + 3, int(W / step) + 3
    for j in range(-1, ny):
        for i in range(-1, nx):
            pts.append((i * step + rng.uniform(-0.42, 0.42) * step + (step / 2 if j % 2 else 0),
                        j * step + rng.uniform(-0.42, 0.42) * step))
    pts = np.array(pts)
    tri = Delaunay(pts)
    fx, fy = focus_point(W, H)
    # light comes along a diagonal band from top right
    for simp in tri.simplices:
        p = pts[simp]
        cx, cy = p[:, 0].mean(), p[:, 1].mean()
        gx = cx / W
        colr = mix(DEEP, DEEP2, gx * 0.9 + rng.uniform(-0.1, 0.1))
        band = (cx - fx) * 0.55 + (cy - fy) * -0.85
        light = math.exp(-(band / (u * 0.35)) ** 2)
        shade = 0.30 + 0.55 * light + rng.uniform(-0.08, 0.10)
        shade *= 1 - 0.45 * (cy / H)
        # facet normal fake: brighter for triangles "facing" the light
        v1, v2 = p[1] - p[0], p[2] - p[0]
        tilt = (v1[0] * v2[1] - v1[1] * v2[0])
        tilt = (math.atan2(v1[1] + v2[1], v1[0] + v2[0]) / math.pi)
        shade *= 0.85 + 0.25 * tilt
        col = mix(INK, mix(colr, LIGHT if gx < 0.5 else LIGHT2, light * 0.45), max(0.0, min(1.0, shade)))
        ctx.set_source_rgba(*c(col))
        ctx.move_to(*p[0])
        ctx.line_to(*p[1])
        ctx.line_to(*p[2])
        ctx.close_path()
        ctx.fill_preserve()
        ctx.set_source_rgba(1, 1, 1, 0.025 + 0.09 * light)
        ctx.set_line_width(max(1.0, u / 1200))
        ctx.stroke()
    img = to_bgr(s).copy()
    img = glow(img, u * 0.05, 0.35)
    return vignette(img, 0.5)


# ---------------------------------------------------------------- 4. Shore
def ridge(rng, W, y0, amp, n):
    xs = np.linspace(-W * 0.05, W * 1.05, n)
    ys = y0 + np.cumsum(rng.normal(0, amp, n))
    ys = ys - (ys.mean() - y0)
    return list(zip(xs, ys))


def draw_shore(W, H):
    s, ctx = surface(W, H)
    u = min(W, H)
    hz = H * (0.70 if W / H > 1.3 else 0.64)  # horizon / waterline
    g = cairo.LinearGradient(0, 0, 0, hz)
    g.add_color_stop_rgba(0, *c((0x06, 0x09, 0x18)))
    g.add_color_stop_rgba(0.6, *c((0x10, 0x18, 0x3a)))
    g.add_color_stop_rgba(1, *c((0x24, 0x22, 0x5a)))
    ctx.set_source(g)
    ctx.paint()
    stars(ctx, W, H, 31, int(W * H / 5000), ymax=0.7, a=0.8)
    sky = to_bgr(s).copy()

    # aurora: curtains drawn as many thin vertical strokes along a wavy path
    s2, a = surface(W, H)
    rng = np.random.default_rng(8)
    for band, (col, yb, amp, ph) in enumerate([(CYAN, 0.30, 0.07, 0.0), (BLUE, 0.24, 0.06, 1.7), (VIOLET, 0.19, 0.05, 3.1)]):
        n = int(W / 3)
        for k in range(n):
            x = k / n * W * 1.1 - W * 0.05
            y = H * yb + amp * H * math.sin(x / W * 5.0 + ph) + amp * 0.5 * H * math.sin(x / W * 13 + ph * 2)
            h = H * (0.10 + 0.07 * (0.5 + 0.5 * math.sin(x / W * 9 + ph)))
            al = 0.24 * (0.4 + 0.6 * (0.5 + 0.5 * math.sin(x / W * 21 + ph * 3))) * (0.6 + 0.4 * rng.random())
            gg = cairo.LinearGradient(0, y - h, 0, y + h * 0.15)
            gg.add_color_stop_rgba(0, *c(col, 0))
            gg.add_color_stop_rgba(0.75, *c(col, al))
            gg.add_color_stop_rgba(1, *c(mix(col, (255, 255, 255), 0.3), 0))
            a.set_source(gg)
            a.rectangle(x, y - h, W / n * 1.6, h * 1.15)
            a.fill()
    aur = soft(to_bgr(s2), u * 0.006)
    sky = cv2.add(sky, aur)
    sky = cv2.add(sky, soft(aur, u * 0.08))

    # land: three layered ridges plus a headland with a lighthouse on the right
    s3, l = surface(W, H)
    l.set_source_rgba(0, 0, 0, 0)
    l.paint()
    layers = [
        (hz - u * 0.075, u * 0.010, mix((0x16, 0x1a, 0x3c), VIOLET, 0.12)),
        (hz - u * 0.04, u * 0.008, (0x10, 0x12, 0x2c)),
        (hz - u * 0.012, u * 0.004, (0x0a, 0x0c, 0x1e)),
    ]
    for i, (y0, amp, col) in enumerate(layers):
        r = np.random.default_rng(40 + i)
        pts = ridge(r, W, y0, amp, 60)
        l.move_to(-10, hz + 2)
        for x, y in pts:
            l.line_to(x, min(y, hz))
        l.line_to(W + 10, hz + 2)
        l.close_path()
        l.set_source_rgba(*c(col))
        l.fill()
    # headland
    hx = W * (0.80 if W / H > 1.3 else 0.72)
    l.move_to(hx - u * 0.30, hz + 1)
    l.curve_to(hx - u * 0.15, hz - u * 0.02, hx - u * 0.05, hz - u * 0.11, hx + u * 0.05, hz - u * 0.11)
    l.curve_to(hx + u * 0.10, hz - u * 0.11, hx + u * 0.12, hz - u * 0.05, hx + u * 0.13, hz - u * 0.03)
    l.curve_to(hx + u * 0.15, hz - u * 0.01, hx + u * 0.20, hz - u * 0.005, hx + u * 0.26, hz + 1)
    l.close_path()
    l.set_source_rgba(*c((0x07, 0x08, 0x16)))
    l.fill()
    # lighthouse
    lx, ly = hx + u * 0.03, hz - u * 0.11
    tw, th = u * 0.012, u * 0.075
    l.move_to(lx - tw, ly)
    l.line_to(lx - tw * 0.65, ly - th)
    l.line_to(lx + tw * 0.65, ly - th)
    l.line_to(lx + tw, ly)
    l.close_path()
    l.set_source_rgba(*c((0x0b, 0x0d, 0x20)))
    l.fill()
    l.rectangle(lx - tw * 0.85, ly - th - u * 0.014, tw * 1.7, u * 0.014)
    l.set_source_rgba(*c((0x0b, 0x0d, 0x20)))
    l.fill()
    lamp = (lx, ly - th - u * 0.007)
    land = to_bgr(s3)
    lmask = np.frombuffer(s3.get_data(), np.uint8).reshape(H, s3.get_stride() // 4, 4)[:, :W, 3]

    img = sky.copy()
    af = (lmask.astype(np.float32) / 255)[:, :, None]
    img = (img * (1 - af) + land.astype(np.float32)).clip(0, 255).astype(np.uint8)

    # water: mirrored sky, darkened, rippled
    hzi = int(hz)
    depth = H - hzi
    src = img[max(0, hzi - depth):hzi][::-1]
    if src.shape[0] < depth:
        src = np.vstack([src, np.repeat(src[-1:], depth - src.shape[0], 0)])
    ys = np.arange(depth, dtype=np.float32)
    xs = np.arange(W, dtype=np.float32)
    mx, my = np.meshgrid(xs, ys)
    wob = (np.sin(my / (u * 0.004 + my * 0.02) * 1.0) * (2 + my * 0.03)).astype(np.float32)
    refl = cv2.remap(np.ascontiguousarray(src), mx + wob, my, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT)
    refl = cv2.GaussianBlur(refl, (0, 0), max(1.0, u / 700))
    fade = (0.55 * (1 - ys / depth) ** 0.7 + 0.12).astype(np.float32)[:, None, None]
    water = (refl.astype(np.float32) * fade + np.array(INK[::-1], np.float32) * (1 - fade)).astype(np.uint8)
    img[hzi:] = water

    # lighthouse lamp + its glow and reflection streak
    s4, g4 = surface(W, H)
    radial(g4, lamp[0], lamp[1], u * 0.05, (0xff, 0xe0, 0xa0), 0.55)
    radial(g4, lamp[0], lamp[1], u * 0.006, (0xff, 0xf4, 0xd6), 1.0)
    # broken reflection on the water: short ripples that spread and fade
    rr = np.random.default_rng(77)
    y = hz + u * 0.004
    while y < H:
        t = (y - hz) / (H - hz)
        w = u * (0.006 + 0.03 * t) * rr.uniform(0.5, 1.3)
        g4.set_source_rgba(1, 0.86, 0.58, 0.32 * (1 - t) ** 1.6)
        g4.rectangle(lamp[0] - w / 2 + rr.normal(0, u * 0.004), y, w, max(1.0, u * 0.0022))
        g4.fill()
        y += u * (0.005 + 0.012 * t) * rr.uniform(0.7, 1.4)
    lamp_layer = to_bgr(s4)
    lamp_layer = cv2.GaussianBlur(lamp_layer, (0, 0), max(0.8, u / 1000))
    img = cv2.add(img, lamp_layer)
    img = glow(img, u * 0.02, 0.15)
    return vignette(img, 0.35)


# ---------------------------------------------------------------- 5. Glow
def draw_glow(W, H):
    s, ctx = surface(W, H)
    ctx.set_source_rgba(*c(NAVY))
    ctx.paint()
    u = min(W, H)
    blobs = [((0.18, 0.22), 0.95, BLUE, 0.55), ((0.78, 0.18), 0.85, VIOLET, 0.55),
             ((0.55, 0.85), 0.80, CYAN, 0.28), ((0.92, 0.75), 0.6, PINK, 0.25),
             ((0.40, 0.50), 0.7, DEEP, 0.6)]
    for (x, y), r, col, a in blobs:
        radial(ctx, x * W, y * H, r * u * (1.4 if W / H > 2 else 1.1), col, a)
    img = to_bgr(s).copy()
    img = soft(img, u * 0.05)
    return vignette(img, 0.5)


# ---------------------------------------------------------------- 6. Horizon (branded)
def draw_horizon(W, H):
    s, ctx = surface(W, H)
    u = min(W, H)
    hz = H * 0.62
    g = cairo.LinearGradient(0, 0, 0, H)
    g.add_color_stop_rgba(0, *c(INK))
    g.add_color_stop_rgba(0.62, *c((0x1a, 0x1c, 0x4a)))
    g.add_color_stop_rgba(1, *c(INK))
    ctx.set_source(g)
    ctx.paint()
    stars(ctx, W, H, 61, int(W * H / 7000), ymax=0.6, a=0.6)
    # a perspective grid floor in accent blue
    vx = W / 2
    ctx.set_line_width(max(1.0, u / 1100))
    for i in range(-40, 41):
        x = vx + i * u * 0.09
        gg = cairo.LinearGradient(0, hz, 0, H)
        gg.add_color_stop_rgba(0, *c(BLUE, 0.0))
        gg.add_color_stop_rgba(1, *c(BLUE, 0.35))
        ctx.set_source(gg)
        ctx.move_to(vx + i * u * 0.004, hz)
        ctx.line_to(x * 1.0 + (x - vx) * 3, H * 1.2)
        ctx.stroke()
    for k in range(1, 26):
        t = (k / 26) ** 2.2
        y = hz + (H - hz) * t * 1.05
        ctx.set_source_rgba(*c(VIOLET, 0.05 + 0.3 * t))
        ctx.move_to(0, y)
        ctx.line_to(W, y)
        ctx.stroke()
    # horizon glow line
    radial(ctx, W / 2, hz, u * 0.9, VIOLET, 0.35)
    ctx.set_source_rgba(*c(LIGHT, 0.7))
    ctx.set_line_width(max(1.5, u / 600))
    ctx.move_to(0, hz)
    ctx.line_to(W, hz)
    ctx.stroke()
    # the Vertex mark rising over the horizon, like a sun
    sc = u * 0.0075
    my = hz - 20 * sc
    ctx.save()
    ctx.rectangle(0, 0, W, hz)
    ctx.clip()
    for col, *pts in MARK:
        gg = cairo.LinearGradient(0, my - 30 * sc, 0, hz)
        gg.add_color_stop_rgba(0, *c(mix(col, (255, 255, 255), 0.2), 0.95))
        gg.add_color_stop_rgba(1, *c(col, 0.75))
        ctx.set_source(gg)
        mark_path(ctx, pts, W / 2, my, sc)
        ctx.fill()
    ctx.restore()
    img = to_bgr(s).copy()
    # reflection of the mark on the floor
    hzi = int(hz)
    depth = min(H - hzi, hzi)
    refl = img[hzi - depth:hzi][::-1].astype(np.float32)
    fade = (0.28 * (1 - np.arange(depth) / depth) ** 2).astype(np.float32)[:, None, None]
    img[hzi:hzi + depth] = np.clip(img[hzi:hzi + depth] + refl * fade, 0, 255).astype(np.uint8)
    img = glow(img, u * 0.04, 0.6)
    return vignette(img, 0.4)


# ---------------------------------------------------------------- 7. Constellation (branded)
def nebula(W, H, seed, cols, strength=1.0):
    """Cloudy nebula: many soft blobs, blurred wide."""
    s, ctx = surface(W, H)
    ctx.set_source_rgba(0, 0, 0, 1)
    ctx.paint()
    rng = np.random.default_rng(seed)
    u = min(W, H)
    for _ in range(420):
        x = rng.normal(0.5, 0.30) * W
        y = rng.normal(0.45, 0.25) * H
        col = cols[rng.integers(len(cols))]
        radial(ctx, x, y, rng.uniform(0.08, 0.35) * u, col, rng.uniform(0.02, 0.07) * strength)
    img = to_bgr(s).copy()
    return soft(img, u * 0.07)


def draw_constellation(W, H):
    u = min(W, H)
    img = nebula(W, H, 101, [BLUE, VIOLET, DEEP2, CYAN, DEEP])
    s, ctx = surface(W, H)
    ctx.set_source_rgba(0, 0, 0, 0)
    ctx.paint()
    stars(ctx, W, H, 103, int(W * H / 3500), a=0.9)
    fx, fy = focus_point(W, H)
    sc = u * (0.0095 if W >= H else 0.0075)
    # stars at the mark's corners and along its edges, joined by faint lines
    nodes = {}
    for col, *pts in MARK:
        for p in pts:
            nodes[p] = (fx + (p[0] - 32) * sc, fy + (p[1] - 34) * sc)
    for col, *pts in MARK:
        ctx.set_source_rgba(*c(col, 0.16))
        mark_path(ctx, pts, fx, fy, sc)
        ctx.fill()
    outline = [(4, 10), (18, 10), (32, 36), (46, 10), (60, 10), (32, 58)]
    ring = [nodes.get(p) or (fx + (p[0] - 32) * sc, fy + (p[1] - 34) * sc) for p in outline]
    ctx.set_line_width(max(1.2, u / 650))
    ctx.set_source_rgba(*c(LIGHT, 0.55))
    ctx.move_to(*ring[0])
    for q in ring[1:]:
        ctx.line_to(*q)
    ctx.close_path()
    ctx.stroke()
    ctx.set_source_rgba(*c(LIGHT2, 0.35))
    ctx.move_to(*nodes[(23, 10)]); ctx.line_to(*nodes[(32, 26)]); ctx.line_to(*nodes[(41, 10)])
    ctx.stroke()
    for (x, y) in ring + [nodes[(32, 26)]]:
        radial(ctx, x, y, u * 0.03, LIGHT, 0.35)
        ctx.set_source_rgba(1, 1, 1, 1)
        ctx.arc(x, y, u * 0.0042, 0, 2 * math.pi)
        ctx.fill()
    layer = to_bgr(s)
    img = cv2.add(img, layer)
    img = glow(img, u * 0.02, 0.45)
    return vignette(img, 0.4)


# ---------------------------------------------------------------- 8. Neon (branded)
def draw_neon(W, H):
    s, ctx = surface(W, H)
    base_gradient(ctx, W, H, (0x0a, 0x0c, 0x20), INK)
    u = min(W, H)
    fx, fy = focus_point(W, H)
    # the mark's outline repeated outward, fading, like neon echoes
    outline = [(4, 10), (18, 10), (32, 36), (46, 10), (60, 10), (32, 58)]
    base = u * (0.0060 if W >= H else 0.0048)
    for k in range(9, -1, -1):
        sc = base * (1 + k * 0.16)
        t = k / 9
        col = mix(LIGHT2 if k % 2 else LIGHT, VIOLET if k % 2 else BLUE, t)
        ctx.set_line_join(cairo.LINE_JOIN_ROUND)
        ctx.move_to(fx + (outline[0][0] - 32) * sc, fy + u * 0.04 + (outline[0][1] - 34) * sc)
        for p in outline[1:]:
            ctx.line_to(fx + (p[0] - 32) * sc, fy + u * 0.04 + (p[1] - 34) * sc)
        ctx.close_path()
        ctx.set_source_rgba(*c(col, 0.85 * (1 - t) ** 1.4 + 0.05))
        ctx.set_line_width(max(1.5, u / (300 if k == 0 else 650)))
        ctx.stroke()
    # floor reflection hint
    radial(ctx, fx, H * 1.05, u * 0.8, VIOLET, 0.25)
    img = to_bgr(s).copy()
    img = glow(img, u * 0.015, 0.9)
    img = glow(img, u * 0.06, 0.5)
    return vignette(img, 0.45)


# ---------------------------------------------------------------- 9. Peaks
def draw_peaks(W, H):
    s, ctx = surface(W, H)
    u = min(W, H)
    g = cairo.LinearGradient(0, 0, 0, H)
    g.add_color_stop_rgba(0, *c((0x0a, 0x0e, 0x24)))
    g.add_color_stop_rgba(0.55, *c((0x3a, 0x2a, 0x78)))
    g.add_color_stop_rgba(0.75, *c((0x8a, 0x5c, 0xc8)))
    g.add_color_stop_rgba(1, *c((0x2a, 0x1e, 0x55)))
    ctx.set_source(g)
    ctx.paint()
    stars(ctx, W, H, 91, int(W * H / 7000), ymax=0.45, a=0.7)
    radial(ctx, W * 0.5, H * 0.74, u * 0.7, LIGHT2, 0.35)
    # four layers of low-poly mountains, far (light, hazy) to near (dark)
    layers = [(0.50, 0.20, (0x5a, 0x4c, 0xa8)), (0.60, 0.22, (0x3a, 0x33, 0x80)),
              (0.72, 0.20, (0x22, 0x20, 0x55)), (0.86, 0.16, (0x10, 0x10, 0x2c))]
    for i, (yb, amp, col) in enumerate(layers):
        rng = np.random.default_rng(200 + i)
        n = int(W / (u * (0.10 + 0.04 * i))) + 3
        xs = np.linspace(-W * 0.05, W * 1.05, n)
        ys = [H * yb - rng.uniform(0.15, 1.0) ** 1.5 * amp * u * (1 if k % 2 else 0.45) for k in range(n)]
        pts = list(zip(xs, ys))
        ctx.move_to(-10, H + 10)
        for x, y in pts:
            ctx.line_to(x, y)
        ctx.line_to(W + 10, H + 10)
        ctx.close_path()
        ctx.set_source_rgba(*c(col))
        ctx.fill()
        # lit left faces of each peak
        for k in range(1, n - 1):
            (x0, y0), (x1, y1), (x2, y2) = pts[k - 1], pts[k], pts[k + 1]
            if y1 < y0 and y1 < y2:
                ctx.move_to(x1, y1)
                ctx.line_to(x2, y2)
                ctx.line_to(x1 + (x2 - x1) * 0.2, H * yb + u * 0.05)
                ctx.close_path()
                ctx.set_source_rgba(*c(mix(col, (0, 0, 0), 0.25), 0.7))
                ctx.fill()
                # snow caps on the far ranges
                if i < 2:
                    f = 0.22
                    ctx.move_to(x1, y1)
                    ctx.line_to(x1 + (x0 - x1) * f, y1 + (y0 - y1) * f)
                    ctx.line_to(x1 + (x2 - x1) * f, y1 + (y2 - y1) * f)
                    ctx.close_path()
                    ctx.set_source_rgba(0.85, 0.87, 1.0, 0.55 - 0.2 * i)
                    ctx.fill()
    img = to_bgr(s).copy()
    img = glow(img, u * 0.03, 0.2)
    return vignette(img, 0.35)


# ---------------------------------------------------------------- 10. Waves
def draw_waves(W, H):
    s, ctx = surface(W, H)
    base_gradient(ctx, W, H, (0x0b, 0x10, 0x26), INK)
    u = min(W, H)
    # silky ribbons: many thin curves following a gently changing wave
    n = 90
    for k in range(n):
        t = k / (n - 1)
        col = mix(BLUE, VIOLET, t) if t < 0.6 else mix(VIOLET, PINK, (t - 0.6) / 0.4)
        ctx.set_source_rgba(*c(mix(col, (255, 255, 255), 0.15), 0.08 + 0.30 * math.sin(math.pi * t) ** 2))
        ctx.set_line_width(max(1.0, u / 700))
        steps = 120
        for j in range(steps + 1):
            x = -W * 0.05 + W * 1.1 * j / steps
            p = x / W
            y = H * (0.55 + 0.10 * math.sin(p * 4.2 + t * 2.2) + 0.06 * math.sin(p * 9.0 - t * 3.0)
                     + (t - 0.5) * 0.55 * (0.5 + 0.5 * math.sin(p * 2.6 + 0.8)))
            if j == 0:
                ctx.move_to(x, y)
            else:
                ctx.line_to(x, y)
        ctx.stroke()
    img = to_bgr(s).copy()
    img = glow(img, u * 0.02, 0.8)
    img = glow(img, u * 0.08, 0.4)
    return vignette(img, 0.45)


# ---------------------------------------------------------------- 11. Dunes
def draw_dunes(W, H):
    s, ctx = surface(W, H)
    u = min(W, H)
    g = cairo.LinearGradient(0, 0, 0, H)
    g.add_color_stop_rgba(0, *c((0x14, 0x12, 0x3a)))
    g.add_color_stop_rgba(0.45, *c((0x4a, 0x3a, 0x9a)))
    g.add_color_stop_rgba(1, *c(INK))
    ctx.set_source(g)
    ctx.paint()
    radial(ctx, W * 0.7, H * 0.34, u * 0.045, (0xff, 0xf0, 0xfa), 1.0)   # low moon
    radial(ctx, W * 0.7, H * 0.36, u * 0.6, LIGHT2, 0.3)
    cols = [(0x5c, 0x50, 0xb8), (0x44, 0x3c, 0x96), (0x30, 0x2a, 0x74), (0x20, 0x1c, 0x52), (0x12, 0x10, 0x30)]
    for i, col in enumerate(cols):
        yb = H * (0.50 + i * 0.085)
        ph = i * 1.7
        steps = 200
        ctx.move_to(-10, H + 10)
        for j in range(steps + 1):
            x = -W * 0.02 + W * 1.04 * j / steps
            p = x / W
            y = yb - u * (0.07 + 0.035 * i) * (math.sin(p * (1.6 + 0.5 * i) + ph) + 0.5 * math.sin(p * 4.1 + ph * 2))
            ctx.line_to(x, y)
        ctx.line_to(W + 10, H + 10)
        ctx.close_path()
        top = yb - u * (0.07 + 0.035 * i) * 1.5
        gg = cairo.LinearGradient(0, top, 0, H)
        gg.add_color_stop_rgba(0, *c(mix(col, (0xd8, 0xc8, 0xff), 0.18)))
        gg.add_color_stop_rgba(0.12, *c(col))
        gg.add_color_stop_rgba(1, *c(mix(col, INK, 0.5)))
        ctx.set_source(gg)
        ctx.fill()
    img = to_bgr(s).copy()
    img = glow(img, u * 0.04, 0.25)
    return vignette(img, 0.4)


# ---------------------------------------------------------------- 12. Eclipse
def draw_eclipse(W, H):
    u = min(W, H)
    img = nebula(W, H, 131, [DEEP, DEEP2, VIOLET], 0.6)
    s, ctx = surface(W, H)
    ctx.set_source_rgba(0, 0, 0, 0)
    ctx.paint()
    stars(ctx, W, H, 133, int(W * H / 4500), a=0.8)
    fx, fy = focus_point(W, H)
    R = u * 0.26
    # corona: bright rim, strongest at the top right
    for k in range(40):
        a = k / 40
        ctx.set_source_rgba(*c(mix(LIGHT, LIGHT2, a), 0.022))
        ctx.set_line_width(u * 0.002 * (1 + k * 0.25))
        ctx.arc(fx, fy, R * 0.99 + u * 0.0012 * k, 0, 2 * math.pi)
        ctx.stroke()
    g = cairo.LinearGradient(fx - R, fy + R, fx + R, fy - R)
    g.add_color_stop_rgba(0, 1, 1, 1, 0.0)
    g.add_color_stop_rgba(1, 1, 1, 1, 0.95)
    ctx.set_source(g)
    ctx.set_line_width(u * 0.006)
    ctx.arc(fx, fy, R, 0, 2 * math.pi)
    ctx.stroke()
    dx, dy = fx + R * 0.71, fy - R * 0.71   # the bright 'diamond' on the rim
    radial(ctx, dx, dy, u * 0.06, (0xff, 0xff, 0xff), 0.8)
    radial(ctx, dx, dy, u * 0.012, (0xff, 0xff, 0xff), 1.0)
    layer = to_bgr(s)
    img = cv2.add(img, layer)
    img = glow(img, u * 0.03, 0.6)
    img = glow(img, u * 0.12, 0.45)
    # the dark planet itself, drawn last so nothing glows through it
    s2, d = surface(W, H)
    d.set_source_rgba(0, 0, 0, 0)
    d.paint()
    gg = cairo.RadialGradient(fx + R * 0.4, fy - R * 0.4, 0, fx, fy, R)
    gg.add_color_stop_rgba(0, *c((0x14, 0x14, 0x30)))
    gg.add_color_stop_rgba(1, *c((0x04, 0x05, 0x0c)))
    d.set_source(gg)
    d.arc(fx, fy, R * 0.995, 0, 2 * math.pi)
    d.fill()
    m = np.frombuffer(s2.get_data(), np.uint8).reshape(H, s2.get_stride() // 4, 4)[:, :W]
    a = (m[:, :, 3:4].astype(np.float32) / 255)
    img = (img * (1 - a) + m[:, :, :3].astype(np.float32)).clip(0, 255).astype(np.uint8)
    return vignette(img, 0.4)


def limb(ctx, W, H, cx, cy, R, thick, power=1.0):
    """5.0: the edge of a planet lit from behind: a thin white-blue rim, blue then
    violet light above it, a little blue just inside."""
    g = cairo.RadialGradient(cx, cy, R - thick * 1.3, cx, cy, R + thick * 5)
    span = thick * 6.3
    ink = (0x04, 0x06, 0x0e)
    for d, col, a in ((-1.3, ink, 0), (-0.9, (0x12, 0x1c, 0x46), 0.35), (-0.35, (0x2b, 0x44, 0xa0), 0.85), (-0.10, LIGHT, 1),
                      (0.0, (0xd6, 0xe2, 0xff), 1), (0.10, LIGHT, 1), (0.26, (0x63, 0x6e, 0xff), 0.95), (0.62, (0x55, 0x3d, 0xc4), 0.80),
                      (1.25, (0x35, 0x26, 0x85), 0.55), (2.3, (0x1c, 0x18, 0x4e), 0.30), (3.6, (0x0e, 0x0f, 0x2c), 0.12), (5.0, ink, 0)):
        g.add_color_stop_rgba((d + 1.3) * thick / span, *c(col, a * power))
    ctx.set_source(g)
    ctx.paint()


def halo_base(W, H, seed):
    s, ctx = surface(W, H)
    base_gradient(ctx, W, H, (0x05, 0x07, 0x12), (0x07, 0x0a, 0x18))
    stars(ctx, W, H, seed, int(W * H / 22000), a=0.35)
    return s, ctx


def shade_sides(img, focus, strength):
    """The light dies away towards the sides, away from `focus` (0..1 across)."""
    H, W = img.shape[:2]
    x = np.linspace(0, 1, W, dtype=np.float32)
    m = np.clip(1 - strength * np.abs(x - focus) ** 1.35 * 1.9, 0.10, 1)
    # (red and green go first, so the light turns blue as it fades instead of grey)
    m = np.stack([m ** 0.85, m ** 1.5, m ** 1.75], axis=1)
    return (img.astype(np.float32) * m[None, :, :]).astype(np.uint8)


def draw_halo(W, H):
    u = min(W, H)
    s, ctx = halo_base(W, H, 211)
    R = max(W * 0.62, H * 1.1)
    cx, cy = W * 0.63, H * 0.58 + R
    # inside the planet it is dark, with no stars
    ctx.set_source_rgba(*c((0x04, 0x06, 0x0f)))
    ctx.arc(cx, cy, R, 0, 2 * math.pi)
    ctx.fill()
    limb(ctx, W, H, cx, cy, R, u * 0.042)
    img = shade_sides(to_bgr(s), 0.62, 0.95)
    img = glow(img, u * 0.02, 0.20)
    return glow(img, u * 0.14, 0.28)


def draw_halorise(W, H):
    u = min(W, H)
    s, ctx = halo_base(W, H, 223)
    R = max(W * 0.95, H * 1.6)
    cx, cy = W * 0.5, H * 0.66 + R
    ctx.set_source_rgba(*c((0x04, 0x06, 0x0f)))
    ctx.arc(cx, cy, R, 0, 2 * math.pi)
    ctx.fill()
    limb(ctx, W, H, cx, cy, R, u * 0.03)
    img = shade_sides(to_bgr(s), 0.5, 1.05)
    # the star just coming over the edge
    s2, d = surface(W, H)
    d.set_source_rgba(0, 0, 0, 0)
    d.paint()
    sx, sy = W * 0.5, H * 0.66
    radial(d, sx, sy, u * 0.42, (0x5b, 0x5a, 0xf0), 0.50)
    radial(d, sx, sy, u * 0.13, LIGHT, 0.55)
    radial(d, sx, sy, u * 0.035, (0xff, 0xff, 0xff), 1.0)
    img = cv2.add(img, to_bgr(s2))
    # the planet hides the lower half of its glow
    yy, xx = np.ogrid[0:H, 0:W]
    inside = np.clip((R - np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)) / (u * 0.05), 0, 1).astype(np.float32)
    img = (img.astype(np.float32) * (1 - 0.88 * inside[:, :, None])).astype(np.uint8)
    return glow(img, u * 0.05, 0.30)


DRAW = {
    "VertexHalo": draw_halo,
    "VertexHaloRise": draw_halorise,
    "VertexPrism": draw_prism,
    "VertexLattice": draw_lattice,
    "VertexShards": draw_shards,
    "VertexShore": draw_shore,
    "VertexGlow": draw_glow,
    "VertexHorizon": draw_horizon,
    "VertexConstellation": draw_constellation,
    "VertexNeon": draw_neon,
    "VertexPeaks": draw_peaks,
    "VertexWaves": draw_waves,
    "VertexDunes": draw_dunes,
    "VertexEclipse": draw_eclipse,
}


def main():
    args = sys.argv[1:]
    out = "system_files/usr/share/wallpapers"
    only = None
    sizes = SIZES
    while args:
        a = args.pop(0)
        if a == "--only":
            only = args.pop(0).split(",")
        elif a == "--sizes":
            sizes = [tuple(int(v) for v in s.split("x")) for s in args.pop(0).split(",")]
        else:
            out = a
    for wid, name in WALLPAPERS:
        if only and wid not in only:
            continue
        d = os.path.join(out, wid, "contents", "images")
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(out, wid, "metadata.json"), "w") as f:
            json.dump({"KPlugin": {"Id": wid, "Name": name, "Authors": [{"Name": "Vertex OS"}],
                                   "License": "CC-BY-SA-4.0"}}, f, indent=2)
            f.write("\n")
        for W, H in sizes:
            img = grain(DRAW[wid](W, H), seed=W * 7 + H)
            cv2.imwrite(os.path.join(d, f"{W}x{H}.jpg"), img, [cv2.IMWRITE_JPEG_QUALITY, 88])
            if (W, H) == (3440, 1440):
                cv2.imwrite(os.path.join(out, wid, "contents", "screenshot.jpg"),
                            cv2.resize(img, (688, 288), interpolation=cv2.INTER_AREA),
                            [cv2.IMWRITE_JPEG_QUALITY, 85])
        print(wid, "done", flush=True)


if __name__ == "__main__":
    main()
