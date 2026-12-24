#!/usr/bin/env python3
"""Vertex OS 4.3.0: the Christmas wallpapers, in the same style and sizes as the rest
(see make_wallpapers.py, which this uses).

    python3 tools/make_christmas_wallpapers.py [OUT_DIR] [--only NAME] [--sizes WxH,...]
"""
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_wallpapers as mw                                                       # noqa: E402
from make_wallpapers import BLUE, CYAN, DEEP, INK, LIGHT, LIGHT2, VIOLET, c, cairo, cv2, glow, mix, radial, soft, stars, surface, to_bgr, vignette   # noqa: E402

SNOW = (0xdf, 0xe8, 0xff)
SHADE = (0x5a, 0x6c, 0xb0)
WARM = (0xff, 0xc4, 0x6b)
GOLD = (0xf6, 0xc4, 0x53)
RED = (0xe5, 0x48, 0x4d)
GREEN = (0x2f, 0x9e, 0x6a)
PINE = (0x16, 0x35, 0x3c)

WALLPAPERS = [
    ("VertexCabin", "Christmas Cabin"),
    ("VertexTree", "Christmas Tree"),
    ("VertexVillage", "Snowy Village"),
    ("VertexWinterHaul", "Winter Haul"),
    ("VertexBaubles", "Vertex Baubles"),
    ("VertexCandyCane", "Candy Stripes"),
]


def sky(ctx, W, H, top, mid, low, at=0.6):
    g = cairo.LinearGradient(0, 0, 0, H)
    g.add_color_stop_rgba(0, *c(top))
    g.add_color_stop_rgba(at, *c(mid))
    g.add_color_stop_rgba(1, *c(low))
    ctx.set_source(g)
    ctx.paint()


def aurora(img, W, H, seed, colours, strength=0.55, base=0.30):
    """Curtains of northern lights, soft and tall."""
    rng = np.random.default_rng(seed)
    x = np.linspace(0, 1, W, dtype=np.float32)
    y = np.linspace(0, 1, H, dtype=np.float32)[:, None]
    out = np.zeros((H, W, 3), np.float32)
    for i, col in enumerate(colours):
        a, b, p = rng.uniform(1.2, 2.4), rng.uniform(3.5, 6.5), rng.uniform(0, 6.28)
        line = base + 0.10 * i + 0.07 * np.sin(x * a * 6.28 + p) + 0.03 * np.sin(x * b * 6.28 + 2 * p)
        rays = 0.65 + 0.35 * np.sin(x * 70 + 9 * np.sin(x * 9 + p)) * np.sin(x * 23 + p)
        env = np.clip(np.sin(np.clip(x * 1.25 - 0.10 * i, 0, 1) * math.pi), 0, 1) ** 0.8
        d = y - line
        v = np.where(d < 0, np.exp(d / 0.13), np.exp(-d / 0.022)) * rays * env
        out += v[:, :, None] * np.array(col[::-1], np.float32)
    out = cv2.GaussianBlur(out, (0, 0), max(1.0, min(W, H) / 260))
    return np.clip(img.astype(np.float32) + out * strength, 0, 255).astype(np.uint8)


def hill(ctx, W, H, y, amp, seed, top, bottom, rim=0.35):
    """A snowy rise; returns its height at any x."""
    rng = np.random.default_rng(seed)
    f = [(rng.uniform(0.6, 1.3), rng.uniform(0, 6.28), 1.0), (rng.uniform(1.8, 2.8), rng.uniform(0, 6.28), 0.35), (rng.uniform(4, 6), rng.uniform(0, 6.28), 0.10)]
    u = min(W, H)
    stretch = W / u / 1.6

    def at(x):
        p = x / W * stretch
        return y - amp * sum(k * math.sin(p * w * 3.1 + ph) for w, ph, k in f)

    def path():
        ctx.move_to(-20, H + 20)
        for i in range(241):
            x = -20 + (W + 40) * i / 240
            ctx.line_to(x, at(x))
        ctx.line_to(W + 20, H + 20)
        ctx.close_path()
    path()
    g = cairo.LinearGradient(0, y - amp * 1.5, 0, min(H * 1.02, y + u * 0.42))
    g.add_color_stop_rgba(0, *c(top))
    g.add_color_stop_rgba(1, *c(bottom))
    ctx.set_source(g)
    ctx.fill()
    for i in range(241):
        x = -20 + (W + 40) * i / 240
        (ctx.move_to if i == 0 else ctx.line_to)(x, at(x) + u * 0.001)
    ctx.set_source_rgba(1, 1, 1, rim)
    ctx.set_line_width(u / 520)
    ctx.stroke()
    return at


def pine(ctx, x, y, h, body=PINE, snow=0.9, lean=0.0, seed=0):
    """A low-poly pine with snow on its shoulders; (x, y) is where it stands."""
    rng = np.random.default_rng(seed)
    w = h * 0.42
    ctx.set_source_rgba(*c(mix(body, (0, 0, 0), 0.45)))
    ctx.rectangle(x - h * 0.022, y - h * 0.10, h * 0.044, h * 0.115)
    ctx.fill()
    tiers = 5
    for t in range(tiers):
        top = y - h * (0.30 + 0.175 * t)
        low = y - h * (0.075 + 0.165 * t)
        half = w * (1 - t * 0.175) / 2 * rng.uniform(0.94, 1.06)
        apex = min(top - h * 0.02, y - h * (0.36 + 0.16 * t))
        for side, col in ((-1, mix(body, (255, 255, 255), 0.10)), (1, mix(body, (0, 0, 0), 0.28))):
            ctx.move_to(x + lean, apex)
            ctx.line_to(x + side * half, low)
            ctx.line_to(x + side * half * 0.45, low + h * 0.018)
            ctx.line_to(x, low + h * 0.005)
            ctx.close_path()
            ctx.set_source_rgba(*c(col))
            ctx.fill()
        if snow > 0:
            for side, a in ((-1, 0.95), (1, 0.62)):
                ctx.move_to(x + lean, apex)
                ctx.line_to(x + side * half * 1.0, low)
                ctx.line_to(x + side * half * 0.62, low - h * 0.020)
                ctx.line_to(x + side * half * 0.40, low - h * 0.052)
                ctx.line_to(x + side * half * 0.13, low - h * 0.040)
                ctx.close_path()
                ctx.set_source_rgba(*c(SNOW if side < 0 else mix(SNOW, SHADE, 0.35), a * snow))
                ctx.fill()


