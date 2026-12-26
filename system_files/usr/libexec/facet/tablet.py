#!/usr/bin/env python3
"""6.3: touch screens and tablets (Settings > Touch & tablet).

  tablet.py run                  keep it going (Vertex Core starts this; the fallback too)
  tablet.py status               everything Settings and the shell show
  tablet.py look                 only what this PC has: the sign-in screen uses it
  tablet.py set KEY VALUE        mode auto|on|off, rotate on|off, keys auto|on|off, swipe on|off
  tablet.py turn                 turn the screen a quarter by hand
  tablet.py switch on|off        Niri says the cover was folded back (config.kdl)
  tablet.py export | import      for backups and going back

On a PC without a touch screen it only looks now and then, and nothing changes.
Tablet mode by itself: there's a touch screen, and either no keyboard is attached or
the keyboard is folded behind. The screen turns by itself only in tablet mode, like
Windows does, from the motion sensor (iio-sensor-proxy).
"""
import glob
import json
import os
import re
import select
import signal
import socket
import subprocess
import sys
import time

LIB = os.path.dirname(os.path.abspath(__file__))
CONFIG = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "facet", "tablet.json")
RUNTIME = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "/tmp", "vertex")
SOCK, FOLDED = (os.path.join(RUNTIME, n) for n in ("tablet.sock", "tablet-folded"))
SHOWS = os.path.join(os.path.dirname(RUNTIME), "vertex-tablet.json")     # (every Vertex app's Theme.qml watches it)
SYS, UDEV = os.environ.get("VERTEX_TABLET_SYS") or "/sys/class/input", os.environ.get("VERTEX_TABLET_UDEV") or "/run/udev/data"
NIRI = os.environ.get("VERTEX_NIRI", "niri")
CHOICES = {"mode": ("auto", "on", "off"), "rotate": ("on", "off"), "keys": ("auto", "on", "off"), "swipe": ("on", "off")}
# which way up the tablet is held -> Niri's turn (it counts counter-clockwise)
TURNS = {"normal": "normal", "left-up": "90", "bottom-up": "180", "right-up": "270"}
NEXT = {"normal": "90", "90": "180", "180": "270", "270": "normal"}
KEY_A, KEY_Z = 30, 44


def read(path, bad):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return json.loads(f.read(100_000))
    except (OSError, ValueError, RecursionError):
        return bad


def clean(d):
    d = d if isinstance(d, dict) else {}
    return {k: d[k] if isinstance(d.get(k), str) and d[k] in v else v[0] for k, v in CHOICES.items()}


def write(path, text):
    os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
    tmp = "%s.%d.tmp" % (path, os.getpid())
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)


