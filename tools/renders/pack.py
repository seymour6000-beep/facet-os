#!/usr/bin/env python3
"""Cuts the finished renders (make.sh's full/) into what Alloy ships: every wallpaper in each
screen shape Theme.qml lists, the moving northern lights, and the metal mark.
Run:  python3 pack.py FULL LOGO_FRAMES     (needs opencv, numpy, pillow, pngquant)"""
import json
import os
import subprocess
import sys

import cv2
import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "system_files", "usr", "share")
SIZES = [(3440, 1440), (5120, 1440), (2560, 1080), (3840, 2160), (2560, 1600), (2048, 1536), (1440, 2560), (2160, 3840)]
SETS = {"aluminium": ("AlloyMetal", "Alloy"), "night": ("AlloyNight", "Alloy Night"), "copper": ("AlloyCopper", "Alloy Copper"), "steel": ("AlloySteel", "Alloy Steel"),
        "nighthaul": ("AlloyNightHaul", "Night Haul"), "firstlight": ("AlloyFirstLight", "First Light"), "aurora": ("AlloyAurora", "Northern Lights"),
        "redrock": ("AlloyRedRock", "Red Rock"), "dunes": ("AlloyDunes", "Golden Dunes"), "ocean": ("AlloyOcean", "Open Ocean"),
        "liquid": ("AlloyLiquid", "Liquid Metal"), "heat": ("AlloyHeat", "Heat Tint"), "turned": ("AlloyTurned", "Turned Metal")}
AT = {"nighthaul": .55, "aurora": .55, "ocean": .6, "firstlight": .55}      # which part of the height a wide screen shows (0 top, 1 bottom)
rng = np.random.default_rng(1)


def cut(img, w, h, at=.5):
    H, W = img.shape[:2]
    k = max(w / W, h / H)
    cw, ch = min(W, round(w / k)), min(H, round(h / k))
    x, y = (W - cw) // 2, int((H - ch) * at)
    return cv2.resize(img[y:y + ch, x:x + cw], (w, h), interpolation=cv2.INTER_AREA if k < 1 else cv2.INTER_LANCZOS4)


def save(img, path, q=87):
    """8 bits, with a whisper of film grain, so a smooth sky doesn't show steps"""
    n = np.empty(img.shape[:2], np.float32)
    cv2.setRNGSeed(int(rng.integers(1 << 30)))
    cv2.randn(n, 0, 1.0)
    out = np.clip(img.astype(np.float32) / 257 + n[..., None], 0, 255).round().astype(np.uint8)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    cv2.imwrite(path, out, [cv2.IMWRITE_JPEG_QUALITY, q, cv2.IMWRITE_JPEG_OPTIMIZE, 1, cv2.IMWRITE_JPEG_PROGRESSIVE, 0])


def main(full, logo):
    for s, (d, label) in SETS.items():
        wide, tall = (cv2.imread(f"{full}/{s}_{k}.png", cv2.IMREAD_UNCHANGED)[..., :3] for k in "wp")
        out = os.path.join(ROOT, "wallpapers", d)
        for w, h in SIZES:
            save(cut(wide if w > h else tall, w, h, AT.get(s, .5)), f"{out}/contents/images/{w}x{h}.jpg")
        save(cut(wide, 640, 360, .5), out + "/contents/screenshot.jpg", 90)
        with open(out + "/metadata.json", "w") as f:
            json.dump({"KPlugin": {"Id": d, "Name": label, "Authors": [{"Name": "Alloy OS"}], "License": "CC-BY-SA-4.0"}}, f, indent=2)
        print(d, sum(os.path.getsize(f"{out}/contents/images/{w}x{h}.jpg") for w, h in SIZES) >> 20, "MB")
    for k in range(6):
        save(cut(cv2.imread(f"{full}/move_{k}.png", cv2.IMREAD_UNCHANGED)[..., :3], 3440, 1440), os.path.join(ROOT, "plasma/wallpapers/org.facet.aurora/contents/images", f"sky-{k}.jpg"), 85)
    ply = os.path.join(ROOT, "plymouth/themes/facet")
    for k in range(36):       # (small: they're in the boot image)
        a = (cv2.cvtColor(cv2.imread(f"{logo}/f{k:02d}.png", cv2.IMREAD_UNCHANGED), cv2.COLOR_BGRA2RGBA) / 257).round().astype(np.uint8)
        p = os.path.join(ply, f"mark-{k}.png")
        Image.fromarray(a, "RGBA").save(p)
        subprocess.run(["pngquant", "--force", "--speed", "1", "--output", p, "256", p], check=True)
    a = (cv2.cvtColor(cv2.imread(f"{full}/mark.png", cv2.IMREAD_UNCHANGED), cv2.COLOR_BGRA2RGBA) / 257).round().astype(np.uint8)
    Image.fromarray(a, "RGBA").save(os.path.join(ROOT, "vertex/quickshell/facet/mark.png"))


if __name__ == "__main__":
    main(*sys.argv[1:3])
