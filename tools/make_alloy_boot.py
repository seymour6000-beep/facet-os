#!/usr/bin/env python3
"""Alloy's boot screen pictures and its mark as an app icon.

2.4: the taskbar's own parts, big: the night background, a band of dark glass under a metal
rail, a block of dark metal standing on it for the mark, and a row of lights that spreads out
from the block as the PC starts. The metal mark itself is tools/renders/logo.py. The curtain
after signing in (Curtain.qml) uses the same two pictures, so one runs into the other.
Drawn for a 1440-line screen; the script scales.

Run:  python3 tools/make_alloy_boot.py     (needs cairosvg, Pillow and numpy)
"""
import os

import cairosvg
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "system_files", "usr", "share")
PLY = os.path.join(ROOT, "plymouth", "themes", "facet")
LEFT, RIGHT, SHORT = "0,19 9.8,0.74 12.7,6.15 5.8,19", "10.2,0 16,0 26.2,19 20.4,19", "8.3,19 12.75,10.64 15.25,15.29 13.25,19"          # the same as FacetLogo.qml
WHITE, COPPER = "#f4f6f7", "#dd8a58"


def png(name, w, h, body):
    cairosvg.svg2png(bytestring=f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}">{body}</svg>'.encode(), write_to=os.path.join(PLY, name))


def words(name, text, size, colour, w, h, face="SemiBold"):
    im = Image.new("RGBA", (w, h), colour + "00")
    ImageDraw.Draw(im).text((w / 2, h / 2), text, font=ImageFont.truetype(os.path.join(ROOT, "fonts", "barlow", "Barlow-%s.ttf" % face), size), fill=colour, anchor="mm")
    im.save(os.path.join(PLY, name))