def text(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read(20_000)
    except OSError:
        return ""


def nudge(what=b"x"):
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as s:
            s.setblocking(False)
            s.sendto(what, SOCK)
    except OSError:
        pass


def bit(caps, n):
    """Is key number n in a capabilities line (64-bit words, the highest first)?"""
    words = caps.split()
    i = len(words) - 1 - n // 64
    try:
        return i >= 0 and bool(int(words[i], 16) >> (n % 64) & 1)
    except ValueError:
        return False


def devices():
    """(a touch screen, a real keyboard, a pen, a fold sensor)"""
    touch = keyboard = pen = fold = False
    for e in glob.glob(os.path.join(SYS, "event*")):
        kinds = text(os.path.join(UDEV, "c" + text(os.path.join(e, "dev")).strip()))
        touch = touch or "ID_INPUT_TOUCHSCREEN=1" in kinds
        pen = pen or ("ID_INPUT_TABLET=1" in kinds and "ID_INPUT_TABLET_PAD=1" not in kinds)
        caps = os.path.join(e, "device", "capabilities")
        fold = fold or bit(text(os.path.join(caps, "sw")), 1)          # SW_TABLET_MODE
        if "ID_INPUT_KEYBOARD=1" in kinds or "ID_INPUT_KEY=1" in kinds:
            letters = text(os.path.join(caps, "key"))
            where = os.path.realpath(os.path.join(e, "device"))
            # made by a program (Steam, our own), not something you can press; Bluetooth ones are "uhid"
            made = "/devices/virtual/" in where and "/uhid/" not in where
            keyboard = keyboard or (bit(letters, KEY_A) and bit(letters, KEY_Z) and not made)
    return touch, keyboard, pen, fold


def outputs():
    try:
        d = json.loads(subprocess.run([NIRI, "msg", "--json", "outputs"], capture_output=True, text=True, timeout=10).stdout or "{}")
        return d if isinstance(d, dict) else {}
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return {}


def builtin(outs):
    """The screen that's part of the tablet, or None."""
    for n in sorted(outs):
        if re.match(r"^(eDP|DSI|LVDS)-[A-Za-z0-9-]{1,20}$", n) and isinstance(outs[n], dict) and outs[n].get("logical"):
            return n
    return None


def turned(outs, name):
    t = str((outs.get(name, {}).get("logical") or {}).get("transform", "Normal")).lower().lstrip("_")
    return t if t in NEXT else "normal"


def turn(to, outs=None):
    outs = outputs() if outs is None else outs
    name = builtin(outs)
    if name is None or to not in NEXT:
        return False
    if turned(outs, name) == to:
        return True
    try:
        return subprocess.run([NIRI, "msg", "output", name, "transform", to], capture_output=True, timeout=10).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def state(cfg, folded, has):
    touch, keyboard, pen, fold = has
    by_itself = touch and (folded or not keyboard)
    tablet = cfg["mode"] == "on" or (cfg["mode"] == "auto" and by_itself)
    # the on-screen keyboard comes up by itself: in tablet mode, or always if you like
    keys = cfg["keys"] == "on" or (cfg["keys"] == "auto" and tablet and (folded or not keyboard))
    return {"touch": touch, "keyboard": keyboard, "pen": pen, "fold": fold, "folded": folded, "tablet": tablet, "keys": keys, "swipe": tablet and cfg["swipe"] == "on"}


class Sensor:
    """The motion sensor, through monitor-sensor. Without one it's just quiet."""

    def __init__(self):
        self.p, self.buf, self.way, self.again, self.there = None, b"", None, 0.0, False

    def start(self, now):
        if self.p is not None or now < self.again:
            return
        self.again = now + 300
        try:
            self.p = subprocess.Popen(["monitor-sensor", "--accel"], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
            os.set_blocking(self.p.stdout.fileno(), False)
        except OSError:
            self.p = None

    def stop(self):
        if self.p is not None:
            self.p.terminate()
            try:
                self.p.wait(3)
            except subprocess.TimeoutExpired:
                self.p.kill()
                self.p.wait()
            self.p.stdout.close()
        self.p, self.buf, self.way, self.again = None, b"", None, 0.0

    def read(self):
        """What it said since; False once it has ended."""
        try:
            b = self.p.stdout.read()
        except OSError:
            b = None
        if b == b"":
            self.p.wait()
            self.p.stdout.close()
            self.p, self.buf = None, b""        # tried again after `again`
            return
        lines = (self.buf + (b or b"")).split(b"\n")
        self.buf = lines.pop()[-500:]
        for l in lines:
            if b"No accelerometer" in l:
                self.there = False
            m = re.search(rb"(?:orientation changed: |Has accelerometer \(orientation: )([a-z-]+)", l)
            if m:
                self.there = True
                w = m.group(1).decode()
                if w in TURNS:                  # "undefined" while it lies flat: stay as it is
                    self.way = w


def run():
    os.makedirs(RUNTIME, mode=0o700, exist_ok=True)
    try:
        os.unlink(SOCK)
    except OSError:
        pass
    s = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
    s.bind(SOCK)
    os.chmod(SOCK, 0o600)
    s.setblocking(False)
    sensor, last, has, seen, was, shown, screen = Sensor(), None, None, None, None, None, None

    def end(*_):
        raise SystemExit(0)
    signal.signal(signal.SIGTERM, end)
    signal.signal(signal.SIGINT, end)
    try:
        while True:
            now = time.monotonic()
            try:                                # something was plugged in or taken off
                key = sorted(os.listdir(SYS))
            except OSError:
                key = []
            if key != seen or has is None:
                seen, has = key, devices()
                screen = builtin(outputs()) if has[0] else None      # touches belong to this one
            cfg = clean(read(CONFIG, {}))
            v = state(cfg, os.path.exists(FOLDED), has)
            auto = v["touch"] and v["tablet"] and cfg["rotate"] == "on"
            if auto:
                sensor.start(now)
                want = TURNS.get(sensor.way)
            else:
                sensor.stop()
                # the keyboard is back on: the right way up again (not when you locked it, or turned it by hand)
                want = "normal" if last is not None and last["tablet"] and not v["tablet"] and shown not in (None, "normal") else None
            if want is not None and want != shown and turn(want):
                shown = want
            v.update(sensor=sensor.there, turned=shown or "normal", screen=screen)
            if v != last:
                write(SHOWS, json.dumps(v))
                if was != (v["tablet"], v["touch"]) and (was is not None or v["touch"]):
                    was = (v["tablet"], v["touch"])     # windows fill the screen in tablet mode
                    try:
                        subprocess.run([os.path.join(LIB, "niri-config")], capture_output=True, timeout=30)
                    except (OSError, subprocess.TimeoutExpired):
                        pass
                    if shown not in (None, "normal"):   # (its new settings put the screen back)
                        time.sleep(0.5)
                        turn(shown)
                was = (v["tablet"], v["touch"])
                last = v
            fds = [s] + ([sensor.p.stdout] if sensor.p is not None else [])
            got = select.select(fds, [], [], 2 if v["touch"] else 5)[0]
            if s in got:
                try:
                    while True:
                        if s.recv(16) == b"turn":
                            outs = outputs()
                            n = builtin(outs)
                            if n and turn(NEXT[turned(outs, n)], outs):
                                shown = NEXT[turned(outs, n)]
                                sensor.way = None       # until you turn the tablet itself
                except OSError:
                    pass
            if sensor.p is not None and sensor.p.stdout in got:
                sensor.read()
    finally:
        sensor.stop()
        for p in (SOCK, SHOWS):
            try:
                os.unlink(p)
            except OSError:
                pass


def status():
    cfg = clean(read(CONFIG, {}))
    v = read(SHOWS, None)
    if not isinstance(v, dict):
        v = dict(state(cfg, os.path.exists(FOLDED), devices()), sensor=False, turned="normal", screen=None)
    return dict(v, ok=True, set=cfg)


def main(a):
    if a == ["run"]:
        return run()
    if a == ["status"]:
        print(json.dumps(status()))
        return 0
    if a == ["look"]:
        print(json.dumps(state(clean({}), False, devices())))
        return 0
    if len(a) == 3 and a[0] == "set" and a[2] in CHOICES.get(a[1], ()):
        write(CONFIG, json.dumps(dict(clean(read(CONFIG, {})), **{a[1]: a[2]})))
        nudge()
        time.sleep(0.4)
        print(json.dumps(status()))
        return 0
    if a == ["turn"]:
        nudge(b"turn")
        return 0
    if a in (["switch", "on"], ["switch", "off"]):
        if a[1] == "on":
            write(FOLDED, "")
        elif os.path.exists(FOLDED):
            os.unlink(FOLDED)
        nudge()
        return 0
    if a == ["export"]:
        print(json.dumps(clean(read(CONFIG, {}))))
        return 0
    if a == ["import"]:
        write(CONFIG, json.dumps(clean(json.loads(sys.stdin.read(100_000)))))
        nudge()
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
