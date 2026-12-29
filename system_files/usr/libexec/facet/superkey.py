#!/usr/bin/python3 -I
"""Alloy 3.3.0: tap the Windows (Super) key on its own to open Start.

Niri can't bind a lone Super key, so this small system service watches the
keyboards (it only reads them, never takes them over, so games and anti-cheat
see the keyboard as normal) and, when Super is pressed and let go with nothing
else pressed in between, presses Super+Space, which opens Start.

Only while Alloy runs on Niri (on KDE, KDE does this itself). Super held with
another key, or with a mouse button (Super+drag), does nothing extra.
"""
import os
import select
import subprocess
import sys
import time

import evdev
from evdev import ecodes as e

NAME = "Alloy Super key"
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


def stamp(path):
    """Which device this is: a number is used again when something else is plugged in."""
    try:
        st = os.stat(path)
        return path, st.st_ino, st.st_ctime
    except OSError:
        return path, 0, 0


def devices(devs, known):
    """Keyboards and mice, keeping the open ones. Every device was opened again every 10 seconds,
    which could swallow a tap and makes some mice stutter; now only new ones are."""
    now = {stamp(p) for p in evdev.list_devices()}
    out = []
    for d in devs:
        if d.where in now:
            out.append(d)
        else:
            d.close()
    for where in sorted(now - known):
        try:
            d = Found(evdev.InputDevice(where[0]), where)
        except OSError:
            now.discard(where)          # try it again next time
            continue
        if d.name == NAME:
            continue
        keys = d.capabilities().get(e.EV_KEY, [])
        if e.KEY_LEFTMETA in keys or e.BTN_LEFT in keys:
            out.append(d)
        else:
            d.close()
    return out, now


class Found:
    """An open device and where it was found."""

    def __init__(self, dev, where):
        self.dev, self.where = dev, where

    def __getattr__(self, name):
        return getattr(self.dev, name)

    def fileno(self):
        return self.dev.fd


def main():
    ui = evdev.UInput({e.EV_KEY: [e.KEY_LEFTMETA, e.KEY_SPACE]}, name=NAME)
    tap = Tap()
    (devs, known), last_scan = devices([], set()), time.monotonic()
    while True:
        if time.monotonic() - last_scan > 10:          # keyboards plugged in later
            (devs, known), last_scan = devices(devs, known), time.monotonic()
        if not devs:
            time.sleep(2)
            continue
        try:
            r, _, _ = select.select(devs, [], [], 2)
        except (OSError, ValueError):
            for d in devs:
                d.close()
            devs, known, last_scan = [], set(), 0.0
            time.sleep(0.2)
            continue
        for d in r:
            try:
                events = list(d.read())
            except OSError:
                devs = [x for x in devs if x is not d]
                known.discard(d.where)
                d.close()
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
