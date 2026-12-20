#!/usr/bin/python3 -I
"""Vertex 3.3.0: tap the Windows (Super) key on its own to open Start.

Niri can't bind a lone Super key, so this small system service watches the
keyboards (it only reads them, never takes them over, so games and anti-cheat
see the keyboard as normal) and, when Super is pressed and let go with nothing
else pressed in between, presses Super+Space, which opens Start.

Only while Vertex runs on Niri (on KDE, KDE does this itself). Super held with
another key, or with a mouse button (Super+drag), does nothing extra.
"""
import os
import select
import subprocess
import sys
import time

import evdev
from evdev import ecodes as e

NAME = "Vertex Super key"
META = (e.KEY_LEFTMETA, e.KEY_RIGHTMETA)
TAP = 0.6   # longer than this is a hold, not a tap


class Tap:
    """Super pressed and released on its own, quickly enough = a tap."""

    def __init__(self):
        self.down_at = None
        self.other = False

    def feed(self, code, value, now):
        """value: 1 press, 0 release, 2 repeat. Returns True on a tap."""
        if code in META:
            if value == 1:
                self.down_at, self.other = now, False
            elif value == 0 and self.down_at is not None:
                tap = not self.other and (now - self.down_at) <= TAP
                self.down_at = None
                return tap
            return False
        if value == 1 and self.down_at is not None:
            self.other = True
        return False


def niri_running():
    return subprocess.run(["pgrep", "-x", "niri"], stdout=subprocess.DEVNULL).returncode == 0


def devices():
    out = []
    for path in evdev.list_devices():
        try:
            d = evdev.InputDevice(path)
        except OSError:
            continue
        if d.name == NAME:
            continue
        keys = d.capabilities().get(e.EV_KEY, [])
        if e.KEY_LEFTMETA in keys or e.BTN_LEFT in keys:
            out.append(d)
        else:
            d.close()
    return out


def main():
    ui = evdev.UInput({e.EV_KEY: [e.KEY_LEFTMETA, e.KEY_SPACE]}, name=NAME)
    tap = Tap()
    devs, last_scan = devices(), time.monotonic()
    while True:
        if time.monotonic() - last_scan > 10:          # keyboards plugged in later
            for d in devs:
                d.close()
            devs, last_scan = devices(), time.monotonic()
        if not devs:
            time.sleep(2)
            continue
        try:
            r, _, _ = select.select(devs, [], [], 2)
        except (OSError, ValueError):
            devs = []
            continue
        for d in r:
            try:
                events = list(d.read())
            except OSError:
                devs = [x for x in devs if x is not d]
                continue
            for ev in events:
                if ev.type != e.EV_KEY:
                    continue
                if tap.feed(ev.code, ev.value, time.monotonic()) and niri_running():
                    for code, val in ((e.KEY_LEFTMETA, 1), (e.KEY_SPACE, 1), (e.KEY_SPACE, 0), (e.KEY_LEFTMETA, 0)):
                        ui.write(e.EV_KEY, code, val)
                        ui.syn()


if __name__ == "__main__":
    sys.exit(main())
