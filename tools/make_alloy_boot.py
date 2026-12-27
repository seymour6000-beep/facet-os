#!/usr/bin/env python3
"""Alloy's boot screen pictures and its mark as an app icon.

The mark (a slanted bar leaning on a peak) over a row of slanted plates that fill in as
the PC starts. Flat colours, no glow. Drawn for a 1440-line screen; the script scales.

Run:  python3 tools/make_alloy_boot.py     (needs cairosvg)
"""
import os

import cairosvg

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "system_files", "usr", "share")
PLY = os.path.join(ROOT, "plymouth", "themes", "facet")
BAR, PEAK = "0,18 10,0 16,0 6,18", "11,18 18,5 26,18"          # the same as FacetLogo.qml
WHITE, TEAL, DIM = "#f4f6f7", "#2b8796", "#3a474f"


def png(name, w, h, body):
    cairosvg.svg2png(bytestring=f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}">{body}</svg>'.encode(), write_to=os.path.join(PLY, name))


def words(name, text, size, colour, w, h, weight=600):
    png(name, w, h, f'<text x="{w / 2}" y="{h * .74}" text-anchor="middle" font-family="Barlow" font-weight="{weight}" font-size="{size}" fill="{colour}">{text}</text>')


def main():
    for f in os.listdir(PLY):
        if f.endswith(".png"):
            os.remove(os.path.join(PLY, f))
    k = 9
    for name, pts, col in (("bar.png", BAR, WHITE), ("peak.png", PEAK, TEAL)):
        png(name, 26 * k, 18 * k, f'<g transform="scale({k})"><polygon points="{pts}" fill="{col}"/></g>')
    words("word.png", "Alloy", 62, WHITE, 260, 84)
    for name, col in (("plate.png", DIM), ("plate-on.png", TEAL)):
        png(name, 40, 26, f'<polygon points="14,0 40,0 26,26 0,26" fill="{col}"/>')
    for name, text in (("off.png", "Shutting down"), ("restart.png", "Restarting"), ("update.png", "Installing an update. Keep the PC on.")):
        words(name, text, 26, "#b3bec4", 560, 44, 500)
    # the same mark, on a dark plate, as Alloy's app icon and the browser's
    mark = ('<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64"><path d="M16 4h44v44L48 60H4V16z" fill="#1c2328"/>'
            f'<g transform="translate(12.500 18.500) scale(1.5)"><polygon points="{BAR}" fill="#ffffff"/><polygon points="{PEAK}" fill="#5fb4c2"/></g></svg>\n')
    for f in ("icons/hicolor/scalable/apps/facet.svg", "vertex/browser/logo.svg"):
        with open(os.path.join(ROOT, f), "w") as out:
            out.write(mark)


if __name__ == "__main__":
    main()
