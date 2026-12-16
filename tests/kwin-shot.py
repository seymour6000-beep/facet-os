#!/usr/bin/python3
"""Screenshot of the whole (virtual) screen through KWin, for CI only (needs
KWIN_SCREENSHOT_NO_PERMISSION_CHECKS=1 on KWin). Writes a PNG with zlib only."""
import os, struct, sys, zlib
import dbus
out = sys.argv[1]
r, w = os.pipe()
bus = dbus.SessionBus()
kw = bus.get_object("org.kde.KWin", "/org/kde/KWin/ScreenShot2")
meta = kw.CaptureWorkspace({"native-resolution": dbus.Boolean(False)}, dbus.types.UnixFd(w),
                           dbus_interface="org.kde.KWin.ScreenShot2")
os.close(w)
data = b""
while True:
    b = os.read(r, 1 << 20)
    if not b:
        break
    data += b
W, H, S = int(meta["width"]), int(meta["height"]), int(meta["stride"])
rows = []
for y in range(H):
    row = data[y * S: y * S + W * 4]
    px = bytearray(W * 3)
    px[0::3] = row[2::4]; px[1::3] = row[1::4]; px[2::3] = row[0::4]   # BGRA -> RGB
    rows.append(b"\0" + bytes(px))
def chunk(t, d):
    c = struct.pack(">I", len(d)) + t + d
    return c + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 2, 0, 0, 0)) \
      + chunk(b"IDAT", zlib.compress(b"".join(rows), 6)) + chunk(b"IEND", b"")
open(out, "wb").write(png)
print("shot", W, H)
