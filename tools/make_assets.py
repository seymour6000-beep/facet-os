"""Generate Vertex OS (formerly Facet OS) artwork: aurora wallpaper set (every aspect ratio), Plymouth
logo + bar, and the app icon SVG.  Usage: python3 tools/make_assets.py system_files"""
import json, math, os, sys
from PIL import Image, ImageDraw, ImageFilter
root = sys.argv[1]

BLOBS = [(0.18, 0.25, 0.38, (60, 90, 255, 150)), (0.78, 0.2, 0.33, (139, 92, 246, 140)),
         (0.62, 0.78, 0.42, (40, 140, 255, 110)), (0.25, 0.85, 0.30, (120, 70, 230, 100)),
         (0.5, 0.45, 0.22, (90, 140, 255, 70))]

def aurora(W, H):
    w, h = max(1, W // 4), max(1, H // 4)
    img = Image.new("RGB", (w, h), (7, 10, 20))
    d = ImageDraw.Draw(img, "RGBA")
    base = min(w, h) * 1.5          # blob size follows the short side, so shapes
    for cx, cy, r, col in BLOBS:     # stay round on ultrawide and portrait screens
        R = r * base
        d.ellipse([cx * w - R, cy * h - R * 0.7, cx * w + R, cy * h + R * 0.7], fill=col)
    img = img.filter(ImageFilter.GaussianBlur(min(w, h) * 0.13))
    band = Image.new("L", (w, h), 0)
    ImageDraw.Draw(band).polygon([(w * 0.35, 0), (w * 0.55, 0), (w * 0.25, h), (w * 0.05, h)], fill=38)
    band = band.filter(ImageFilter.GaussianBlur(min(w, h) * 0.075))
    img = Image.composite(Image.new("RGB", (w, h), (200, 215, 255)), img, band)
    return img.resize((W, H), Image.BICUBIC)

pkg = f"{root}/usr/share/wallpapers/FacetAurora"
os.makedirs(f"{pkg}/contents/images", exist_ok=True)
SIZES = [(3840, 2160), (2560, 1600), (3440, 1440), (2560, 1080), (5120, 1440),
         (2048, 1536), (2160, 3840), (1440, 2560)]
for W, H in SIZES:
    aurora(W, H).save(f"{pkg}/contents/images/{W}x{H}.png")
aurora(800, 450).save(f"{pkg}/contents/screenshot.png")
with open(f"{pkg}/metadata.json", "w") as f:
    json.dump({"KPlugin": {"Id": "FacetAurora", "Name": "Vertex Aurora", "License": "CC-BY-SA-4.0",
                           "Authors": [{"Name": "Vertex OS"}]}}, f, indent=2)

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
