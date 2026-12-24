#!/usr/bin/env python3
"""Draws the Vertex mouse pointers (5.1): system_files/usr/share/icons/Vertex/cursors.

A plain white pointer with a dark edge, so it shows on anything; blue-to-violet light
only where something is happening (busy) and on the ends of the resize arrows.
Every size Settings > Accessibility offers (24, 32, 48, 64), written as X cursor files
(the format is a few numbers and the pictures, so no xcursorgen needed).

  python3 tools/make_cursors.py [preview.png]      (pip install cairocffi)
"""
import math
import os
import shutil
import struct
import sys

import cairocffi as cairo

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "system_files", "usr", "share", "icons", "Vertex")
SIZES = (24, 32, 48, 64)
FRAMES = 24
DELAY = 42
WHITE, INK = (0.965, 0.973, 1.0), (0.035, 0.045, 0.10)
BLUE, VIOLET = (0.36, 0.55, 1.0), (0.61, 0.42, 1.0)


def mix(t):
    return tuple(a + (b - a) * t for a, b in zip(BLUE, VIOLET))


class Pen:
    """Draws in a 24 by 24 box. Shapes are collected, then edged in ink and filled white,
    so shapes that touch become one."""

    def __init__(self, size):
        self.size = size
        self.surface = cairo.ImageSurface(cairo.FORMAT_ARGB32, size, size)
        self.c = cairo.Context(self.surface)
        self.c.scale(size / 24, size / 24)
        self.c.set_line_join(cairo.LINE_JOIN_ROUND)
        self.c.set_line_cap(cairo.LINE_CAP_ROUND)

    def shapes(self, draws, fill=WHITE, edge=1.0):
        for paint in ("shadow", "edge", "fill"):
            for d in draws:
                self.c.new_path()
                self.c.save()
                if paint == "shadow":
                    self.c.translate(0.35, 0.6)
                stroke = d(self.c)            # a number: a line that thick; None: a filled shape
                self.c.restore()
                if paint == "fill":
                    self.c.set_source_rgb(*(fill(d) if callable(fill) else fill))
                    if stroke:
                        self.c.set_line_width(stroke)
                        self.c.stroke()
                    else:
                        self.c.fill()
                    continue
                self.c.set_source_rgba(*INK, 0.10 if paint == "shadow" else 1)
                self.c.set_line_width((stroke or 0) + 2 * edge + (0.9 if paint == "shadow" else 0))
                if stroke:
                    self.c.stroke()
                else:
                    self.c.stroke_preserve()
                    self.c.fill()


def poly(*pts):
    def d(c):
        c.move_to(*pts[0])
        for p in pts[1:]:
            c.line_to(*p)
        c.close_path()
    return d


def line(w, *pts):
    def d(c):
        c.move_to(*pts[0])
        for p in pts[1:]:
            c.line_to(*p)
        return w
    return d


def box(x, y, w, h, r):
    def d(c):
        c.new_sub_path()
        c.arc(x + w - r, y + r, r, -math.pi / 2, 0)
        c.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
        c.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
        c.arc(x + r, y + r, r, math.pi, 1.5 * math.pi)
        c.close_path()
    return d


ARROW = poly((3.4, 2.4), (3.4, 18.6), (7.9, 14.5), (14.9, 14.0))


def ring(c, x, y, r, w, t):
    """The busy light: a ring with a bright part going round. t: 0..1 of a turn."""
    c.set_line_cap(cairo.LINE_CAP_BUTT)
    c.set_line_width(w + 1.7)
    c.set_source_rgba(*INK, 0.92)
    c.arc(x, y, r, 0, 2 * math.pi)
    c.stroke()
    n = 40
    for i in range(n):
        k = i / n                                    # 0 the tail .. 1 the head
        a = 2 * math.pi * (t + k) - math.pi / 2
        c.set_line_width(w)
        c.set_source_rgba(*mix(1 - k), 0.12 + 0.88 * k ** 1.6)
        c.arc(x, y, r, a, a + 2 * math.pi / n + 0.03)
        c.stroke()
    a = 2 * math.pi * t - math.pi / 2
    c.set_source_rgb(*WHITE)
    c.arc(x + r * math.cos(a), y + r * math.sin(a), w * 0.62, 0, 2 * math.pi)
    c.fill()


def arrow(p, t):
    p.shapes([ARROW])


def progress(p, t):
    p.shapes([ARROW])
    ring(p.c, 17.6, 17.6, 3.7, 1.7, t)


