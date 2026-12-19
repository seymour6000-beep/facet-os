#!/usr/bin/env python3
"""Save a screenshot of the whole KWin desktop as PNG (smoke test previews).

Uses KWin's ScreenShot2 D-Bus API (KWin must run with
KWIN_SCREENSHOT_NO_PERMISSION_CHECKS=1) and writes the PNG with zlib only.
Usage: kwin-shot.py OUT.png
"""
import os
import struct
import sys
import zlib

import dbus


def png(path, w, h, rows):
    def chunk(t, d):
        c = struct.pack(">I", len(d)) + t + d
        return c + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    raw = b"".join(b"\0" + r for r in rows)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw, 6)))
        f.write(chunk(b"IEND", b""))


def main():
    out = sys.argv[1]
    bus = dbus.SessionBus()
    shot = dbus.Interface(bus.get_object("org.kde.KWin", "/org/kde/KWin/ScreenShot2"), "org.kde.KWin.ScreenShot2")
    r, w = os.pipe()
    meta = shot.CaptureWorkspace({"native-resolution": True, "include-cursor": False}, dbus.types.UnixFd(w))
    os.close(w)
    data = bytearray()
    with os.fdopen(r, "rb") as f:
        while True:
            b = f.read(1 << 20)
            if not b:
                break
            data += b
    width, height = int(meta["width"]), int(meta["height"])
    stride = int(meta.get("stride", width * 4))
    rows = []
    for y in range(height):
        line = data[y * stride:y * stride + width * 4]
        # QImage ARGB32 / RGB32 in memory (little endian): B G R A -> R G B
        rgb = bytearray(width * 3)
        rgb[0::3] = line[2::4]
        rgb[1::3] = line[1::4]
        rgb[2::3] = line[0::4]
        rows.append(bytes(rgb))
    png(out, width, height, rows)
    print("saved %s %dx%d format=%s" % (out, width, height, meta.get("format")))


if __name__ == "__main__":
    main()
