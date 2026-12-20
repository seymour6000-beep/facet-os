"""Generate Vertex OS (formerly Facet OS) artwork: Plymouth
logo + bar, and the app icon SVG.  Usage: python3 tools/make_assets.py system_files"""
import json, math, os, sys
from PIL import Image, ImageDraw, ImageFilter
root = sys.argv[1]

# 3.7.0: the wallpapers are drawn by tools/make_wallpapers.py.

# The Vertex mark (1.6.0): split chevron + small floating facet, viewBox 64.
VERTEX = [("#a48dfb", [(4, 10), (18, 10), (32, 36)]), ("#8b5cf6", [(4, 10), (32, 36), (32, 58)]),
          ("#8fb0ff", [(60, 10), (46, 10), (32, 36)]), ("#5b8cff", [(60, 10), (32, 36), (32, 58)]),
          ("#6d95ff", [(23, 10), (41, 10), (32, 26)])]

ply = f"{root}/usr/share/plymouth/themes/facet"
os.makedirs(ply, exist_ok=True)
S = 512
logo = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ld = ImageDraw.Draw(logo)
for col, pts in VERTEX:
    ld.polygon([(x * S / 64, y * S / 64) for x, y in pts], fill=col)
logo.resize((128, 128), Image.LANCZOS).save(f"{ply}/logo.png")
bar = Image.new("RGBA", (180, 4))
for x in range(180):
    t = x / 179
    for y in range(4):
        bar.putpixel((x, y), (int(91 + 48 * t), int(140 - 48 * t), int(255 - 9 * t), 255))
bar.save(f"{ply}/bar.png")

icons = f"{root}/usr/share/icons/hicolor/scalable/apps"
os.makedirs(icons, exist_ok=True)
svg = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">']
for col, pts in VERTEX:
    svg.append('<polygon points="%s" fill="%s"/>' % (" ".join(f"{x},{y}" for x, y in pts), col))
svg.append("</svg>")
with open(f"{icons}/facet.svg", "w") as f:
    f.write("\n".join(svg) + "\n")
print("assets ok")