def flakes(img, W, H, seed, count, big=0.12):
    s, ctx = surface(W, H)
    rng = np.random.default_rng(seed)
    u = min(W, H) / 1440
    for _ in range(int(count * W * H / (3440 * 1440))):
        near = rng.random() < big
        r = (rng.uniform(5, 13) if near else rng.uniform(1.0, 3.6)) * u
        ctx_a = rng.uniform(0.10, 0.28) if near else rng.uniform(0.35, 0.95)
        x, y = rng.uniform(0, W), rng.uniform(0, H)
        if near:
            radial(ctx, x, y, r * 1.6, (255, 255, 255), ctx_a)
        else:
            ctx.set_source_rgba(1, 1, 1, ctx_a)
            ctx.arc(x, y, r, 0, 2 * math.pi)
            ctx.fill()
    return cv2.add(img, to_bgr(s))


def lights(ctx, pts, u, seed, size=1.0, colours=(RED, GOLD, GREEN, (0x7d, 0xbb, 0xff), WARM)):
    for i, (x, y) in enumerate(pts):
        col = colours[(i + seed) % len(colours)]
        radial(ctx, x, y, u * 0.016 * size, col, 0.55)
        ctx.set_source_rgba(*c(mix(col, (255, 255, 255), 0.45)))
        ctx.arc(x, y, u * 0.0030 * size, 0, 2 * math.pi)
        ctx.fill()


def quad(ctx, pts, col, a=1.0):
    ctx.move_to(*pts[0])
    for p in pts[1:]:
        ctx.line_to(*p)
    ctx.close_path()
    ctx.set_source_rgba(*c(col, a))
    ctx.fill()


def window(ctx, x, y, w, h, u):
    g = cairo.LinearGradient(x, y, x, y + h)
    g.add_color_stop_rgba(0, *c((0xff, 0xdf, 0x9a)))
    g.add_color_stop_rgba(1, *c((0xff, 0xa8, 0x4c)))
    ctx.set_source(g)
    ctx.rectangle(x, y, w, h)
    ctx.fill()
    ctx.set_source_rgba(*c((0x3a, 0x1e, 0x18)))
    ctx.set_line_width(max(1.0, w * 0.07))
    ctx.rectangle(x, y, w, h)
    ctx.move_to(x + w / 2, y); ctx.line_to(x + w / 2, y + h)
    ctx.move_to(x, y + h / 2); ctx.line_to(x + w, y + h / 2)
    ctx.stroke()
    quad(ctx, [(x - w * 0.12, y + h), (x + w * 1.12, y + h), (x + w * 1.05, y + h * 0.90), (x + w * 0.5, y + h * 0.93), (x - w * 0.02, y + h * 0.88)], SNOW)


def cabin(ctx, x, y, w, u, seed=0, wreath=True, wall=(0x4a, 0x2a, 0x2a)):
    """A log cabin standing on (x, y) with snow on the roof; returns its chimney's top."""
    h = w * 0.36
    L, R, T = x - w / 2, x + w / 2, y - h
    side = w * 0.30                                    # the gable end on the left
    peak = (L + side * 0.5, T - w * 0.25)
    back = (R - side * 0.38, T - w * 0.25)
    # long wall and gable, as logs
    for poly, col in (([(L + side, T), (R, T), (R, y), (L + side, y)], wall), ([(L, T), peak, (L + side, T), (L + side, y), (L, y)], mix(wall, (255, 190, 120), 0.10))):
        quad(ctx, poly, col)
    ctx.set_line_width(max(1.0, w / 260))
    n = 9
    for i in range(1, n):
        yy = T + h * i / n
        ctx.set_source_rgba(0, 0, 0, 0.30)
        ctx.move_to(L, yy); ctx.line_to(R, yy); ctx.stroke()
        ctx.set_source_rgba(*c(WARM, 0.08))
        ctx.move_to(L, yy + w / 200); ctx.line_to(R, yy + w / 200); ctx.stroke()
    # chimney
    cx, cw = R - w * 0.24, w * 0.075
    ctop = T - w * 0.40
    quad(ctx, [(cx, ctop), (cx + cw, ctop), (cx + cw, T - w * 0.05), (cx, T - w * 0.05)], (0x52, 0x3a, 0x44))
    quad(ctx, [(cx + cw * 0.6, ctop), (cx + cw, ctop), (cx + cw, T - w * 0.05), (cx + cw * 0.6, T - w * 0.05)], (0x36, 0x26, 0x32))
    quad(ctx, [(cx - cw * 0.18, ctop), (cx + cw * 1.18, ctop), (cx + cw * 1.05, ctop - w * 0.022), (cx + cw * 0.2, ctop - w * 0.026)], SNOW)
    # the roof: a thick layer of snow
    o = w * 0.045
    t = w * 0.040
    main = [(peak[0], peak[1]), (back[0] + o, back[1]), (R + o * 1.3, T + w * 0.035), (L + side + o * 0.55, T + w * 0.035)]
    g = cairo.LinearGradient(0, peak[1], 0, T + w * 0.04)
    g.add_color_stop_rgba(0, *c((0xf4, 0xf7, 0xff)))
    g.add_color_stop_rgba(1, *c((0x8f, 0xa2, 0xdc)))
    ctx.move_to(*main[0]); [ctx.line_to(*p) for p in main[1:]]; ctx.close_path()
    ctx.set_source(g); ctx.fill()
    # its thick lower edge, with a few soft drips
    rng = np.random.default_rng(seed + 5)
    x0, x1, ye = main[3][0], main[2][0], main[2][1]
    ctx.move_to(x0, ye - 1)
    ctx.line_to(x1, ye - 1)
    ctx.line_to(x1, ye + t * 0.7)
    k = 9
    for i in range(k, 0, -1):
        xa, xb = x0 + (x1 - x0) * i / k, x0 + (x1 - x0) * (i - 1) / k
        d = t * rng.uniform(0.75, 1.5)
        ctx.curve_to(xa - (xa - xb) * 0.3, ye + d, xb + (xa - xb) * 0.3, ye + d, xb, ye + t * 0.6)
    ctx.close_path()
    ctx.set_source_rgba(*c((0xc9, 0xd5, 0xfb)))
    ctx.fill()
    # gable's snow edges
    for a, b in ((peak, (L - o, T + w * 0.035)), (peak, (L + side + o * 0.5, T + w * 0.035))):
        quad(ctx, [(a[0], a[1] - t * 0.5), (b[0], b[1] - t * 0.2), (b[0], b[1] + t * 0.8), (a[0], a[1] + t * 1.0)], (0xe6, 0xed, 0xff) if a[0] > b[0] else (0xb4, 0xc3, 0xf2))
    # windows and door
    ww = w * 0.115
    for fx in (0.42, 0.80):
        window(ctx, L + w * fx, y - h * 0.72, ww, ww * 0.95, u)
    dx, dw, dh = L + w * 0.60, w * 0.115, h * 0.74
    quad(ctx, [(dx, y - dh), (dx + dw, y - dh), (dx + dw, y), (dx, y)], (0x7a, 0x20, 0x28))
    ctx.set_source_rgba(0, 0, 0, 0.35); ctx.set_line_width(max(1, w / 220)); ctx.rectangle(dx, y - dh, dw, dh); ctx.stroke()
    ctx.set_source_rgba(*c(GOLD)); ctx.arc(dx + dw * 0.82, y - dh * 0.45, w * 0.005, 0, 6.3); ctx.fill()
    if wreath:
        ctx.set_source_rgba(*c(GREEN)); ctx.set_line_width(w * 0.013); ctx.arc(dx + dw / 2, y - dh * 0.70, w * 0.024, 0, 6.3); ctx.stroke()
        ctx.set_source_rgba(*c(RED)); ctx.arc(dx + dw / 2, y - dh * 0.70 + w * 0.024, w * 0.008, 0, 6.3); ctx.fill()
    window(ctx, L + side * 0.5 - ww * 0.42, y - h * 0.72, ww * 0.84, ww * 0.95, u)
    # a string of lights along the eaves
    m = 15
    lights(ctx, [(x0 + (x1 - x0) * (i + 0.5) / m, ye + t * 1.45 + w * 0.012 * math.sin(math.pi * ((i * 5 / m) % 1))) for i in range(m)], u, seed, size=w / u * 1.5)
    return cx + cw / 2, ctop


