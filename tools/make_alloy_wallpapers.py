#!/usr/bin/env python3
"""Alloy's own backgrounds: folded sheets of light metal, dark metal, copper and steel. The brushing
is laid over them on the screen (Grain.qml; Theme.wallFolds has these folds' places).
Draws every screen shape Theme.qml lists. Needs Playwright's Chromium."""
import json
import os
import sys

from playwright.sync_api import sync_playwright

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "system_files", "usr", "share", "wallpapers")
SIZES = [(3440, 1440), (5120, 1440), (2560, 1080), (3840, 2160), (2560, 1600), (2048, 1536), (1440, 2560), (2160, 3840)]
SETS = {
    "AlloyMetal": ("Alloy", [("#eef1f3", "#b4bcc2"), ("#9ea8af", "#d5dadd", "#f3f5f6"), ("#dfe3e6", "#a5afb6")], "#ffffff"),
    "AlloyNight": ("Alloy Night", [("#39444b", "#1d252a"), ("#11181c", "#2f3a41", "#46535b"), ("#2a353b", "#141b1f")], "#2f3a41"),
    "AlloyCopper": ("Alloy Copper", [("#f6d6bf", "#c08460"), ("#96593a", "#d9a07c", "#f8dcc7"), ("#e6b494", "#a5633f")], "#ffeadb"),
    "AlloySteel": ("Alloy Steel", [("#8d9ba6", "#57646e"), ("#3c4750", "#7b8994", "#a3b0ba"), ("#6d7b86", "#3f4a53")], "#b9c5ce"),
}


def svg(w, h, sheets, fold):
    # the folds keep their angle on every shape; on an upright screen they start further left
    k = h / 720
    a = w * (0.36 if w > h else 0.18)
    b = w * (0.72 if w > h else 0.66)
    stops = lambda cs: "".join('<stop offset="%s" stop-color="%s"/>' % (i / (len(cs) - 1), c) for i, c in enumerate(cs))
    d = lambda x: 560 * k * (1 if x == a else 0.46) * (1 if w > h else 0.5)
    return f'''<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}"><defs>
<linearGradient id="a" x1="0" y1="0" x2="1" y2="1">{stops(sheets[0])}</linearGradient>
<linearGradient id="b" x1="0" y1="0" x2="1" y2="0.6">{stops(sheets[1])}</linearGradient>
<linearGradient id="c" x1="0" y1="1" x2="1" y2="0">{stops(sheets[2])}</linearGradient></defs>
<path d="M0 0H{w}V{h}H0z" fill="url(#a)"/><path d="M{a} 0H{w}V{h}H{a + d(a)}z" fill="url(#b)"/><path d="M{b} 0H{w}V{h}H{b + d(b)}z" fill="url(#c)"/>
<path d="M{a} 0L{a + d(a)} {h}M{b} 0L{b + d(b)} {h}" stroke="{fold}" stroke-width="{max(1.5, 2 * k)}"/></svg>'''


with sync_playwright() as p:
    br = p.chromium.launch()
    for name, (label, sheets, fold) in SETS.items():
        if sys.argv[1:] and name not in sys.argv[1:]:
            continue
        img = os.path.join(OUT, name, "contents", "images")
        os.makedirs(img, exist_ok=True)
        for w, h in SIZES + [(640, 360)]:
            pg = br.new_page(viewport={"width": w, "height": h})
            pg.set_content('<body style="margin:0">' + svg(w, h, sheets, fold))
            path = os.path.join(OUT, name, "contents", "screenshot.jpg") if w == 640 else os.path.join(img, "%dx%d.jpg" % (w, h))
            pg.screenshot(path=path, type="jpeg", quality=93)
            pg.close()
        json.dump({"KPlugin": {"Id": name, "Name": label, "Authors": [{"Name": "Alloy OS"}], "License": "CC-BY-SA-4.0"}},
                  open(os.path.join(OUT, name, "metadata.json"), "w"), indent=2)
    br.close()