def wait(p, t):
    ring(p.c, 12, 12, 7.2, 2.5, t)


def badge(kind):
    def d(p, t):
        p.shapes([ARROW])
        c = p.c
        c.set_source_rgb(*INK)
        c.arc(17.4, 17.6, 5.0, 0, 2 * math.pi)
        c.fill()
        g = cairo.LinearGradient(12.5, 0, 22.5, 0)
        g.add_color_stop_rgb(0, *BLUE)
        g.add_color_stop_rgb(1, *VIOLET)
        c.set_source(g)
        c.arc(17.4, 17.6, 4.2, 0, 2 * math.pi)
        c.fill()
        c.set_source_rgb(1, 1, 1)
        c.set_line_width(1.35)
        if kind == "copy":
            for a, b in (((15.2, 17.6), (19.6, 17.6)), ((17.4, 15.4), (17.4, 19.8))):
                c.move_to(*a)
                c.line_to(*b)
        elif kind == "alias":
            c.move_to(15.6, 19.5)
            c.line_to(19.1, 15.9)
            c.move_to(16.6, 15.8)
            c.line_to(19.2, 15.8)
            c.line_to(19.2, 18.4)
        elif kind == "help":
            c.arc(17.4, 16.6, 1.35, math.pi, 0.42 * math.pi)
            c.line_to(17.4, 18.5)
            c.move_to(17.4, 19.95)
            c.line_to(17.4, 20.0)
        else:                                           # a menu
            for y in (16.2, 17.7, 19.2):
                c.move_to(15.4, y)
                c.line_to(19.4, y)
        c.stroke()
    return d


def text(p, t):
    p.shapes([line(1.5, (12, 4.8), (12, 19.2)), line(1.5, (9.4, 3.6), (10.9, 3.6), (12, 4.8), (13.1, 3.6), (14.6, 3.6)),
              line(1.5, (9.4, 20.4), (10.9, 20.4), (12, 19.2), (13.1, 20.4), (14.6, 20.4))], edge=0.85)


def turned(draw, a):
    def d(p, t):
        p.c.translate(12, 12)
        p.c.rotate(a)
        p.c.translate(-12, -12)
        draw(p, t)
    return d


def cross(p, t):
    p.shapes([line(1.4, (12, 3), (12, 9.4)), line(1.4, (12, 14.6), (12, 21)), line(1.4, (3, 12), (9.4, 12)), line(1.4, (14.6, 12), (21, 12))], edge=0.8)


HEAD_L, HEAD_R = poly((2.2, 12), (6.8, 7.6), (6.8, 16.4)), poly((21.8, 12), (17.2, 7.6), (17.2, 16.4))


def resize(p, t):
    p.shapes([line(1.9, (6.8, 12), (17.2, 12)), HEAD_L, HEAD_R],
             fill=lambda d: BLUE if d is HEAD_L else VIOLET if d is HEAD_R else WHITE, edge=0.95)


def split(p, t):                                        # between two columns
    p.shapes([line(1.7, (10.3, 4.5), (10.3, 19.5)), line(1.7, (13.7, 4.5), (13.7, 19.5)), poly((1.8, 12), (6.2, 8.2), (6.2, 15.8)), poly((22.2, 12), (17.8, 8.2), (17.8, 15.8))], edge=0.9)


def move(p, t):
    heads = [poly((12, 1.6), (8.8, 5.6), (15.2, 5.6)), poly((12, 22.4), (8.8, 18.4), (15.2, 18.4)), poly((1.6, 12), (5.6, 8.8), (5.6, 15.2)), poly((22.4, 12), (18.4, 8.8), (18.4, 15.2))]
    p.shapes([line(1.7, (12, 5.6), (12, 18.4)), line(1.7, (5.6, 12), (18.4, 12))] + heads, edge=0.9)


def no(p, t):
    c = p.c
    for w, col in ((4.4, INK), (2.5, (0.97, 0.36, 0.42))):
        c.set_line_width(w)
        c.set_source_rgb(*col)
        c.arc(12, 12, 7.4, 0, 2 * math.pi)
        c.stroke()
        c.move_to(6.9, 6.9)
        c.line_to(17.1, 17.1)
        c.stroke()