def warm_pool(ctx, x, y, w, a=0.5):
    ctx.save()
    ctx.translate(x, y)
    ctx.scale(1, 0.26)
    radial(ctx, 0, 0, w, WARM, a)
    ctx.restore()


def smoke(img, W, H, x, y, u):
    s, ctx = surface(W, H)
    for i in range(26):
        t = i / 25
        radial(ctx, x + u * (0.10 * t + 0.018 * math.sin(t * 9)), y - u * 0.26 * t, u * (0.010 + 0.045 * t), (0xc4, 0xcf, 0xf5), 0.15 * (1 - t) ** 1.2)
    return cv2.add(img, soft(to_bgr(s), u * 0.012))


def far_peaks(ctx, W, H, yb, amp, col, seed, snow=0.7):
    u = min(W, H)
    rng = np.random.default_rng(seed)
    n = int(W / (u * 0.15)) + 3
    xs = np.linspace(-W * 0.04, W * 1.04, n)
    pts = [(x, yb - rng.uniform(0.35, 1.0) * amp * (1 if k % 2 else 0.35)) for k, x in enumerate(xs)]
    quad(ctx, [(-20, H + 20)] + pts + [(W + 20, H + 20)], col)
    for k in range(1, n - 1):
        (x0, y0), (x1, y1), (x2, y2) = pts[k - 1], pts[k], pts[k + 1]
        if y1 < y0 and y1 < y2:
            quad(ctx, [(x1, y1), (x2, y2), (x1 + (x2 - x1) * 0.12, yb + amp * 0.1)], mix(col, (0, 0, 0), 0.22))
            f = rng.uniform(0.34, 0.5)
            quad(ctx, [(x1, y1), (x1 + (x0 - x1) * f, y1 + (y0 - y1) * f), (x1 + (x0 - x1) * f * 0.45, y1 + (y0 - y1) * f * 0.72), (x1 + (x2 - x1) * 0.03, y1 + (yb - y1) * f * 0.8)], SNOW, snow)
            quad(ctx, [(x1, y1), (x1 + (x2 - x1) * 0.03, y1 + (yb - y1) * f * 0.8), (x1 + (x2 - x1) * f * 0.5, y1 + (y2 - y1) * f * 0.7), (x1 + (x2 - x1) * f, y1 + (y2 - y1) * f)], mix(SNOW, SHADE, 0.6), snow)


