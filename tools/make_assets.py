"""Generate Facet OS artwork: aurora wallpaper set (every aspect ratio), Plymouth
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
    json.dump({"KPlugin": {"Id": "FacetAurora", "Name": "Facet Aurora", "License": "CC-BY-SA-4.0",
                           "Authors": [{"Name": "Facet OS"}]}}, f, indent=2)

cols = ["#8fb0ff", "#6d95ff", "#5b8cff", "#7c6cf6", "#8b5cf6", "#a48dfb"]
def tri(cx, cy, r, i):
    a0 = math.radians(60 * i - 90); a1 = math.radians(60 * (i + 1) - 90)
    return [(cx, cy), (cx + r * math.cos(a0), cy + r * math.sin(a0)), (cx + r * math.cos(a1), cy + r * math.sin(a1))]

ply = f"{root}/usr/share/plymouth/themes/facet"
os.makedirs(ply, exist_ok=True)
S = 512
logo = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ld = ImageDraw.Draw(logo)
for i in range(6):
    ld.polygon(tri(S / 2, S / 2, S / 2 * 0.94, i), fill=cols[i])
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
for i in range(6):
    svg.append('<polygon points="%s" fill="%s"/>' % (" ".join(f"{x:.2f},{y:.2f}" for x, y in tri(32, 32, 30, i)), cols[i]))
svg.append("</svg>")
with open(f"{icons}/facet.svg", "w") as f:
    f.write("\n".join(svg) + "\n")
print("assets ok")
