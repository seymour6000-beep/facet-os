#!/usr/bin/env python3
"""Vertex OS 3.9.0: Nova Scotia and Amherst wallpapers.

Detailed drawn scenes (not photographs), made with the same tools as
tools/make_wallpapers.py and written in the same layout:

    python3 tools/make_wallpapers_ns.py [OUT_DIR] [--only NAME,...] [--sizes WxH,...]
"""
import json
import math
import os
import sys

import cairocffi as cairo
import cv2
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_wallpapers import (SIZES, c, mix, surface, to_bgr, glow, soft, grain,  # noqa: E402
                             vignette, radial, stars)


def rgb(h):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))


def sky(ctx, W, H, stops, y1=None):
    g = cairo.LinearGradient(0, 0, 0, y1 or H)
    for p, col in stops:
        g.add_color_stop_rgba(p, *c(rgb(col) if isinstance(col, str) else col))
    ctx.set_source(g)
    ctx.paint()


def alpha_of(s):
    W, H = s.get_width(), s.get_height()
    return np.frombuffer(s.get_data(), np.uint8).reshape(H, s.get_stride() // 4, 4)[:, :W, 3]


def over(img, s):
    """Composite a premultiplied cairo layer over a BGR image."""
    W, H = s.get_width(), s.get_height()
    a = np.frombuffer(s.get_data(), np.uint8).reshape(H, s.get_stride() // 4, 4)[:, :W]
    af = a[:, :, 3:4].astype(np.float32) / 255
    return (img.astype(np.float32) * (1 - af) + a[:, :, :3].astype(np.float32)).clip(0, 255).astype(np.uint8)


def layer(W, H):
    s, ctx = surface(W, H)
    ctx.set_operator(cairo.OPERATOR_CLEAR)
    ctx.paint()
    ctx.set_operator(cairo.OPERATOR_OVER)
    return s, ctx


def clouds(W, H, seed, y0, y1, col, alpha, count=60, flat=0.35):
    """Soft, layered clouds: many blurred ellipses."""
    s, ctx = layer(W, H)
    rng = np.random.default_rng(seed)
    u = min(W, H)
    for _ in range(count * 3):
        cx = rng.uniform(-0.1, 1.1) * W
        cy = rng.uniform(y0, y1) * H
        rx = rng.uniform(0.06, 0.22) * u * (W / H) ** 0.5
        ctx.save()
        ctx.translate(cx, cy)
        ctx.scale(1, flat)
        radial(ctx, 0, 0, rx, col, alpha * 0.45 * rng.uniform(0.3, 1.0))
        ctx.restore()
    img = to_bgr(s)
    return soft(img, u * 0.03), alpha_of(s)


def water(img, hz, tint, strength=0.6, ripple=1.0, u=None):
    """Mirror everything above the waterline into a rippled, tinted sea."""
    H, W = img.shape[:2]
    u = u or min(W, H)
    hzi = int(hz)
    depth = H - hzi
    src = img[max(0, hzi - depth):hzi][::-1]
    if src.shape[0] < depth:
        src = np.vstack([src, np.repeat(src[-1:], depth - src.shape[0], 0)])
    ys = np.arange(depth, dtype=np.float32)
    xs = np.arange(W, dtype=np.float32)
    mx, my = np.meshgrid(xs, ys)
    wob = (np.sin(my * (0.35 + my / depth * 0.15) + np.sin(mx / (u * 0.05)) * 2.0) * (1.5 + my * 0.025) * ripple).astype(np.float32)
    refl = cv2.remap(np.ascontiguousarray(src), mx + wob, my + wob * 0.3, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT)
    refl = cv2.GaussianBlur(refl, (0, 0), max(1.0, u / 900))
    fade = (strength * (1 - ys / depth) ** 0.6 + 0.12).astype(np.float32)[:, None, None]
    t = np.array(tint[::-1], np.float32)
    img[hzi:] = (refl.astype(np.float32) * fade + t * (1 - fade)).clip(0, 255).astype(np.uint8)
    return img


def wave_glints(ctx, W, H, hz, seed, col, a, n=900):
    rng = np.random.default_rng(seed)
    u = min(W, H)
    for _ in range(n):
        t = rng.uniform(0, 1) ** 1.8
        y = hz + (H - hz) * t
        x = rng.uniform(0, W)
        w = u * (0.004 + 0.03 * t) * rng.uniform(0.4, 1.4)
        ctx.set_source_rgba(*c(col, a * (0.3 + 0.7 * rng.random()) * (1 - 0.5 * t)))
        ctx.rectangle(x, y, w, max(1.0, u * 0.0012 * (1 + 2 * t)))
        ctx.fill()


# ---------------------------------------------------------------- buildings
SANDSTONE = [rgb("#8a3b2a"), rgb("#9c4630"), rgb("#7a3326"), rgb("#a3533a"), rgb("#6e2e22")]


def sandstone_block(ctx, x, base, w, h, rng, lit, night, u, style=0):
    """One Victorian red-sandstone building, front-on: cornice, arched
    windows, storefront. `lit` 0..1 is how much the windows glow."""
    body = SANDSTONE[rng.integers(len(SANDSTONE))]
    dark = night
    bodyc = mix(body, (8, 8, 16), 0.80 if dark else 0.15)
    ctx.set_source_rgba(*c(bodyc))
    ctx.rectangle(x, base - h, w, h)
    ctx.fill()
    # stone courses
    ctx.set_line_width(max(0.6, u / 2600))
    ctx.set_source_rgba(0, 0, 0, 0.18)
    yy = base - h
    while yy < base:
        ctx.move_to(x, yy)
        ctx.line_to(x + w, yy)
        ctx.stroke()
        yy += u * 0.012
    # cornice
    cor = mix(bodyc, (255, 240, 220), 0.12 if not dark else 0.05)
    ctx.set_source_rgba(*c(cor))
    ctx.rectangle(x - u * 0.004, base - h - u * 0.012, w + u * 0.008, u * 0.016)
    ctx.fill()
    for k in range(int(w / (u * 0.012))):
        ctx.rectangle(x + k * u * 0.012, base - h + u * 0.004, u * 0.005, u * 0.006)
        ctx.fill()
    if style == 1:  # a peaked parapet with a date stone
        ctx.move_to(x + w * 0.3, base - h - u * 0.012)
        ctx.line_to(x + w * 0.5, base - h - u * 0.04)
        ctx.line_to(x + w * 0.7, base - h - u * 0.012)
        ctx.close_path()
        ctx.fill()
    # windows: floors above the storefront
    floors = max(1, int((h - u * 0.09) / (u * 0.075)))
    cols = max(2, int(w / (u * 0.05)))
    ww = w / cols * 0.48
    for f in range(floors):
        fy = base - u * 0.09 - (f + 1) * (h - u * 0.09) / (floors + 0.3)
        wh = u * 0.045
        for k in range(cols):
            wx = x + (k + 0.5) * w / cols - ww / 2
            on = rng.random() < lit
            if on:
                gl = mix(rgb("#ffcf7a"), rgb("#ffe9b8"), rng.random())
                ctx.set_source_rgba(*c(gl, 0.95))
            else:
                ctx.set_source_rgba(*c(mix((20, 26, 40), (120, 140, 170), 0.05 if dark else 0.45)))
            # arched top
            ctx.move_to(wx, fy + wh)
            ctx.line_to(wx, fy + ww / 2)
            ctx.arc(wx + ww / 2, fy + ww / 2, ww / 2, math.pi, 0)
            ctx.line_to(wx + ww, fy + wh)
            ctx.close_path()
            ctx.fill()
            # sill and arch stone
            ctx.set_source_rgba(*c(cor, 0.9))
            ctx.rectangle(wx - u * 0.002, fy + wh, ww + u * 0.004, u * 0.004)
            ctx.fill()
            ctx.set_line_width(u * 0.003)
            ctx.arc(wx + ww / 2, fy + ww / 2, ww / 2 + u * 0.002, math.pi, 0)
            ctx.stroke()
            if on:
                ctx.set_source_rgba(0, 0, 0, 0.35)
                ctx.set_line_width(max(0.8, u / 1800))
                ctx.move_to(wx + ww / 2, fy + ww * 0.2)
                ctx.line_to(wx + ww / 2, fy + wh)
                ctx.stroke()
    # storefront
    sf = u * 0.07
    ctx.set_source_rgba(*c(mix(bodyc, (10, 12, 20), 0.5)))
    ctx.rectangle(x, base - sf - u * 0.012, w, u * 0.012)
    ctx.fill()
    shop = rng.random() < (0.85 if night else 0.3)
    glass = mix(rgb("#ffd890"), rgb("#fff3d6"), 0.4) if shop and night else mix((40, 50, 70), (150, 170, 200), 0.1 if dark else 0.55)
    ctx.set_source_rgba(*c(glass, 0.95))
    ctx.rectangle(x + w * 0.06, base - sf, w * 0.6, sf * 0.86)
    ctx.fill()
    ctx.set_source_rgba(*c(mix(bodyc, (0, 0, 0), 0.5)))
    ctx.rectangle(x + w * 0.72, base - sf, w * 0.18, sf * 0.95)   # door
    ctx.fill()
    # awning
    aw = [rgb("#1e3a5f"), rgb("#5a1d1d"), rgb("#2f4f3a"), rgb("#3b2f5a")][rng.integers(4)]
    ctx.set_source_rgba(*c(mix(aw, (0, 0, 0), 0.6 if dark else 0.0)))
    ctx.move_to(x + w * 0.04, base - sf - u * 0.004)
    ctx.line_to(x + w * 0.68, base - sf - u * 0.004)
    ctx.line_to(x + w * 0.71, base - sf + u * 0.02)
    ctx.line_to(x + w * 0.01, base - sf + u * 0.02)
    ctx.close_path()
    ctx.fill()
    return shop


def street_lamp(ctx, x, base, h, u, on):
    ctx.set_source_rgba(0.05, 0.05, 0.07, 1)
    ctx.set_line_width(u * 0.004)
    ctx.move_to(x, base)
    ctx.line_to(x, base - h)
    ctx.stroke()
    ctx.rectangle(x - u * 0.008, base - h - u * 0.022, u * 0.016, u * 0.022)
    ctx.fill()
    if on:
        radial(ctx, x, base - h - u * 0.011, u * 0.07, rgb("#ffcf86"), 0.45)
        radial(ctx, x, base - h - u * 0.011, u * 0.012, rgb("#fff4dc"), 1.0)




def hills(ctx, W, H, seed, y, amp, rough, col, n=80, top=None):
    """A ridge line filled to the bottom. Returns the crest points."""
    rng = np.random.default_rng(seed)
    xs = np.linspace(-0.05 * W, 1.05 * W, n)
    ys = np.zeros(n)
    for k, (f, a) in enumerate([(1.3, 1.0), (3.1, 0.45), (7.7, 0.18), (17.0, 0.07)]):
        ph = rng.uniform(0, 6.28)
        ys += a * np.sin(xs / W * f * math.pi + ph)
    ys = y - amp * ys / 1.7 + rng.normal(0, rough, n)
    pts = list(zip(xs, ys))
    ctx.move_to(-10, H + 10)
    for p in pts:
        ctx.line_to(*p)
    ctx.line_to(W + 10, H + 10)
    ctx.close_path()
    if top is not None:
        g = cairo.LinearGradient(0, ys.min(), 0, ys.max() + amp * 2)
        g.add_color_stop_rgba(0, *c(top))
        g.add_color_stop_rgba(1, *c(col))
        ctx.set_source(g)
    else:
        ctx.set_source_rgba(*c(col))
    ctx.fill()
    return pts


def foliage(ctx, pts, W, H, seed, cols, depth, size, density=1.0, a=0.9):
    """Tree crowns scattered below a crest line (autumn woods, spruce)."""
    rng = np.random.default_rng(seed)
    xs = np.array([p[0] for p in pts])
    ys = np.array([p[1] for p in pts])
    x0, x1 = max(0, xs.min()), min(W, xs.max())
    n = int((x1 - x0) / size * depth / size * 0.9 * density)
    for _ in range(n):
        x = rng.uniform(x0, x1)
        top = np.interp(x, xs, ys)
        y = top + rng.uniform(0, 1) ** 1.3 * depth
        col = cols[rng.integers(len(cols))]
        shade = 0.75 + 0.35 * rng.random() - 0.3 * (y - top) / depth
        r = size * rng.uniform(0.6, 1.3)
        ctx.set_source_rgba(*c(mix((0, 0, 0), col, max(0.2, min(1.1, shade))), a))
        ctx.arc(x, y, r, 0, 2 * math.pi)
        ctx.fill()


def spruce(ctx, x, base, h, col):
    w = h * 0.36
    ctx.set_source_rgba(*c(col))
    ctx.move_to(x, base - h)
    for k in range(5):
        t = (k + 1) / 5
        ctx.line_to(x + w * t * 0.5, base - h + h * t * 0.9)
        ctx.line_to(x + w * t * 0.28, base - h + h * t * 0.9)
    ctx.line_to(x + w * 0.05, base)
    ctx.line_to(x - w * 0.05, base)
    for k in range(4, -1, -1):
        t = (k + 1) / 5
        ctx.line_to(x - w * t * 0.28, base - h + h * t * 0.9)
        ctx.line_to(x - w * t * 0.5, base - h + h * t * 0.9)
    ctx.close_path()
    ctx.fill()


def finish(img, u, bloom=0.2, vig=0.3):
    img = glow(img, u * 0.03, bloom)
    return vignette(img, vig)


# ================================================================ Nova Scotia
def draw_peggys(W, H):
    """Peggy's Cove at sunset: granite, the white lighthouse, the open sea."""
    u = min(W, H)
    wide = W / H > 1.3
    hz = H * (0.58 if wide else 0.5)
    s, ctx = surface(W, H)
    sky(ctx, W, H, [(0, "#1b1f4a"), (0.35, "#4b3a7a"), (0.62, "#d9766a"), (0.85, "#ffb36b"), (1, "#ffd59a")], hz)
    sunx = W * (0.30 if wide else 0.35)
    radial(ctx, sunx, hz - u * 0.03, u * 0.5, rgb("#ffb070"), 0.55)
    radial(ctx, sunx, hz - u * 0.03, u * 0.035, rgb("#fff1d0"), 1.0)
    img = to_bgr(s).copy()
    cl, _ = clouds(W, H, 3, 0.08, 0.42, rgb("#ff9a7a"), 0.55, 70)
    img = cv2.add(img, cl)
    img = water(img, hz, rgb("#2a2550"), 0.75, 0.8, u)
    s, ctx = layer(W, H)
    wave_glints(ctx, W, H, hz, 9, rgb("#ffd7a0"), 0.35, int(W * 0.6))
    img = cv2.add(img, soft(to_bgr(s), 1.5))

    # granite: big rounded boulders, foreground right
    s, ctx = layer(W, H)
    rng = np.random.default_rng(14)
    lx = W * (0.70 if wide else 0.62)
    rock_top = hz - u * 0.06
    for k in range(70):
        t = rng.uniform(0, 1)
        x = lx - u * 0.6 + t * (W - lx + u * 0.75) + rng.normal(0, u * 0.05)
        y = rock_top + (1 - math.exp(-((x - lx) / (u * 0.45)) ** 2)) * u * 0.12 + rng.uniform(0, u * 0.35)
        if x < W * 0.35 and y < hz + u * 0.15:
            continue
        rx, ry = rng.uniform(0.05, 0.16) * u, rng.uniform(0.03, 0.09) * u
        g = cairo.RadialGradient(-rx * 0.4, -rx * 0.6, 0, 0, 0, rx)
        base = mix(rgb("#6d6a70"), rgb("#8f8480"), rng.random())
        g.add_color_stop_rgba(0, *c(mix(base, rgb("#ffc890"), 0.35)))
        g.add_color_stop_rgba(0.55, *c(base))
        g.add_color_stop_rgba(1, *c(mix(base, (20, 18, 30), 0.65)))
        ctx.save()
        ctx.translate(x, y)
        ctx.scale(1, ry / rx)
        ctx.set_source(g)
        ctx.arc(0, 0, rx, 0, 2 * math.pi)
        ctx.fill()
        ctx.restore()
        # cracks and lichen speckles
        ctx.set_source_rgba(0, 0, 0, 0.25)
        ctx.set_line_width(max(0.8, u / 1500))
        ctx.move_to(x - rx * 0.5, y - ry * 0.2)
        ctx.line_to(x + rx * rng.uniform(-0.2, 0.4), y + ry * 0.5)
        ctx.stroke()
    # the dark foreground ledge
    ctx.move_to(0, H)
    ctx.line_to(0, H - u * 0.08)
    ctx.curve_to(W * 0.3, H - u * 0.11, W * 0.55, H - u * 0.16, W, H - u * 0.28)
    ctx.line_to(W, H)
    ctx.close_path()
    g = cairo.LinearGradient(0, H - u * 0.28, 0, H)
    g.add_color_stop_rgba(0, *c(rgb("#7a6a70")))
    g.add_color_stop_rgba(0.4, *c(rgb("#4a4048")))
    g.add_color_stop_rgba(1, *c(rgb("#1a161e")))
    ctx.set_source(g)
    ctx.fill()

    # the lighthouse: white, octagonal taper, red lantern
    bx = lx + u * 0.04
    by = rock_top + u * 0.01
    th, bw, tw = u * 0.30, u * 0.075, u * 0.052
    g = cairo.LinearGradient(bx - bw / 2, 0, bx + bw / 2, 0)
    g.add_color_stop_rgba(0, *c(rgb("#ffe9d6")))
    g.add_color_stop_rgba(0.55, *c(rgb("#f3e4dc")))
    g.add_color_stop_rgba(1, *c(rgb("#8f8aa6")))
    ctx.set_source(g)
    ctx.move_to(bx - bw / 2, by)
    ctx.line_to(bx - tw / 2, by - th)
    ctx.line_to(bx + tw / 2, by - th)
    ctx.line_to(bx + bw / 2, by)
    ctx.close_path()
    ctx.fill()
    ctx.set_source_rgba(0, 0, 0, 0.08)
    ctx.set_line_width(u * 0.0015)
    for k in (-0.2, 0.2):
        ctx.move_to(bx + bw * k, by)
        ctx.line_to(bx + tw * k, by - th)
        ctx.stroke()
    # gallery, lantern, cap
    ctx.set_source_rgba(*c(rgb("#2a1a22")))
    ctx.rectangle(bx - tw * 0.72, by - th - u * 0.008, tw * 1.44, u * 0.01)
    ctx.fill()
    ctx.set_source_rgba(*c(rgb("#b3242c")))
    ctx.rectangle(bx - tw * 0.42, by - th - u * 0.05, tw * 0.84, u * 0.042)
    ctx.fill()
    ctx.set_source_rgba(*c(rgb("#ffe9a8"), 0.9))
    ctx.rectangle(bx - tw * 0.30, by - th - u * 0.045, tw * 0.6, u * 0.026)
    ctx.fill()
    ctx.set_source_rgba(*c(rgb("#8e1a22")))
    ctx.move_to(bx - tw * 0.5, by - th - u * 0.05)
    ctx.line_to(bx, by - th - u * 0.075)
    ctx.line_to(bx + tw * 0.5, by - th - u * 0.05)
    ctx.close_path()
    ctx.fill()
    # windows
    ctx.set_source_rgba(*c(rgb("#3a3048")))
    for k in range(3):
        ctx.rectangle(bx - u * 0.005, by - th * (0.3 + k * 0.25), u * 0.01, u * 0.016)
        ctx.fill()
    img = over(img, s)
    s, ctx = layer(W, H)
    radial(ctx, bx, by - th - u * 0.032, u * 0.07, rgb("#ffdf9a"), 0.5)
    img = cv2.add(img, to_bgr(s))
    return finish(img, u, 0.25, 0.3)


def draw_cabot(W, H):
    """Cabot Trail in autumn: coastal highlands, a winding road, the gulf."""
    u = min(W, H)
    wide = W / H > 1.3
    s, ctx = surface(W, H)
    hz = H * 0.40
    sky(ctx, W, H, [(0, "#5b7fb8"), (0.6, "#a9c4e0"), (1, "#f4dcc0")], hz)
    img = to_bgr(s).copy()
    cl, _ = clouds(W, H, 21, 0.05, 0.30, (255, 255, 255), 0.65, 50)
    img = cv2.add(img, cl)
    img = water(img, hz, rgb("#244a6e"), 0.55, 0.6, u)
    s, ctx = layer(W, H)
    wave_glints(ctx, W, H, hz, 22, (255, 255, 255), 0.25, int(W * 0.4))
    img = cv2.add(img, soft(to_bgr(s), 1.2))

    s, ctx = layer(W, H)
    # far headland (blue haze), mid highlands, near slope
    # a far headland across the water, to the right
    ctx.move_to(W * 0.45, H * 0.40)
    ctx.curve_to(W * 0.6, H * 0.36, W * 0.8, H * 0.31, W * 1.05, H * 0.30)
    ctx.line_to(W * 1.05, H * 0.41)
    ctx.close_path()
    ctx.set_source_rgba(*c(rgb("#7086ac")))
    ctx.fill()
    # the highlands rise from the right down to the sea on the left
    rng = np.random.default_rng(32)
    xs = np.linspace(-0.05 * W, 1.05 * W, 120)
    t_ = np.clip(xs / W, 0, 1)
    crest = H * 0.34 + t_ ** 1.3 * -H * 0.04 + (1 - t_) ** 2 * H * 0.36 + np.sin(xs / W * 7.1) * u * 0.02 + rng.normal(0, u * 0.002, len(xs))
    mid = list(zip(xs, crest))
    ctx.move_to(-10, H + 10)
    for p in mid:
        ctx.line_to(*p)
    ctx.line_to(W + 10, H + 10)
    ctx.close_path()
    ctx.set_source_rgba(*c(rgb("#5a3a22")))
    ctx.fill()
    autumn = [rgb("#d1491c"), rgb("#e8a02a"), rgb("#b3261e"), rgb("#f0c040"), rgb("#7a8a2a"), rgb("#2f4a2a"), rgb("#c96a1c")]
    foliage(ctx, mid, W, H, 33, autumn, H * 0.75, u * 0.0065, 1.6)
    # the road: a winding ribbon down the slope
    ctx.set_line_cap(cairo.LINE_CAP_ROUND)
    path = [(W * 1.02, H * 0.52), (W * 0.78, H * 0.50), (W * 0.62, H * 0.58), (W * 0.70, H * 0.70),
            (W * 0.48, H * 0.76), (W * 0.30, H * 0.86), (W * 0.36, H * 1.05)]
    for wdt, col in ((u * 0.035, rgb("#2a2620")), (u * 0.028, rgb("#4a4a50")), (u * 0.002, rgb("#f2d24a"))):
        ctx.set_line_width(wdt)
        ctx.set_source_rgba(*c(col))
        ctx.move_to(*path[0])
        for k in range(1, len(path) - 1):
            mx = (path[k][0] + path[k + 1][0]) / 2
            my = (path[k][1] + path[k + 1][1]) / 2
            ctx.curve_to(path[k][0], path[k][1], path[k][0], path[k][1], mx, my)
        ctx.line_to(*path[-1])
        ctx.stroke()
    # foreground trees overlapping the road edges
    near = [(x, H * 0.80 + math.sin(x / W * 9) * u * 0.03) for x in np.linspace(0, W, 40)]
    foliage(ctx, near, W, H, 34, autumn, H * 0.3, u * 0.014, 0.9)
    img = over(img, s)
    return finish(img, u, 0.12, 0.3)


def draw_capesplit(W, H):
    """Cape Split: green-topped cliffs and sea stacks over the Bay of Fundy."""
    u = min(W, H)
    hz = H * 0.62
    s, ctx = surface(W, H)
    sky(ctx, W, H, [(0, "#2d4a7a"), (0.5, "#8aa6c8"), (0.85, "#f2c890"), (1, "#f7deb0")], hz)
    radial(ctx, W * 0.82, hz - u * 0.12, u * 0.55, rgb("#ffcf8a"), 0.45)
    radial(ctx, W * 0.82, hz - u * 0.12, u * 0.03, rgb("#fff6e0"), 1.0)
    img = to_bgr(s).copy()
    cl, _ = clouds(W, H, 41, 0.06, 0.45, rgb("#ffe2c2"), 0.5, 60)
    img = cv2.add(img, cl)
    img = water(img, hz, rgb("#1f3a52"), 0.35, 1.2, u)
    s, ctx = layer(W, H)
    wave_glints(ctx, W, H, hz, 42, rgb("#ffe0b0"), 0.35, int(W * 0.5))
    img = cv2.add(img, soft(to_bgr(s), 1.5))

    s, ctx = layer(W, H)
    rng = np.random.default_rng(43)

    def cliff(x0, x1, top, sea, seed, lit):
        r = np.random.default_rng(seed)
        n = 40
        xs = np.linspace(x0, x1, n)
        tops = top + np.cumsum(r.normal(0, u * 0.004, n))
        # face: reddish basalt with vertical strata
        ctx.move_to(x0 - (sea - tops[0]) * 0.12, sea)
        for x, t in zip(xs, tops):
            ctx.line_to(x, t)
        ctx.curve_to(x1 + u * 0.01, tops[-1] + (sea - tops[-1]) * 0.3, x1 + u * 0.02, sea - u * 0.05, x1 + (sea - tops[-1]) * 0.25, sea)
        ctx.close_path()
        g = cairo.LinearGradient(x0, 0, x1, 0)
        g.add_color_stop_rgba(0, *c(mix(rgb("#5a4038"), rgb("#c08a62"), lit)))
        g.add_color_stop_rgba(1, *c(rgb("#3a2a2a")))
        ctx.set_source(g)
        ctx.fill()
        ctx.set_line_width(max(1.0, u / 1400))
        for k in range(int((x1 - x0) / (u * 0.008))):
            x = x0 + k * u * 0.008 + r.uniform(0, u * 0.004)
            t = np.interp(x, xs, tops)
            ctx.set_source_rgba(0, 0, 0, r.uniform(0.05, 0.2))
            ctx.move_to(x, t + u * 0.02)
            ctx.line_to(x + r.normal(0, u * 0.004), sea)
            ctx.stroke()
        # grassy, wooded top
        crest = list(zip(xs, tops))
        ctx.move_to(x0, tops[0] + u * 0.02)
        for x, t in crest:
            ctx.line_to(x, t - u * 0.004)
        for x, t in reversed(crest):
            ctx.line_to(x, t + u * 0.025)
        ctx.close_path()
        ctx.set_source_rgba(*c(rgb("#3f6b34")))
        ctx.fill()
        foliage(ctx, crest, W, H, seed + 1, [rgb("#2f5a2a"), rgb("#4a7a38"), rgb("#1f3f22")], u * 0.02, u * 0.006, 1.0)
        # white surf at the base
        ctx.set_source_rgba(1, 1, 1, 0.5)
        ctx.rectangle(x0, sea - u * 0.003, x1 - x0, u * 0.006)
        ctx.fill()

    wide = W / H > 1.3
    cliff(-W * 0.02, W * (0.42 if wide else 0.55), H * 0.26, hz + u * 0.01, 50, 0.7)
    cliff(W * (0.46 if wide else 0.60), W * (0.54 if wide else 0.70), H * 0.40, hz + u * 0.008, 60, 0.6)  # a sea stack
    cliff(W * (0.58 if wide else 0.74), W * (0.62 if wide else 0.80), H * 0.47, hz + u * 0.006, 70, 0.5)
    # meadow in the foreground where you'd stand
    near = hills(ctx, W, H, 80, H * 0.92, u * 0.03, 0.5, rgb("#1f3a1e"), 60, top=rgb("#4f7a3a"))
    foliage(ctx, near, W, H, 81, [rgb("#6f9a48"), rgb("#4f7a3a"), rgb("#c8b060")], u * 0.06, u * 0.004, 1.2, 0.7)
    img = over(img, s)
    return finish(img, u, 0.18, 0.3)


def draw_lunenburg(W, H):
    """Lunenburg harbour: painted wooden waterfront buildings and a schooner."""
    u = min(W, H)
    hz = H * 0.66
    s, ctx = surface(W, H)
    sky(ctx, W, H, [(0, "#3d6fae"), (0.7, "#9cc1e6"), (1, "#e9f0f2")], hz)
    img = to_bgr(s).copy()
    cl, _ = clouds(W, H, 51, 0.05, 0.35, (255, 255, 255), 0.7, 45)
    img = cv2.add(img, cl)
    s, ctx = layer(W, H)
    # the hill behind the town, with a few houses
    back = hills(ctx, W, H, 52, H * 0.44, u * 0.03, 0.3, rgb("#4a6a40"), 60, top=rgb("#6a8a58"))
    foliage(ctx, back, W, H, 53, [rgb("#3f6a38"), rgb("#557a40")], u * 0.06, u * 0.009, 0.6)
    # waterfront buildings: tall gabled wooden stores in Lunenburg colours
    colours = [rgb("#c0262d"), rgb("#e8b828"), rgb("#2a5fa8"), rgb("#c0262d"), rgb("#2f7a5a"), rgb("#d86a24"),
               rgb("#c0262d"), rgb("#f1e6c8"), rgb("#6a2a6a")]
    rng = np.random.default_rng(54)
    x = -u * 0.02
    k = 0
    while x < W:
        w = u * rng.uniform(0.13, 0.2)
        h = u * rng.uniform(0.16, 0.26)
        col = colours[k % len(colours)]
        base = hz + u * 0.005
        # body
        ctx.set_source_rgba(*c(col))
        ctx.rectangle(x, base - h, w, h)
        ctx.fill()
        # clapboard
        ctx.set_line_width(max(0.7, u / 2400))
        ctx.set_source_rgba(0, 0, 0, 0.12)
        yy = base - h
        while yy < base:
            ctx.move_to(x, yy)
            ctx.line_to(x + w, yy)
            ctx.stroke()
            yy += u * 0.006
        # gable roof (dark) with white trim
        ctx.set_source_rgba(*c(rgb("#2a2a30")))
        ctx.move_to(x - u * 0.006, base - h)
        ctx.line_to(x + w / 2, base - h - w * 0.45)
        ctx.line_to(x + w + u * 0.006, base - h)
        ctx.close_path()
        ctx.fill()
        ctx.set_source_rgba(*c(col))
        ctx.move_to(x + u * 0.01, base - h)
        ctx.line_to(x + w / 2, base - h - w * 0.45 + u * 0.012)
        ctx.line_to(x + w - u * 0.01, base - h)
        ctx.close_path()
        ctx.fill()
        ctx.set_source_rgba(1, 1, 1, 0.9)
        ctx.set_line_width(u * 0.003)
        ctx.move_to(x, base - h)
        ctx.line_to(x + w / 2, base - h - w * 0.45 + u * 0.004)
        ctx.line_to(x + w, base - h)
        ctx.stroke()
        ctx.rectangle(x, base - h, u * 0.004, h)
        ctx.rectangle(x + w - u * 0.004, base - h, u * 0.004, h)
        ctx.fill()
        # windows in white frames, plus a loft door in the gable
        for fl in range(2):
            for cc in range(3):
                wx = x + w * (0.18 + cc * 0.27)
                wy = base - h * (0.42 + fl * 0.38)
                ctx.set_source_rgba(1, 1, 1, 0.95)
                ctx.rectangle(wx - u * 0.002, wy - u * 0.002, u * 0.026, u * 0.036)
                ctx.fill()
                ctx.set_source_rgba(*c(rgb("#24324a")))
                ctx.rectangle(wx, wy, u * 0.022, u * 0.032)
                ctx.fill()
        ctx.set_source_rgba(1, 1, 1, 0.95)
        ctx.rectangle(x + w / 2 - u * 0.012, base - h - w * 0.2, u * 0.024, w * 0.18)
        ctx.fill()
        # wharf pilings
        ctx.set_source_rgba(*c(rgb("#3a2e24")))
        ctx.rectangle(x, base, w, u * 0.012)
        ctx.fill()
        x += w + u * rng.uniform(0.005, 0.02)
        k += 1
    img = over(img, s)
    img = water(img, hz + u * 0.017, rgb("#1e3e5a"), 0.75, 0.9, u)
    # a two-masted schooner at the wharf
    s, ctx = layer(W, H)
    sx = W * (0.62 if W / H > 1.3 else 0.5)
    sy = hz + u * 0.07
    L = u * 0.42
    ctx.set_source_rgba(*c(rgb("#141418")))
    ctx.move_to(sx - L * 0.5, sy - L * 0.06)
    ctx.line_to(sx + L * 0.55, sy - L * 0.08)
    ctx.curve_to(sx + L * 0.4, sy + L * 0.02, sx - L * 0.35, sy + L * 0.03, sx - L * 0.5, sy - L * 0.06)
    ctx.fill()
    ctx.set_source_rgba(*c(rgb("#8a1c1c")))
    ctx.rectangle(sx - L * 0.45, sy - L * 0.012, L * 0.9, L * 0.008)
    ctx.fill()
    ctx.set_source_rgba(*c(rgb("#c9a070")))
    ctx.set_line_width(u * 0.004)
    for mx, mh in ((-0.12, 0.85), (0.18, 0.95)):
        ctx.move_to(sx + L * mx, sy - L * 0.06)
        ctx.line_to(sx + L * mx, sy - L * mh)
        ctx.stroke()
    ctx.set_source_rgba(0.1, 0.1, 0.1, 0.6)
    ctx.set_line_width(max(0.8, u / 1500))
    ctx.move_to(sx + L * 0.55, sy - L * 0.08)
    ctx.line_to(sx + L * 0.18, sy - L * 0.95)
    ctx.line_to(sx - L * 0.12, sy - L * 0.85)
    ctx.line_to(sx - L * 0.5, sy - L * 0.06)
    ctx.stroke()
    img = over(img, s)
    return finish(img, u, 0.08, 0.25)


# ================================================================ Amherst
def amherst_street(W, H, night=0.0, snow=False):
    """Victoria Street, Amherst: a row of red sandstone buildings, front-on."""
    u = min(W, H)
    base = H * 0.80
    s, ctx = surface(W, H)
    if night > 0.5:
        sky(ctx, W, H, [(0, "#0a1030"), (0.6, "#243a7a"), (1, "#5a6aa8")], base)
    else:
        sky(ctx, W, H, [(0, "#1c2c66"), (0.55, "#6a6aaa"), (0.85, "#f09a72"), (1, "#ffc890")], base)
    if snow:
        sky(ctx, W, H, [(0, "#141c3c"), (0.7, "#3a4a7a"), (1, "#7a86b0")], base)
    img = to_bgr(s).copy()
    s, ctx = layer(W, H)
    rng = np.random.default_rng(91 if not snow else 92)
    x = -u * 0.03
    k = 0
    while x < W:
        w = u * rng.uniform(0.2, 0.32)
        h = u * rng.uniform(0.32, 0.5)
        sandstone_block(ctx, x, base, w, h, rng, 0.75 if night > 0.5 else 0.45, night > 0.5, u, k % 3 == 1)
        if snow:
            ctx.set_source_rgba(0.93, 0.95, 1.0, 1)
            ctx.rectangle(x - u * 0.004, base - h - u * 0.018, w + u * 0.008, u * 0.008)
            ctx.fill()
        x += w + u * 0.003
        k += 1
    # sidewalk and road
    ctx.set_source_rgba(*c(rgb("#3a3a44") if not snow else rgb("#c8d0e4")))
    ctx.rectangle(0, base, W, u * 0.03)
    ctx.fill()
    g = cairo.LinearGradient(0, base + u * 0.03, 0, H)
    if snow:
        g.add_color_stop_rgba(0, *c(rgb("#5a6488")))
        g.add_color_stop_rgba(1, *c(rgb("#a8b2cc")))
    else:
        g.add_color_stop_rgba(0, *c(rgb("#1a1a22")))
        g.add_color_stop_rgba(1, *c(rgb("#2a2a34")))
    ctx.set_source(g)
    ctx.rectangle(0, base + u * 0.03, W, H)
    ctx.fill()
    if snow:
        for tx in (0.2, 0.26, 0.62, 0.68):
            ctx.set_source_rgba(*c(rgb("#2e3450"), 0.55))
            ctx.move_to(W * tx, base + u * 0.03)
            ctx.line_to(W * (tx + (tx - 0.44) * 1.6), H)
            ctx.line_to(W * (tx + (tx - 0.44) * 1.6) + u * 0.09, H)
            ctx.line_to(W * tx + u * 0.02, base + u * 0.03)
            ctx.close_path()
            ctx.fill()
    for lx in np.arange(W * 0.08, W, u * 0.55):
        street_lamp(ctx, lx, base + u * 0.01, u * 0.22, u, True)
    img = over(img, s)
    if not snow:
        # wet road: reflect the street
        img = water(img, base + u * 0.03, rgb("#16161e"), 0.28, 0.9, u)
    return img, base


def draw_amherst_downtown(W, H):
    u = min(W, H)
    img, base = amherst_street(W, H, night=0.0)
    return finish(img, u, 0.3, 0.35)


def draw_amherst_winter(W, H):
    u = min(W, H)
    img, base = amherst_street(W, H, night=1.0, snow=True)
    # falling snow
    s, ctx = layer(W, H)
    rng = np.random.default_rng(93)
    for _ in range(int(W * H / 900)):
        x, y = rng.uniform(0, W), rng.uniform(0, H)
        r = u * rng.choice([0.0012, 0.0018, 0.0026, 0.004], p=[0.5, 0.3, 0.15, 0.05])
        ctx.set_source_rgba(1, 1, 1, rng.uniform(0.35, 0.9))
        ctx.arc(x, y, r, 0, 2 * math.pi)
        ctx.fill()
    img = over(img, s)
    return finish(img, u, 0.35, 0.35)


def draw_tantramar(W, H):
    """The Tantramar Marsh at sunrise: dykelands, old hay barns, mist."""
    u = min(W, H)
    hz = H * 0.60
    s, ctx = surface(W, H)
    sky(ctx, W, H, [(0, "#2a3a74"), (0.45, "#8a7aaa"), (0.78, "#f4a070"), (1, "#ffd8a0")], hz)
    radial(ctx, W * 0.65, hz, u * 0.7, rgb("#ffb070"), 0.5)
    radial(ctx, W * 0.65, hz - u * 0.01, u * 0.04, rgb("#fff1d0"), 1.0)
    img = to_bgr(s).copy()
    cl, _ = clouds(W, H, 61, 0.08, 0.40, rgb("#ffb8a0"), 0.45, 55, 0.22)
    img = cv2.add(img, cl)
    s, ctx = layer(W, H)
    # distant ridge (low, blue)
    hills(ctx, W, H, 62, hz - u * 0.012, u * 0.01, 0.2, rgb("#6a6a9a"), 50)
    # flat marsh: bands of grass, golden in the low light
    g = cairo.LinearGradient(0, hz, 0, H)
    g.add_color_stop_rgba(0, *c(rgb("#b08a5a")))
    g.add_color_stop_rgba(0.3, *c(rgb("#8a7a40")))
    g.add_color_stop_rgba(1, *c(rgb("#3a3a1e")))
    ctx.set_source(g)
    ctx.rectangle(0, hz, W, H - hz)
    ctx.fill()
    rng = np.random.default_rng(63)
    # dyke line and a creek
    ctx.set_source_rgba(*c(rgb("#5a5030")))
    ctx.move_to(0, hz + u * 0.05)
    ctx.curve_to(W * 0.3, hz + u * 0.04, W * 0.6, hz + u * 0.07, W, hz + u * 0.05)
    ctx.line_to(W, hz + u * 0.06)
    ctx.curve_to(W * 0.6, hz + u * 0.08, W * 0.3, hz + u * 0.05, 0, hz + u * 0.06)
    ctx.close_path()
    ctx.fill()
    # grass strokes
    for _ in range(int(W * 2.2)):
        x = rng.uniform(0, W)
        y = hz + (H - hz) * rng.uniform(0.05, 1) ** 0.8
        h = u * (0.004 + 0.03 * (y - hz) / (H - hz)) * rng.uniform(0.5, 1.4)
        ctx.set_source_rgba(*c(mix(rgb("#6a5a2a"), rgb("#e0b870"), rng.random()), 0.5))
        ctx.set_line_width(max(0.6, u / 1800))
        ctx.move_to(x, y)
        ctx.line_to(x + rng.normal(0, h * 0.2), y - h)
        ctx.stroke()
    # old weathered hay barns scattered on the marsh
    for bx, by, sc in ((0.16, 0.14, 1.9), (0.40, 0.05, 0.8), (0.78, 0.08, 1.1), (0.92, 0.03, 0.5)):
        x, y, bw = W * bx, hz + u * by, u * 0.08 * sc
        bh = bw * 0.55
        ctx.set_source_rgba(*c(rgb("#4a3a34")))
        ctx.rectangle(x, y - bh, bw, bh)
        ctx.fill()
        ctx.set_source_rgba(*c(rgb("#2a2224")))
        ctx.move_to(x - bw * 0.06, y - bh)
        ctx.line_to(x + bw / 2, y - bh - bw * 0.38)
        ctx.line_to(x + bw * 1.06, y - bh)
        ctx.close_path()
        ctx.fill()
        ctx.set_source_rgba(*c(rgb("#f0a060"), 0.35))
        ctx.rectangle(x + bw * 0.7, y - bh, bw * 0.3, bh)
        ctx.fill()
    img = over(img, s)
    # morning mist low over the marsh
    s, ctx = layer(W, H)
    for k in range(40):
        x = rng.uniform(-0.1, 1.1) * W
        y = hz + u * rng.uniform(0.0, 0.08)
        ctx.save()
        ctx.translate(x, y)
        ctx.scale(1, 0.18)
        radial(ctx, 0, 0, u * rng.uniform(0.15, 0.4), rgb("#ffe0c8"), 0.25)
        ctx.restore()
    img = cv2.add(img, soft(to_bgr(s), u * 0.01))
    return finish(img, u, 0.25, 0.3)


def draw_birdsanctuary(W, H):
    """Amherst Point Bird Sanctuary: a still pond, reeds, spruce, geese."""
    u = min(W, H)
    hz = H * 0.58
    s, ctx = surface(W, H)
    sky(ctx, W, H, [(0, "#8ab0d8"), (0.6, "#d8e4ea"), (1, "#f6eedc")], hz)
    radial(ctx, W * 0.3, hz - u * 0.15, u * 0.5, rgb("#fff2d8"), 0.5)
    img = to_bgr(s).copy()
    s, ctx = layer(W, H)
    rng = np.random.default_rng(71)
    # far treeline: spruce and birch
    tl = hills(ctx, W, H, 72, hz - u * 0.02, u * 0.012, 0.3, rgb("#2a4a3a"), 60)
    x = -u * 0.02
    while x < W:
        h = u * rng.uniform(0.07, 0.17)
        spruce(ctx, x, hz + u * 0.004, h, mix(rgb("#1e3a2e"), rgb("#3a5a4a"), rng.random() * 0.6))
        if rng.random() < 0.25:   # a birch, pale trunk and yellow-green crown
            ctx.set_source_rgba(*c(rgb("#e8e4dc")))
            ctx.rectangle(x + u * 0.01, hz - h * 0.7, u * 0.003, h * 0.7)
            ctx.fill()
            for j in range(6):
                ctx.set_source_rgba(*c(mix(rgb("#7a9a48"), rgb("#c0c870"), rng.random()), 0.9))
                ctx.arc(x + u * 0.011 + rng.normal(0, h * 0.08), hz - h * (0.6 + rng.uniform(0, 0.3)), h * 0.07, 0, 2 * math.pi)
                ctx.fill()
        x += u * rng.uniform(0.012, 0.03)
    # geese, a loose V
    gx, gy = W * 0.62, H * 0.22
    for k in range(9):
        side = 1 if k % 2 else -1
        i = (k + 1) // 2
        bx, by = gx - i * u * 0.035, gy + side * i * u * 0.02
        ctx.set_source_rgba(0.12, 0.12, 0.14, 0.85)
        ctx.set_line_width(u * 0.0025)
        ctx.move_to(bx - u * 0.012, by + u * 0.002)
        ctx.curve_to(bx - u * 0.006, by - u * 0.004, bx - u * 0.002, by - u * 0.004, bx, by)
        ctx.curve_to(bx + u * 0.002, by - u * 0.004, bx + u * 0.006, by - u * 0.004, bx + u * 0.012, by + u * 0.002)
        ctx.stroke()
    img = over(img, s)
    img = water(img, hz + u * 0.006, rgb("#3a5060"), 0.85, 0.35, u)
    # reeds and cattails in front
    s, ctx = layer(W, H)
    for _ in range(int(W * 0.9)):
        x = rng.uniform(0, W)
        side = min(x, W - x) / W
        if side > 0.22 and rng.random() < 0.85:
            continue
        y = H * rng.uniform(0.9, 1.02)
        h = u * rng.uniform(0.12, 0.32)
        ctx.set_source_rgba(*c(mix(rgb("#4a5a2a"), rgb("#b0a060"), rng.random()), 0.95))
        ctx.set_line_width(u * rng.uniform(0.0015, 0.004))
        ctx.move_to(x, y)
        ctx.curve_to(x, y - h * 0.5, x + rng.normal(0, u * 0.02), y - h * 0.8, x + rng.normal(0, u * 0.03), y - h)
        ctx.stroke()
        if rng.random() < 0.15:
            ctx.set_source_rgba(*c(rgb("#5a3a22")))
            ctx.rectangle(x - u * 0.003, y - h * 0.82, u * 0.006, u * 0.03)
            ctx.fill()
    img = over(img, s)
    s, ctx = layer(W, H)
    for k in range(30):
        x = rng.uniform(-0.1, 1.1) * W
        ctx.save()
        ctx.translate(x, hz + u * rng.uniform(-0.01, 0.03))
        ctx.scale(1, 0.15)
        radial(ctx, 0, 0, u * rng.uniform(0.15, 0.35), (255, 255, 255), 0.10)
        ctx.restore()
    img = cv2.add(img, soft(to_bgr(s), u * 0.01))
    return finish(img, u, 0.1, 0.25)


WALLPAPERS = [
    ("VertexPeggysCove", "Peggy's Cove", draw_peggys),
    ("VertexCabotTrail", "Cabot Trail", draw_cabot),
    ("VertexCapeSplit", "Cape Split", draw_capesplit),
    ("VertexLunenburg", "Lunenburg", draw_lunenburg),
    ("VertexAmherstDowntown", "Downtown Amherst", draw_amherst_downtown),
    ("VertexAmherstWinter", "Amherst in Winter", draw_amherst_winter),
    ("VertexTantramar", "Tantramar Marsh", draw_tantramar),
    ("VertexBirdSanctuary", "Amherst Point Sanctuary", draw_birdsanctuary),
]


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
    for wid, name, fn in WALLPAPERS:
        if only and wid not in only:
            continue
        d = os.path.join(out, wid, "contents", "images")
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(out, wid, "metadata.json"), "w") as f:
            json.dump({"KPlugin": {"Id": wid, "Name": name, "Authors": [{"Name": "Vertex OS"}],
                                   "License": "CC-BY-SA-4.0"}}, f, indent=2)
            f.write("\n")
        for W, H in sizes:
            img = grain(fn(W, H), seed=W * 7 + H)
            cv2.imwrite(os.path.join(d, f"{W}x{H}.jpg"), img, [cv2.IMWRITE_JPEG_QUALITY, 88])
            if (W, H) == (3440, 1440):
                cv2.imwrite(os.path.join(out, wid, "contents", "screenshot.jpg"),
                            cv2.resize(img, (688, 288), interpolation=cv2.INTER_AREA),
                            [cv2.IMWRITE_JPEG_QUALITY, 85])
        print(wid, "done", flush=True)


if __name__ == "__main__":
    main()