# ---------------------------------------------------------------- a cabin under the northern lights
def draw_cabin(W, H):
    s, ctx = surface(W, H)
    u = min(W, H)
    sky(ctx, W, H, (0x07, 0x0b, 0x1f), (0x1c, 0x2a, 0x62), (0x3a, 0x4a, 0x90), 0.62)
    stars(ctx, W, H, 401, int(W * H / 5500), ymax=0.6, a=0.9)
    img = aurora(to_bgr(s).copy(), W, H, 7, [(0x3f, 0xe0, 0xa8), (0x5b, 0x8c, 0xff), (0x9b, 0x6c, 0xf6)], 0.62, 0.24)
    s, ctx = surface(W, H)
    far_peaks(ctx, W, H, H * 0.62, u * 0.26, (0x2b, 0x3a, 0x7c), 21)
    layer(img, s)
    s, ctx = surface(W, H)
    at1 = hill(ctx, W, H, H * 0.66, u * 0.022, 31, (0x7f, 0x93, 0xd6), (0x35, 0x46, 0x8a), 0.2)
    rng = np.random.default_rng(77)
    for i in range(int(W / u * 26)):
        x = rng.uniform(0, W)
        pine(ctx, x, at1(x) + u * 0.012, u * rng.uniform(0.07, 0.13), mix(PINE, (0x35, 0x46, 0x8a), 0.45), 0.7, seed=i)
    at2 = hill(ctx, W, H, H * 0.775, u * 0.030, 38, (0xc6, 0xd4, 0xff), (0x4e, 0x60, 0xac), 0.35)
    hx = W * (0.66 if W > H else 0.55)
    hw = u * (0.40 if W > H else 0.46)
    hy = at2(hx) + u * 0.030
    for i, (dx, hh) in enumerate([(-0.44, .33), (-0.33, .26), (0.31, .30), (0.42, .38), (0.55, .27), (-0.60, .29), (0.70, .33), (-0.95, .24), (-0.80, .30), (-1.3, .27), (-1.12, .34)]):
        x = hx + dx * u
        pine(ctx, x, at2(x) + u * 0.012, u * hh, seed=100 + i)
    warm_pool(ctx, hx + hw * 0.1, hy + u * 0.015, u * 0.36, 0.55)
    top = cabin(ctx, hx, hy, hw, u, 3)
    at3 = hill(ctx, W, H, H * 0.93, u * 0.030, 44, (0xe4, 0xeb, 0xff), (0x5c, 0x6e, 0xba), 0.6)
    for i, f in enumerate([0.02, 0.075, 0.15, 0.93, 0.985]):
        pine(ctx, W * f, at3(W * f) + u * 0.02, u * (0.46 if i % 2 else 0.36), seed=200 + i)
    layer(img, s)
    img = smoke(img, W, H, top[0], top[1], u)
    img = flakes(img, W, H, 5, 900)
    return vignette(glow(img, u * 0.03, 0.28), 0.30)