def hand(p, t):
    # one finger up, three folded, a thumb
    p.shapes([box(8.1, 2.4, 3.3, 12, 1.65), box(11.0, 8.2, 3.2, 7, 1.6), box(13.8, 9.0, 3.1, 7, 1.55), box(16.5, 10.0, 2.9, 7, 1.45),
              poly((8.1, 11.5), (19.4, 12.2), (19.4, 16.2), (17.6, 21.4), (10.0, 21.4), (7.4, 18.0), (8.1, 14)), line(2.9, (5.3, 13.6), (8.6, 18.0))])
    p.c.set_source_rgba(*INK, 0.55)
    p.c.set_line_width(0.6)
    for x, y in ((11.25, 10.4), (14.0, 10.9), (16.7, 11.7)):
        p.c.move_to(x, y)
        p.c.line_to(x, y + 3.4)
    p.c.stroke()


def palm(folded):
    top = (9.0, 7.6, 8.2, 9.4) if folded else (5.2, 3.6, 4.4, 6.0)
    def d(p, t):
        xs = (6.6, 9.8, 13.0, 16.2)
        p.shapes([box(x, y, 3.0, 11.5 - (y - 4) * 0.6, 1.5) for x, y in zip(xs, top)]
                 + [poly((6.6, 11.6), (19.2, 11.6), (19.2, 16.0), (17.4, 21.2), (10.0, 21.2), (7.2, 18.2)), line(2.8, (4.6, 13.2) if not folded else (6.0, 13.6), (8.0, 17.4))])
        p.c.set_source_rgba(*INK, 0.55)
        p.c.set_line_width(0.6)
        for x, y in zip(xs[1:], top[1:]):
            p.c.move_to(x - 0.1, y + 2.4)
            p.c.line_to(x - 0.1, 12.6)
        p.c.stroke()
    return d


def zoom(sign):
    def d(p, t):
        def lens(c):
            c.arc(10, 10, 6.2, 0, 2 * math.pi)
            return 2.0
        p.shapes([line(2.9, (14.8, 14.8), (20.2, 20.2)), lens])
        marks = [line(1.5, (7.3, 10), (12.7, 10))] + ([line(1.5, (10, 7.3), (10, 12.7))] if sign > 0 else [])
        p.shapes(marks, edge=0.6)
    return d


def pencil(p, t):
    p.shapes([poly((3, 21), (4.6, 15.6), (16.4, 3.8), (20.2, 7.6), (8.4, 19.4))])
    p.c.set_source_rgb(*INK)
    p.shapes([poly((3, 21), (3.7, 18.7), (5.3, 20.3))], fill=BLUE, edge=0.3)


Q = math.pi / 4
# name: (draw, hot spot in the 24 box, moves, other names)
CURSORS = {
    "default": (arrow, (3.2, 2.2), 0, "left_ptr arrow top_left_arrow left-arrow"),
    "context-menu": (badge("menu"), (3.2, 2.2), 0, ""),
    "help": (badge("help"), (3.2, 2.2), 0, "question_arrow whats_this left_ptr_help d9ce0ab605698f320427677b458ad60b 5c6cd98b3f3ebcb1f9c7f1c204630408"),
    "copy": (badge("copy"), (3.2, 2.2), 0, "dnd-copy 1081e37283d90000800003c07f3ef6bf 6407b0e94181790501fd1e167b474872 b66166c04f8c3109214a4fbd64a50fc8"),
    "alias": (badge("alias"), (3.2, 2.2), 0, "link dnd-link 3085a0e285430894940527032f8b26df 640fb0e74195791501fd1ed57b41487f a2a266d0498c3104214a4fbd64ab0fc8"),
    "pointer": (hand, (9.7, 2.2), 0, "hand1 hand2 pointing_hand e29285e634086352946a0e7090d73106 9d800788f1b08800ae810202380a0822"),
    "progress": (progress, (3.2, 2.2), 1, "half-busy left_ptr_watch 00000000000000020006000e7e9ffc3f 08e8e1c95fe2fc01f976f1e063a24ccd 3ecb610c1bf2410f44200f48c40d3599"),
    "wait": (wait, (12, 12), 1, "watch"),
    "text": (text, (12, 12), 0, "xterm ibeam"),
    "vertical-text": (turned(text, 2 * Q), (12, 12), 0, "048008013003cff3c00c801001200000"),
    "crosshair": (cross, (12, 12), 0, "cross tcross cross_reverse diamond_cross"),
    "cell": (cross, (12, 12), 0, "plus"),
    "move": (move, (12, 12), 0, "all-scroll size_all fleur 4498f0e0c1937ffe01fd06f973665830 9081237383d90e509aa00f00170e968f"),
    "grab": (palm(False), (12, 12), 0, "openhand 5aca4d189052212118709018842178c0"),
    "grabbing": (palm(True), (12, 12), 0, "closedhand dnd-move dnd-none 208530c400c041818281048008011002 fcf21c00b30f7e3f83fe0dfd12e71cff"),
    "not-allowed": (no, (12, 12), 0, "no-drop circle forbidden crossed_circle dnd-no-drop 03b6e0fcb3499374a867c041f52298f0"),
    "ew-resize": (resize, (12, 12), 0, "size_hor e-resize w-resize left_side right_side sb_h_double_arrow h_double_arrow 028006030e0e7ebffc7f7070c0600140"),
    "ns-resize": (turned(resize, 2 * Q), (12, 12), 0, "size_ver n-resize s-resize top_side bottom_side sb_v_double_arrow v_double_arrow double_arrow 00008160000006810000408080010102"),
    "nwse-resize": (turned(resize, Q), (12, 12), 0, "size_fdiag nw-resize se-resize top_left_corner bottom_right_corner c7088f0f3e6c8088236ef8e1e3e70000"),
    "nesw-resize": (turned(resize, -Q), (12, 12), 0, "size_bdiag ne-resize sw-resize top_right_corner bottom_left_corner fcf1c3c7cd4491d801f1e1c78f100000"),
    "col-resize": (split, (12, 12), 0, "split_h 14fef782d02440884392942c11205230"),
    "row-resize": (turned(split, 2 * Q), (12, 12), 0, "split_v 2870a09082c103050810ffdffffe0204"),
    "zoom-in": (zoom(1), (10, 10), 0, ""),
    "zoom-out": (zoom(-1), (10, 10), 0, ""),
    "pencil": (pencil, (3, 21), 0, "draft"),
}