def main():
    for f in os.listdir(PLY):
        if f.endswith(".png") and not f.startswith("mark-"):
            os.remove(os.path.join(PLY, f))
    words("word.png", "Alloy", 56, WHITE, 260, 76)
    # the background: the night blades, darker, and a little out of focus
    im = Image.open(os.path.join(ROOT, "wallpapers", "AlloyBladesNight", "contents", "images", "3440x1440.jpg")).convert("RGB").resize((1720, 720), Image.LANCZOS).filter(ImageFilter.GaussianBlur(1.6))
    a = np.asarray(im).astype("f4") * 0.62
    y = np.linspace(-1, 1, a.shape[0])[:, None, None]
    x = np.linspace(-1, 1, a.shape[1])[None, :, None]
    a *= 1 - 0.30 * np.clip(x * x * 0.6 + y * y * 0.5, 0, 1)
    Image.fromarray(a.clip(0, 255).astype("u1")).save(os.path.join(PLY, "back.png"), optimize=True)
    # the band: one strip, stretched across the screen
    png("band.png", 8, 126, '<defs><linearGradient id="g" x2="0" y2="1"><stop offset="0" stop-color="#1d262c"/><stop offset="1" stop-color="#0e1317"/></linearGradient>'
        '<linearGradient id="r" x2="0" y2="1"><stop offset="0" stop-color="#c3ced4"/><stop offset="1" stop-color="#46535b"/></linearGradient></defs>'
        '<rect width="8" height="126" fill="url(#g)" fill-opacity=".88"/><rect width="8" height="6" fill="url(#r)"/>')
    # the block: BLOCK is its outline, with softened shoulders
    w, h, m = 1140, 550, 40
    block = f'M0 {h}L{290 - 12} 22Q290 0 314 0H{w - 314}Q{w - 290} 0 {w - 278} 22L{w} {h}Z'
    png("block.png", w + 2 * m, h + m, '<defs><linearGradient id="g" x2="0" y2="1"><stop offset="0" stop-color="#4c5b64"/><stop offset=".55" stop-color="#2f3b42"/><stop offset="1" stop-color="#1c252a"/></linearGradient>'
        '<linearGradient id="e" x2="0" y2="1"><stop offset="0" stop-color="#dfe7ea"/><stop offset=".5" stop-color="#7f8d95" stop-opacity=".5"/><stop offset="1" stop-color="#7f8d95" stop-opacity="0"/></linearGradient>'
        '<linearGradient id="s" x2="1" y2=".25"><stop offset=".1" stop-color="#fff" stop-opacity="0"/><stop offset=".36" stop-color="#fff" stop-opacity=".10"/><stop offset=".5" stop-color="#fff" stop-opacity=".02"/><stop offset=".72" stop-color="#fff" stop-opacity=".07"/><stop offset=".95" stop-color="#fff" stop-opacity="0"/></linearGradient></defs>'
        f'<g transform="translate({m} {m})">' + "".join(f'<path d="{block}" fill="none" stroke="#04080a" stroke-opacity=".05" stroke-width="{k}"/>' for k in (12, 24, 36, 48, 60))
        + f'<path d="{block}" fill="url(#g)"/><path d="{block}" fill="url(#s)"/><path d="{block}" fill="none" stroke="url(#e)" stroke-width="2.5"/></g>')
    # brushed: fine streaks along it
    im = Image.open(os.path.join(PLY, "block.png")).convert("RGBA")
    px = np.asarray(im).astype("f4")
    rng = np.random.default_rng(24)
    n = rng.normal(size=(px.shape[0], px.shape[1] // 8 + 40))
    n = np.asarray(Image.fromarray((n * 20 + 128).clip(0, 255).astype("u1")).resize((px.shape[1] + 320, px.shape[0]), Image.BICUBIC).filter(ImageFilter.BoxBlur(0))).astype("f4")
    n = np.stack([np.roll(n, k, 1) for k in range(0, 160, 20)]).mean(0)[:, :px.shape[1]] - 128
    px[..., :3] += (n * 0.9)[..., None] * (px[..., 3:] > 250)
    Image.fromarray(px.clip(0, 255).astype("u1"), "RGBA").save(os.path.join(PLY, "block.png"), optimize=True)
    shell = os.path.join(ROOT, "vertex", "quickshell", "facet")
    Image.open(os.path.join(PLY, "back.png")).save(os.path.join(shell, "boot-back.png"))
    Image.open(os.path.join(PLY, "block.png")).save(os.path.join(shell, "boot-block.png"))
    # the lights: aqua where the PC has got to, copper at the front of it
    for name, top, bottom, op in (("light.png", "#ffffff", "#ffffff", .13), ("light-on.png", "#a5e0ea", "#2f97aa", 1), ("light-at.png", "#ffd0ae", "#d9834f", 1)):
        png(name, 40, 14, f'<defs><linearGradient id="g" x2="0" y2="1"><stop offset="0" stop-color="{top}"/><stop offset="1" stop-color="{bottom}"/></linearGradient></defs>'
            f'<polygon points="8,0 40,0 32,14 0,14" fill="url(#g)" fill-opacity="{op}"/>')
    for name, text in (("off.png", "Shutting down"), ("restart.png", "Restarting"), ("update.png", "Installing an update. Keep the PC on.")):
        words(name, text, 32, "#c0cbd1", 700, 50, "Medium")
    # the same mark, on a dark plate, as Alloy's app icon and the browser's
    mark = ('<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64"><defs>'
            '<linearGradient id="b" x2="0" y2="1"><stop offset="0" stop-color="#303c44"/><stop offset="1" stop-color="#151c20"/></linearGradient>'
            '<linearGradient id="p" x2="0" y2="1"><stop offset="0" stop-color="#5cbccc"/><stop offset="1" stop-color="#1b8194"/></linearGradient></defs>'
            '<rect x="4" y="4" width="56" height="56" rx="13" fill="url(#b)"/>'
            f'<g transform="translate(11.04 16.8) scale(1.6)"><polygon points="{LEFT}" fill="#f4f6f7"/><polygon points="{RIGHT}" fill="url(#p)"/><polygon points="{SHORT}" fill="{COPPER}"/></g></svg>\n')
    for f in ("icons/hicolor/scalable/apps/facet.svg", "vertex/browser/logo.svg"):
        with open(os.path.join(ROOT, f), "w") as out:
            out.write(mark)


if __name__ == "__main__":
    main()