def layer(img, s):
    """Put a drawn layer (with see-through parts) onto the picture."""
    H, W = img.shape[:2]
    m = np.frombuffer(s.get_data(), np.uint8).reshape(H, s.get_stride() // 4, 4)[:, :W].astype(np.float32)
    a = m[:, :, 3:4] / 255
    img[:] = np.clip(img.astype(np.float32) * (1 - a) + m[:, :, :3], 0, 255).astype(np.uint8)


# ---------------------------------------------------------------- one big lit tree
def draw_tree(W, H):
    s, ctx = surface(W, H)
    u = min(W, H)
    sky(ctx, W, H, (0x08, 0x0a, 0x1e), (0x1d, 0x1c, 0x52), (0x4a, 0x37, 0x84), 0.6)
    stars(ctx, W, H, 411, int(W * H / 5000), ymax=0.7, a=0.9)
    fx = W * (0.68 if W > H * 1.3 else 0.5)
    radial(ctx, fx, H * 0.45, u * 0.75, WARM, 0.16)
    at1 = hill(ctx, W, H, H * 0.74, u * 0.02, 51, (0x6c, 0x74, 0xc4), (0x35, 0x38, 0x80), 0.2)
    rng = np.random.default_rng(5)
    for i in range(int(W / u * 30)):
        x = rng.uniform(0, W)
        pine(ctx, x, at1(x) + u * 0.015, u * rng.uniform(0.09, 0.2), mix(PINE, (0x35, 0x38, 0x80), 0.5), 0.65, seed=i)
    at2 = hill(ctx, W, H, H * 0.86, u * 0.022, 57, (0xd4, 0xdb, 0xff), (0x56, 0x5e, 0xb0), 0.5)
    base = at2(fx) + u * 0.02
    th = u * 0.70
    warm_pool(ctx, fx, base + u * 0.01, u * 0.52, 0.6)
    pine(ctx, fx, base, th, (0x17, 0x4a, 0x3e), 0.55, seed=1)
    # strings of lights wound round it, and a star
    pts = []
    for t in range(7):
        y = base - th * (0.14 + 0.108 * t)
        half = th * 0.42 * 0.47 * (1 - 0.135 * t)
        n = max(3, 11 - t)
        for k in range(n):
            q = (k + 0.5) / n * 2 - 1
            pts.append((fx + q * half, y + th * 0.030 * (1 - q * q) + th * 0.012 * q))
    lights(ctx, pts, u, 0, 2.2)
    sy = base - th * 1.035
    radial(ctx, fx, sy, u * 0.16, GOLD, 0.55)
    ctx.move_to(fx, sy - u * 0.045)
    for k in range(1, 10):
        r = u * (0.045 if k % 2 == 0 else 0.018)
        a = -math.pi / 2 + k * math.pi / 5
        ctx.line_to(fx + r * math.cos(a), sy + r * math.sin(a))
    ctx.close_path()
    ctx.set_source_rgba(*c((0xff, 0xe9, 0xa8)))
    ctx.fill()
    # presents
    for dx, w, h, col, rib in ((-0.17, 0.080, 0.062, RED, GOLD), (-0.095, 0.060, 0.082, VIOLET, SNOW), (0.075, 0.090, 0.058, BLUE, SNOW), (0.165, 0.055, 0.050, GREEN, GOLD)):
        x, y0 = fx + dx * u, base + u * 0.022
        quad(ctx, [(x, y0 - h * u), (x + w * u, y0 - h * u), (x + w * u, y0), (x, y0)], col)
        quad(ctx, [(x + w * u * 0.62, y0 - h * u), (x + w * u, y0 - h * u), (x + w * u, y0), (x + w * u * 0.62, y0)], (0, 0, 0), 0.16)
        quad(ctx, [(x + w * u * 0.43, y0 - h * u), (x + w * u * 0.57, y0 - h * u), (x + w * u * 0.57, y0), (x + w * u * 0.43, y0)], rib)
        for sg in (-1, 1):
            quad(ctx, [(x + w * u * 0.5, y0 - h * u), (x + w * u * (0.5 + 0.24 * sg), y0 - h * u - u * 0.020), (x + w * u * (0.5 + 0.28 * sg), y0 - h * u - u * 0.003)], rib)
        quad(ctx, [(x - u * 0.002, y0 - h * u), (x + w * u * 0.40, y0 - h * u), (x + w * u * 0.34, y0 - h * u - u * 0.006), (x + w * u * 0.05, y0 - h * u - u * 0.005)], SNOW, 0.9)
    img = to_bgr(s).copy()
    img = flakes(img, W, H, 9, 1000)
    return vignette(glow(img, u * 0.03, 0.40), 0.35)


# ---------------------------------------------------------------- a village in a valley
def draw_village(W, H):
    s, ctx = surface(W, H)
    u = min(W, H)
    sky(ctx, W, H, (0x0b, 0x10, 0x2c), (0x39, 0x3a, 0x86), (0x9a, 0x6e, 0xb8), 0.66)
    stars(ctx, W, H, 421, int(W * H / 6500), ymax=0.5, a=0.8)
    mx, my = W * 0.24, H * 0.20
    radial(ctx, mx, my, u * 0.34, LIGHT, 0.30)
    ctx.set_source_rgba(*c((0xf3, 0xf5, 0xff))); ctx.arc(mx, my, u * 0.043, 0, 6.3); ctx.fill()
    far_peaks(ctx, W, H, H * 0.60, u * 0.33, (0x3f, 0x44, 0x94), 61, 0.8)
    far_peaks(ctx, W, H, H * 0.68, u * 0.18, (0x2c, 0x33, 0x74), 64, 0.45)
    rng = np.random.default_rng(12)
    for li, (yy, size, top, low) in enumerate([(0.70, 0.105, (0x9a, 0xa8, 0xe8), (0x4a, 0x58, 0xa6)), (0.795, 0.155, (0xbb, 0xc8, 0xfb), (0x50, 0x60, 0xb0)), (0.90, 0.0, (0xe2, 0xe9, 0xff), (0x5e, 0x6e, 0xbc))]):
        at = hill(ctx, W, H, H * yy, u * 0.020, 71 + li, top, low, 0.3)
        if size:
            x = W * 0.05 + rng.uniform(0, 0.05) * u
            i = 0
            while x < W * 0.98:
                if rng.random() < 0.62:
                    warm_pool(ctx, x, at(x) + u * 0.02, size * u * 0.9, 0.34)
                    if rng.random() < 0.16 and li == 1:
                        church(ctx, x, at(x) + u * 0.02, size * u, u)
                    else:
                        cabin(ctx, x, at(x) + u * 0.02, size * u, u, i, li == 1, [(0x4a, 0x2a, 0x2a), (0x3a, 0x33, 0x5e), (0x5a, 0x38, 0x30), (0x2e, 0x44, 0x5a)][i % 4])
                else:
                    pine(ctx, x, at(x) + u * 0.015, u * size * rng.uniform(0.9, 1.5), seed=i)
                    pine(ctx, x + size * u * 0.4, at(x + size * u * 0.4) + u * 0.02, u * size * rng.uniform(0.8, 1.2), seed=i + 50)
                x += size * u * rng.uniform(1.05, 1.45)
                i += 1
        else:
            for i, f in enumerate([0.03, 0.09, 0.90, 0.955]):
                pine(ctx, W * f, at(W * f) + u * 0.03, u * (0.40 if i % 2 else 0.31), seed=300 + i)
    img = flakes(to_bgr(s).copy(), W, H, 13, 1000)
    return vignette(glow(img, u * 0.03, 0.32), 0.30)


def church(ctx, x, y, w, u):
    h = w * 0.40
    quad(ctx, [(x - w * 0.18, y - h), (x + w * 0.42, y - h), (x + w * 0.42, y), (x - w * 0.18, y)], (0x7d, 0x86, 0xc0))
    quad(ctx, [(x - w * 0.18, y - h), (x - w * 0.02, y - h * 1.55), (x + w * 0.36, y - h * 1.55), (x + w * 0.46, y - h)], (0xdd, 0xe6, 0xff))
    quad(ctx, [(x - w * 0.34, y - h * 1.7), (x - w * 0.10, y - h * 1.7), (x - w * 0.10, y), (x - w * 0.34, y)], (0x94, 0x9c, 0xd2))
    quad(ctx, [(x - w * 0.38, y - h * 1.7), (x - w * 0.22, y - h * 2.9), (x - w * 0.06, y - h * 1.7)], (0xe8, 0xee, 0xff))
    quad(ctx, [(x - w * 0.22, y - h * 2.9), (x - w * 0.06, y - h * 1.7), (x - w * 0.20, y - h * 1.7)], (0xa6, 0xb4, 0xe8))
    ctx.set_source_rgba(*c(GOLD)); ctx.set_line_width(w * 0.018)
    ctx.move_to(x - w * 0.22, y - h * 3.15); ctx.line_to(x - w * 0.22, y - h * 2.86)
    ctx.move_to(x - w * 0.265, y - h * 3.06); ctx.line_to(x - w * 0.175, y - h * 3.06); ctx.stroke()
    for wx in (-0.10, 0.06, 0.22):
        window(ctx, x + w * wx + w * 0.02, y - h * 0.74, w * 0.09, w * 0.16, u)
    window(ctx, x - w * 0.265, y - h * 1.45, w * 0.09, w * 0.12, u)


# ---------------------------------------------------------------- a big rig on a snowy highway
def draw_haul(W, H):
    s, ctx = surface(W, H)
    u = min(W, H)
    sky(ctx, W, H, (0x0a, 0x0e, 0x28), (0x2f, 0x35, 0x80), (0xb0, 0x74, 0xa8), 0.60)
    stars(ctx, W, H, 431, int(W * H / 6000), ymax=0.45, a=0.85)
    far_peaks(ctx, W, H, H * 0.58, u * 0.34, (0x3a, 0x42, 0x90), 81, 0.85)
    at1 = hill(ctx, W, H, H * 0.625, u * 0.018, 84, (0x8f, 0x9d, 0xe2), (0x4a, 0x58, 0xa6), 0.25)
    rng = np.random.default_rng(3)
    for i in range(int(W / u * 34)):
        x = rng.uniform(0, W)
        pine(ctx, x, at1(x) + u * 0.012, u * rng.uniform(0.08, 0.17), mix(PINE, (0x3a, 0x42, 0x90), 0.35), 0.75, seed=i)
    # snow field and the road, straight across with a dark, wet surface
    ry = H * 0.80
    hill(ctx, W, H, H * 0.70, u * 0.010, 88, (0xc2, 0xcf, 0xfd), (0x6a, 0x7a, 0xc4), 0.3)
    g = cairo.LinearGradient(0, ry - u * 0.02, 0, ry + u * 0.10)
    g.add_color_stop_rgba(0, *c((0x2a, 0x30, 0x5c))); g.add_color_stop_rgba(1, *c((0x16, 0x1a, 0x38)))
    ctx.set_source(g); ctx.rectangle(0, ry - u * 0.02, W, u * 0.12); ctx.fill()
    ctx.set_source_rgba(1, 1, 1, 0.6)
    for k in range(int(W / u * 9) + 2):
        x = k * u * 0.115
        quad(ctx, [(x, ry + u * 0.042), (x + u * 0.06, ry + u * 0.042), (x + u * 0.058, ry + u * 0.047), (x - u * 0.002, ry + u * 0.047)], GOLD, 0.7)
    # tyre tracks of blown snow
    for k in range(90):
        x = rng.uniform(0, W); yy = ry + rng.uniform(-0.012, 0.09) * u
        ctx.set_source_rgba(*c(SNOW, rng.uniform(0.04, 0.20))); ctx.set_line_width(u * rng.uniform(0.001, 0.004))
        ctx.move_to(x, yy); ctx.line_to(x + u * rng.uniform(0.05, 0.25), yy); ctx.stroke()
    truck(ctx, W * (0.66 if W > H * 1.3 else 0.58), ry + u * 0.030, u * (0.94 if W > H else 0.80), u)
    at3 = hill(ctx, W, H, H * 0.925, u * 0.012, 91, (0xe6, 0xec, 0xff), (0x66, 0x76, 0xc2), 0.6)
    for i, f in enumerate([0.015, 0.06, 0.12, 0.965]):
        pine(ctx, W * f, at3(W * f) + u * 0.03, u * (0.42 if i % 2 else 0.32), seed=400 + i)
    img = flakes(to_bgr(s).copy(), W, H, 17, 1300, 0.10)
    return vignette(glow(img, u * 0.03, 0.34), 0.32)


def truck(ctx, x, y, L, u):
    """A tractor and trailer heading right, trimmed with Christmas lights. (x, y): middle, wheels on y."""
    a = L / 100.0
    X = lambda v: x + (v - 52) * a                      # noqa: E731
    Y = lambda v: y - v * a                             # noqa: E731
    P = lambda pts: [(X(p), Y(q)) for p, q in pts]      # noqa: E731
    # its lights on the road
    s0 = cairo.LinearGradient(X(101), 0, X(150), 0)
    s0.add_color_stop_rgba(0, *c((0xff, 0xec, 0xc0), 0.55)); s0.add_color_stop_rgba(1, *c((0xff, 0xec, 0xc0), 0))
    ctx.set_source(s0)
    ctx.move_to(X(100.5), Y(7.5)); ctx.line_to(X(150), Y(13)); ctx.line_to(X(150), Y(-4)); ctx.line_to(X(100.5), Y(5)); ctx.close_path(); ctx.fill()
    ctx.set_source_rgba(0, 0, 0, 0.35); ctx.save(); ctx.translate(X(51), Y(0)); ctx.scale(1, 0.05); ctx.arc(0, 0, 53 * a, 0, 6.3); ctx.restore(); ctx.fill()
    # trailer
    g = cairo.LinearGradient(0, Y(29), 0, Y(6))
    g.add_color_stop_rgba(0, *c((0xf0, 0xf3, 0xff))); g.add_color_stop_rgba(1, *c((0x9a, 0xa8, 0xdc)))
    ctx.set_source(g); ctx.rectangle(X(0), Y(28.5), 68 * a, 21.5 * a); ctx.fill()
    ctx.set_source_rgba(0.2, 0.25, 0.5, 0.16); ctx.set_line_width(max(1, a * 0.18))
    for k in range(1, 23):
        ctx.move_to(X(k * 3), Y(28.3)); ctx.line_to(X(k * 3), Y(7.2)); ctx.stroke()
    quad(ctx, P([(0, 9.5), (68, 9.5), (68, 7), (0, 7)]), RED)
    # the Vertex mark on its side
    for col, *pts in mw.MARK:
        ctx.set_source_rgba(*c(col)); mw.mark_path(ctx, pts, X(34), Y(19.4), a * 0.235); ctx.fill()
    quad(ctx, P([(-0.4, 28.3), (68.4, 28.3), (67.6, 29.7), (50, 30.2), (31, 29.6), (12, 30.3), (0.4, 29.6)]), (0xf6, 0xf9, 0xff))
    quad(ctx, P([(0, 7), (68, 7), (68, 5.6), (0, 5.6)]), (0x1a, 0x1e, 0x3c))
    quad(ctx, P([(49, 5.6), (51, 5.6), (51, 1.4), (49, 1.4)]), (0x2a, 0x30, 0x58))
    # tractor: sleeper, cab, hood
    body = (0xb8, 0x22, 0x32)
    quad(ctx, P([(66, 6), (99.6, 6), (99.6, 3.2), (66, 3.2)]), (0x20, 0x24, 0x44))
    quad(ctx, P([(70.5, 6), (70.5, 27.5), (72.5, 30), (80.5, 27.8), (84, 24), (86.8, 17.2), (98.4, 15.3), (100.2, 13.0), (100.2, 6)]), body)
    quad(ctx, P([(70.5, 6), (100.2, 6), (100.2, 9.4), (70.5, 9.4)]), mix(body, (0, 0, 0), 0.30))
    quad(ctx, P([(70.5, 27.5), (72.5, 30), (80.5, 27.8), (84, 24), (80.6, 25.6), (72.4, 27.3)]), mix(body, (255, 255, 255), 0.30))
    quad(ctx, P([(79.8, 17.6), (79.8, 24.4), (83.0, 23.2), (85.6, 17.6)]), (0xff, 0xd0, 0x86), 0.92)
    quad(ctx, P([(73, 19.5), (73, 24.0), (77, 24.0), (77, 19.5)]), (0xff, 0xd0, 0x86), 0.75)
    ctx.set_source_rgba(0, 0, 0, 0.35); ctx.set_line_width(max(1, a * 0.25))
    ctx.rectangle(X(78.8), Y(25.4), 7.6 * a, 17.6 * a); ctx.stroke()
    # chrome: stack, grille, bumper, tank
    for q in (68.6,):
        g = cairo.LinearGradient(X(q), 0, X(q + 1.3), 0)
        g.add_color_stop_rgba(0, *c((0x7a, 0x86, 0xb8))); g.add_color_stop_rgba(0.4, *c((0xff, 0xff, 0xff))); g.add_color_stop_rgba(1, *c((0x6a, 0x76, 0xa8)))
        ctx.set_source(g); ctx.rectangle(X(q), Y(33), 1.3 * a, 26 * a); ctx.fill()
    quad(ctx, P([(99.2, 14.2), (100.9, 13.0), (100.9, 6.4), (99.2, 6.4)]), (0xd8, 0xe0, 0xff))
    quad(ctx, P([(95, 5.6), (101.6, 5.6), (101.6, 3.0), (95.5, 3.0)]), (0xc4, 0xce, 0xf4))
    quad(ctx, P([(76, 6.2), (86, 6.2), (86, 2.6), (76, 2.6)]), (0xc4, 0xce, 0xf4)); quad(ctx, P([(76, 4.0), (86, 4.0), (86, 2.6), (76, 2.6)]), (0x6a, 0x76, 0xa8))
    # snow on the hood and cab, a wreath on the grille
    quad(ctx, P([(86.4, 17.0), (98.4, 15.1), (99.6, 14.4), (98.6, 16.1), (93, 17.3), (87.2, 18.1)]), (0xf6, 0xf9, 0xff))
    quad(ctx, P([(70.4, 27.6), (72.5, 30), (80.4, 27.9), (79.6, 29.2), (75, 31.0), (71.4, 30.6)]), (0xf6, 0xf9, 0xff))
    ctx.set_source_rgba(*c(GREEN)); ctx.set_line_width(a * 0.9); ctx.arc(X(100.4), Y(10.2), a * 1.7, 0, 6.3); ctx.stroke()
    ctx.set_source_rgba(*c(RED)); ctx.arc(X(100.4), Y(8.5), a * 0.55, 0, 6.3); ctx.fill()
    # wheels
    for q in (6, 13.4, 71.5, 78.4 - 4.6 + 5.2, 93.2):
        r = 3.7 * a
        ctx.set_source_rgba(*c((0x0c, 0x0e, 0x1c))); ctx.arc(X(q), Y(3.5), r, 0, 6.3); ctx.fill()
        ctx.set_source_rgba(*c((0xb4, 0xc0, 0xec))); ctx.arc(X(q), Y(3.5), r * 0.52, 0, 6.3); ctx.fill()
        ctx.set_source_rgba(*c((0x4a, 0x55, 0x8c))); ctx.arc(X(q), Y(3.5), r * 0.26, 0, 6.3); ctx.fill()
    # Christmas lights round the trailer, marker lights, headlight
    pts = [(X(1.5 + 65 * i / 21), Y(27.0 - 1.0 * math.sin(math.pi * ((i / 21 * 6) % 1)))) for i in range(22)] + [(X(1.5 + 65 * i / 21), Y(8.3)) for i in range(22)]
    lights(ctx, pts, u, 0, 1.5)
    lights(ctx, [(X(73 + 2.2 * i), Y(29.6 - 0.45 * i)) for i in range(4)] + [(X(68.6 + 0.6), Y(31))], u, 0, 1.2, (WARM,))
    radial(ctx, X(100.6), Y(6.9), u * 0.10, (0xff, 0xee, 0xc8), 0.75)
    ctx.set_source_rgba(1, 1, 1, 1); ctx.arc(X(100.6), Y(6.9), a * 0.8, 0, 6.3); ctx.fill()
    lights(ctx, [(X(0.3), Y(10.8)), (X(0.3), Y(8.0))], u, 0, 1.6, (RED,))


# ---------------------------------------------------------------- glass baubles with the Vertex mark
def draw_baubles(W, H):
    s, ctx = surface(W, H)
    u = min(W, H)
    sky(ctx, W, H, (0x1b, 0x0d, 0x26), (0x12, 0x11, 0x34), INK, 0.5)
    radial(ctx, W * 0.72, H * 0.42, u * 0.95, (0x6a, 0x18, 0x32), 0.55)
    radial(ctx, W * 0.30, H * 0.70, u * 0.8, (0x10, 0x4a, 0x3c), 0.50)
    rng = np.random.default_rng(20)
    for i in range(int(120 * W / u / 2.4)):                   # out-of-focus fairy lights
        x, y, r = rng.uniform(0, W), rng.uniform(0, H), u * rng.uniform(0.010, 0.045)
        col = [RED, GOLD, GREEN, WARM, LIGHT][rng.integers(0, 5)]
        ctx.set_source_rgba(*c(col, rng.uniform(0.05, 0.20))); ctx.arc(x, y, r, 0, 6.3); ctx.fill()
    img = soft(to_bgr(s), u * 0.010)
    s, ctx = surface(W, H)
    # a pine branch along the top
    for i in range(int(520 * W / u / 2.4)):
        x = rng.uniform(-0.02, 1.02) * W
        y = u * (0.035 + 0.035 * math.sin(x / u * 2.2)) + rng.uniform(-0.03, 0.02) * u
        a, ln = rng.uniform(0.15, math.pi - 0.15), u * rng.uniform(0.05, 0.12)
        ctx.set_source_rgba(*c(mix((0x12, 0x3c, 0x34), (0x3c, 0x8c, 0x6a), rng.random()), 0.95)); ctx.set_line_width(u * rng.uniform(0.0025, 0.0050))
        ctx.move_to(x, y); ctx.line_to(x + ln * math.cos(a), y + ln * math.sin(a)); ctx.stroke()
        if rng.random() < 0.22:
            ctx.set_source_rgba(*c(SNOW, 0.8)); ctx.set_line_width(u * 0.004); ctx.move_to(x, y); ctx.line_to(x + ln * 0.5 * math.cos(a), y + ln * 0.5 * math.sin(a)); ctx.stroke()
    if W > H * 1.3:
        spots = [(0.63, 0.52, 0.190, (0x5b, 0x8c, 0xff), True), (0.47, 0.36, 0.095, RED, False), (0.79, 0.35, 0.115, GOLD, False), (0.90, 0.60, 0.085, GREEN, False), (0.33, 0.55, 0.075, VIOLET, False), (0.20, 0.33, 0.060, GOLD, False)]
    else:
        spots = [(0.52, 0.44, 0.230, (0x5b, 0x8c, 0xff), True), (0.20, 0.27, 0.105, RED, False), (0.82, 0.24, 0.120, GOLD, False), (0.80, 0.66, 0.095, GREEN, False), (0.22, 0.62, 0.080, VIOLET, False)]
    for px, py, pr, col, marked in spots:
        x, y, r = W * px, H * py, u * pr
        ctx.set_source_rgba(*c(GOLD, 0.75)); ctx.set_line_width(u * 0.0022); ctx.move_to(x, u * 0.03); ctx.line_to(x, y - r * 1.18); ctx.stroke()
        quad(ctx, [(x - r * 0.15, y - r * 0.94), (x + r * 0.15, y - r * 0.94), (x + r * 0.12, y - r * 1.14), (x - r * 0.12, y - r * 1.14)], GOLD)
        ctx.set_source_rgba(*c(GOLD)); ctx.set_line_width(r * 0.03); ctx.arc(x, y - r * 1.19, r * 0.06, 0, 6.3); ctx.stroke()
        g = cairo.RadialGradient(x - r * 0.35, y - r * 0.4, r * 0.05, x, y, r)
        g.add_color_stop_rgba(0, *c(mix(col, (255, 255, 255), 0.55))); g.add_color_stop_rgba(0.35, *c(col)); g.add_color_stop_rgba(1, *c(mix(col, INK, 0.72)))
        ctx.set_source(g); ctx.arc(x, y, r, 0, 2 * math.pi); ctx.fill()
        if marked:
            for mc, *pts in mw.MARK:
                ctx.set_source_rgba(*c(mix(mc, (255, 255, 255), 0.45), 0.95)); mw.mark_path(ctx, pts, x, y + r * 0.06, r / 46); ctx.fill()
        else:
            ctx.save(); ctx.arc(x, y, r, 0, 6.3); ctx.clip()
            for k in (-1, 1):
                ctx.set_source_rgba(1, 1, 1, 0.28); ctx.set_line_width(r * 0.05)
                n = 8
                for i in range(n + 1):
                    p = (x - r + 2 * r * i / n, y + k * r * 0.16 + (r * 0.09 if i % 2 else -r * 0.09))
                    (ctx.move_to if i == 0 else ctx.line_to)(*p)
                ctx.stroke()
            ctx.restore()
        # rim light and a window's reflection
        g = cairo.LinearGradient(x + r, y + r, x, y); g.add_color_stop_rgba(0, *c(WARM, 0.75)); g.add_color_stop_rgba(0.55, *c(WARM, 0))
        ctx.set_source(g); ctx.set_line_width(r * 0.035); ctx.arc(x, y, r * 0.965, 0, 6.3); ctx.stroke()
        quad(ctx, [(x - r * 0.60, y - r * 0.50), (x - r * 0.38, y - r * 0.68), (x - r * 0.28, y - r * 0.44), (x - r * 0.50, y - r * 0.28)], (255, 255, 255), 0.45)
        radial(ctx, x, y - r * 1.04, r * 0.30, (255, 255, 255), 0.20)
    layer(img, s)
    img = flakes(img, W, H, 23, 500, 0.2)
    return vignette(glow(img, u * 0.03, 0.32), 0.42)


# ---------------------------------------------------------------- calm diagonal stripes
def draw_candy(W, H):
    s, ctx = surface(W, H)
    u = min(W, H)
    sky(ctx, W, H, (0x2a, 0x0c, 0x1a), (0x1c, 0x0c, 0x24), (0x0a, 0x0c, 0x1c), 0.5)
    img = to_bgr(s).copy()
    s, ctx = surface(W, H)
    ctx.translate(W * 0.62, H * 0.5)
    ctx.rotate(math.radians(-32))
    D = math.hypot(W, H)
    x, k = -D, 0
    widths = [0.150, 0.030, 0.060, 0.030]
    cols = [(0xc8, 0x26, 0x38), (0xf4, 0xf4, 0xff), (0x1f, 0x7a, 0x55), (0xf4, 0xf4, 0xff)]
    while x < D:
        w = widths[k % 4] * u
        g = cairo.LinearGradient(x, 0, x + w, 0)
        col = cols[k % 4]
        g.add_color_stop_rgba(0, *c(mix(col, (255, 255, 255), 0.28))); g.add_color_stop_rgba(0.25, *c(col)); g.add_color_stop_rgba(1, *c(mix(col, INK, 0.55)))
        ctx.set_source(g); ctx.rectangle(x, -D, w, 2 * D); ctx.fill()
        x += w + (0.016 * u if k % 4 != 3 else 0.10 * u)
        k += 1
    layer(img, s)
    # deep shade on the left, where the icons are, and at the edges
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    d = np.clip((xx / W - 0.10) / (0.75 if W > H else 1.1), 0, 1) ** 1.3 * np.clip(1.15 - np.abs(yy / H - 0.5) * 0.9, 0, 1)
    img = (img.astype(np.float32) * (0.10 + 0.72 * d)[:, :, None]).astype(np.uint8)
    img = flakes(img, W, H, 29, 500, 0.25)
    return vignette(glow(img, u * 0.05, 0.30), 0.45)


mw.WALLPAPERS = WALLPAPERS
mw.DRAW = {"VertexCabin": draw_cabin, "VertexTree": draw_tree, "VertexVillage": draw_village, "VertexWinterHaul": draw_haul, "VertexBaubles": draw_baubles, "VertexCandyCane": draw_candy}

if __name__ == "__main__":
    mw.main()
