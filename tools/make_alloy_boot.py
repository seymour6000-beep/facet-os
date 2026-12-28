#!/usr/bin/env python3
"""Alloy's boot screen pictures and its mark as an app icon.

The row of plates that turn to copper as the PC starts, the words, and the flat mark (two
blades leaning into an A over a peak). The metal mark itself is tools/renders/logo.py.
Drawn for a 1440-line screen; the script scales.

Run:  python3 tools/make_alloy_boot.py     (needs cairosvg)
"""
import os

import cairosvg

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "system_files", "usr", "share")
PLY = os.path.join(ROOT, "plymouth", "themes", "facet")
LEFT, RIGHT, PEAK = "0,18 10,0 16,0 6,18", "17.3,1.75 26.35,18 19.75,18 14,7.7", "9.4,18 12.9,11.7 16.4,18"          # the same as FacetLogo.qml
WHITE, COPPER = "#f4f6f7", "#dd8a58"


def png(name, w, h, body):
    cairosvg.svg2png(bytestring=f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}">{body}</svg>'.encode(), write_to=os.path.join(PLY, name))


def words(name, text, size, colour, w, h, weight=600):
    png(name, w, h, f'<text x="{w / 2}" y="{h * .74}" text-anchor="middle" font-family="Barlow" font-weight="{weight}" font-size="{size}" fill="{colour}">{text}</text>')


def main():
    for f in os.listdir(PLY):
        if f.endswith(".png") and not f.startswith("mark-"):
            os.remove(os.path.join(PLY, f))
    words("word.png", "Alloy", 62, WHITE, 260, 84)
    # metal: lighter at the top, a bright upper edge and a dark lower one
    for name, top, bottom, edge, foot in (("plate.png", "#2a343a", "#1d252a", "#46535b", "#0f1417"), ("plate-on.png", "#e9a173", "#a8602f", "#ffd9bd", "#5f3115")):
        png(name, 40, 26, f'<defs><linearGradient id="g" x2="0" y2="1"><stop offset="0" stop-color="{top}"/><stop offset="1" stop-color="{bottom}"/></linearGradient></defs>'
            f'<polygon points="14,0 40,0 26,26 0,26" fill="url(#g)"/><polygon points="14,0 40,0 39.1,1.7 13.1,1.7" fill="{edge}"/><polygon points=".9,24.3 26.9,24.3 26,26 0,26" fill="{foot}"/>')
    for name, text in (("off.png", "Shutting down"), ("restart.png", "Restarting"), ("update.png", "Installing an update. Keep the PC on.")):
        words(name, text, 26, "#b3bec4", 560, 44, 500)
    # the same mark, on a dark plate, as Alloy's app icon and the browser's
    mark = ('<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64"><path d="M16 4h44v44L48 60H4V16z" fill="#1c2328"/>'
            f'<g transform="translate(12.240 18.500) scale(1.5)"><polygon points="{LEFT}" fill="#ffffff"/><polygon points="{RIGHT}" fill="#d3dade"/><polygon points="{PEAK}" fill="{COPPER}"/></g></svg>\n')
    for f in ("icons/hicolor/scalable/apps/facet.svg", "vertex/browser/logo.svg"):
        with open(os.path.join(ROOT, f), "w") as out:
            out.write(mark)


if __name__ == "__main__":
    main()