def frames(name, size):
    draw, hot, moves, _ = CURSORS[name]
    out = []
    for i in range(FRAMES if moves else 1):
        p = Pen(size)
        draw(p, i / FRAMES)
        p.surface.flush()
        out.append((round(hot[0] * size / 24), round(hot[1] * size / 24), DELAY if moves else 0, p.surface))
    return out


def pixels(surface, size):
    stride, data = surface.get_stride(), bytes(surface.get_data())
    return b"".join(data[y * stride:y * stride + size * 4] for y in range(size))         # ARGB, multiplied: what the format wants


def xcursor(images):
    """images: [(size, xhot, yhot, delay, surface)] -> an X cursor file."""
    head = struct.pack("<4sIII", b"Xcur", 16, 0x10000, len(images))
    at = 16 + 12 * len(images)
    toc, body = b"", b""
    for size, x, y, delay, s in images:
        toc += struct.pack("<III", 0xFFFD0002, size, at + len(body))
        body += struct.pack("<9I", 36, 0xFFFD0002, size, 1, size, size, x, y, delay) + pixels(s, size)
    return head + toc + body


def main():
    cur = os.path.join(OUT, "cursors")
    shutil.rmtree(OUT, ignore_errors=True)
    os.makedirs(cur)
    with open(os.path.join(OUT, "index.theme"), "w") as f:
        f.write("[Icon Theme]\nName=Vertex\nComment=Vertex mouse pointers\nInherits=breeze_cursors\n")
    for name, (_, _, _, others) in CURSORS.items():
        images = [(size,) + fr for size in SIZES for fr in frames(name, size)]
        with open(os.path.join(cur, name), "wb") as f:
            f.write(xcursor(images))
        for o in others.split():
            os.symlink(name, os.path.join(cur, o))
    if len(sys.argv) > 1:
        w = 9
        rows = (len(CURSORS) + w - 1) // w
        s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w * 100, rows * 200)
        c = cairo.Context(s)
        for half, col in ((0, (0.03, 0.04, 0.09)), (1, (0.93, 0.94, 0.97))):
            c.set_source_rgb(*col)
            c.rectangle(0, half * rows * 100, w * 100, rows * 100)
            c.fill()
            for i, name in enumerate(CURSORS):
                fr = frames(name, 64)
                c.set_source_surface(fr[len(fr) // 3][3], i % w * 100 + 6, (i // w + half * rows) * 100 + 18)
                c.paint()
                fr = frames(name, 24)
                c.set_source_surface(fr[len(fr) // 3][3], i % w * 100 + 74, (i // w + half * rows) * 100 + 38)
                c.paint()
        s.write_to_png(sys.argv[1])
    print("%d pointers, %d names" % (len(CURSORS), len(os.listdir(cur))))


if __name__ == "__main__":
    main()
