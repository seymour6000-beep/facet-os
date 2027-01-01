#!/usr/bin/env python3
"""6.2: Corsair lights, DPI, buttons, keys and macros (Settings > Corsair).

  gear.py run          keep it going (Alloy Core starts this; the fallback too)
  gear.py status       everything Settings shows
  gear.py edit         the same after each line of JSON on stdin: {"set": {...}}, {"button": "16", "act": {...}}, {}
  gear.py get lights|dpi        what a rule or a game has set now, or "mine"
  gear.py use lights|dpi VALUE  the same, until "mine" (kept only until you sign out)
  gear.py accent #RRGGBB        the shell says which accent is showing
  gear.py export | import       for backups and going back

OpenLinkHub does the talking to the mouse and keyboard: built into Alloy, with its web
page taken out. It listens on a private socket only this account can open, and touches only
the devices named in KINDS. It runs only while one of them is plugged in and Alloy is
switched on for them; when it stops, they go back to what's saved in their own memory.
"""
import colorsys
import http.client
import json
import os
import re
import select
import shutil
import signal
import socket
import stat
import subprocess
import sys
import threading
import time

CONFIG = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "facet", "gear.json")
STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "facet", "gear")
RUNTIME = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "/tmp", "vertex")
SOCK, API, SHOWS = (os.path.join(RUNTIME, n) for n in ("gear.sock", "gear.api", "gear.json"))
ACCENT, OVER = os.path.join(RUNTIME, "gear-accent"), os.path.join(RUNTIME, "gear-over.json")
HOME = os.environ.get("VERTEX_GEAR_HOME") or "/usr/lib/vertex-gear"
HID = os.environ.get("VERTEX_GEAR_HID") or "/sys/bus/hid/devices"
TRUCK = os.environ.get("ALLOY_DASH_LIVE") or "/dev/shm/alloy-truck.json"     # the Logbook's add-on, while you drive
KINDS = {0x2B2E: "mouse", 0x1BDC: "mouse", 0x1BA6: "mouse", 0x2B00: "mouse", 0x1B7F: "mouse", 0x1BFD: "keyboard", 0x1BFF: "keyboard", 0x2B0A: "keyboard"}

HEX = re.compile(r"^#[0-9a-f]{6}$")
OWN = re.compile(r"^m-\d{1,4}$")
# id, name, does your colour matter, keyboard only
EFFECTS = [("still", "Still", True, False), ("breathe", "Breathing", True, False), ("wave", "Wave", True, False), ("candle", "Candle", True, False),
           ("storm", "Storm", True, False), ("spin", "Spinning", True, True), ("rainbow", "Rainbow", False, False), ("pastel", "Soft rainbow", False, False),
           ("water", "Drifting colours", False, False), ("random", "Changing colours", False, False)]
UPSTREAM = {"still": "static", "breathe": "colorpulse", "wave": "wave", "candle": "flickering", "storm": "storm", "spin": "spinner", "rainbow": "rainbow",
            "pastel": "pastelrainbow", "water": "watercolor", "random": "colorwarp"}
LIGHTS = {"on": True, "color": "accent", "effect": "still", "speed": 5, "brightness": 80}
DPI, AIM = [400, 800, 1200, 1600, 3200], 200
BUTTONS = [("4", "Wheel click"), ("8", "Forward"), ("16", "Back"), ("32", "DPI button")]
KEYS = {1: "Esc", 12: "-", 13: "=", 14: "Backspace", 15: "Tab", 26: "[", 27: "]", 28: "Enter", 29: "Ctrl", 39: ";", 40: "'", 41: "`", 42: "Shift", 43: "\\", 51: ",",
        52: ".", 53: "/", 54: "Right Shift", 55: "Numpad *", 56: "Alt", 57: "Space", 58: "Caps Lock", 69: "Num Lock", 74: "Numpad -", 78: "Numpad +", 82: "Numpad 0",
        83: "Numpad .", 87: "F11", 88: "F12", 96: "Numpad Enter", 97: "Right Ctrl", 98: "Numpad /", 99: "Print Screen", 100: "Right Alt", 102: "Home", 103: "Up", 104: "Page Up",
        105: "Left", 106: "Right", 107: "End", 108: "Down", 109: "Page Down", 110: "Insert", 111: "Delete", 113: "Mute", 114: "Volume down", 115: "Volume up",
        119: "Pause", 125: "Windows key", 127: "Menu", 163: "Next song", 164: "Play or pause", 165: "Previous song", 166: "Stop"}
for _row, _at in (("1234567890", 2), ("QWERTYUIOP", 16), ("ASDFGHJKL", 30), ("ZXCVBNM", 44)):
    KEYS.update({_at + _i: _c for _i, _c in enumerate(_row)})
KEYS.update({59 + i: "F%d" % (i + 1) for i in range(10)})
KEYS.update({183 + i: "F%d" % (i + 13) for i in range(12)})
KEYS.update({c: "Numpad " + n for n, c in zip("789456123", (71, 72, 73, 75, 76, 77, 79, 80, 81))})
CLICKS = {272: "Left click", 273: "Right click", 274: "Wheel click", 275: "Back", 276: "Forward"}
# where the K70 Core reports a key (its USB number), as the key Linux sees
_LETTERS = [30, 48, 46, 32, 18, 33, 34, 35, 23, 36, 37, 38, 50, 49, 24, 25, 16, 19, 31, 20, 22, 47, 17, 45, 21, 44]
PLACES = {4 + i: c for i, c in enumerate(_LETTERS + list(range(2, 12)))}
PLACES.update({40: 28, 41: 1, 42: 14, 43: 15, 44: 57, 45: 12, 46: 13, 47: 26, 48: 27, 49: 43, 50: 43, 51: 39, 52: 40, 53: 41, 54: 51, 55: 52, 56: 53, 57: 58, 68: 87, 69: 88, 70: 99,
               72: 119, 73: 110, 74: 102, 75: 104, 76: 111, 77: 107, 78: 109, 79: 106, 80: 105, 81: 108, 82: 103, 83: 69, 84: 98, 85: 55, 86: 74, 87: 78, 88: 96, 89: 79, 90: 80, 91: 81,
               92: 75, 93: 76, 94: 77, 95: 71, 96: 72, 97: 73, 98: 82, 99: 83, 100: 86, 101: 127, 105: 29, 106: 42, 107: 56, 108: 125, 109: 97, 110: 54, 111: 100})
PLACES.update({58 + i: 59 + i for i in range(10)})


# ---------------------------------------------------------------- your settings
def whole(v, lo, hi):
    return type(v) is int and lo <= v <= hi


def lights(d):
    d = d if isinstance(d, dict) else {}
    c = d.get("color")
    c = c.lower() if isinstance(c, str) else c
    return {"on": d.get("on") is not False, "color": c if c == "accent" or (isinstance(c, str) and HEX.match(c)) else "accent",
            "effect": d["effect"] if isinstance(d.get("effect"), str) and d["effect"] in UPSTREAM else "still",
            "speed": d["speed"] if whole(d.get("speed"), 1, 10) else 5, "brightness": d["brightness"] if whole(d.get("brightness"), 5, 100) else 80}


def step(s):
    """One step of a macro: keys together, some text, or a wait."""
    if not isinstance(s, dict):
        return None
    k = s.get("keys")
    if isinstance(k, list) and 1 <= len(k) <= 4 and all(type(x) is int and x in KEYS for x in k):
        return {"keys": list(dict.fromkeys(k))}
    if whole(s.get("wait"), 10, 10000):
        return {"wait": s["wait"]}
    t = s.get("text")
    if isinstance(t, str) and t and len(t) <= 200 and all(" " <= c <= "~" for c in t):
        return {"text": t}
    return None


def act(a, macros, mouse):
    """What a button or key does, or None for its normal job."""
    if not isinstance(a, dict):
        return None
    do = a.get("do")
    if do == "keys":
        s = step({"keys": a.get("keys")})
        return dict(s, do="keys") if s else None
    if do == "click" and type(a.get("click")) is int and a["click"] in CLICKS:
        return {"do": "click", "click": a["click"]}
    if do == "macro" and isinstance(a.get("macro"), str) and a["macro"] in macros:
        return {"do": "macro", "macro": a["macro"]}
    if do == "none" or (mouse and do in ("dpi", "aim")):
        return {"do": do}
    return None


def clean(d):
    """Anything wrong is left out, so a damaged file is only a reset."""
    d = d if isinstance(d, dict) else {}
    macros, seen = [], set()
    for m in d.get("macros") if isinstance(d.get("macros"), list) else []:
        if isinstance(m, dict) and isinstance(m.get("id"), str) and OWN.match(m["id"]) and m["id"] not in seen and isinstance(m.get("name"), str) and isinstance(m.get("steps"), list):
            name = " ".join(m["name"].split())[:30]
            if name and len(macros) < 50:
                seen.add(m["id"])
                macros.append({"id": m["id"], "name": name, "steps": [s for s in map(step, m["steps"][:50]) if s]})
    part = {k: d[k] if isinstance(d.get(k), dict) else {} for k in ("lights", "buttons", "keys")}
    dpi = d.get("dpi")
    return {"use": d.get("use") is True, "together": d.get("together") is not False, "signals": d.get("signals") is not False,
            "cab": [k for k, _ in CAB if k in d["cab"]] if isinstance(d.get("cab"), list) else [k for k, _ in CAB],
            "lights": {k: lights(part["lights"].get(k)) for k in ("mouse", "keyboard")},
            "dpi": list(dpi) if isinstance(dpi, list) and len(dpi) == 5 and all(whole(x, 100, 26000) for x in dpi) else list(DPI),
            "aim": d["aim"] if whole(d.get("aim"), 100, 26000) else AIM,
            "buttons": {k: a for k, a in ((k, act(part["buttons"].get(k), seen, True)) for k, _ in BUTTONS) if a},
            "keys": {k: a for k, a in ((k, act(v, seen, False)) for k, v in part["keys"].items() if k.isdigit() and len(k) < 4 and int(k) in PLACES.values()) if a},
            "macros": macros}


def read(path, bad):
    try:
        with open(path, encoding="utf-8") as f:
            return json.loads(f.read(1_000_000))
    except (OSError, ValueError, RecursionError):
        return bad


def load():
    return clean(read(CONFIG, {}))


def write(path, text):
    os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
    tmp = "%s.%d.tmp" % (path, os.getpid())
    with open(tmp, "w", encoding="utf-8") as f:
        f.write(text)
    os.replace(tmp, path)


def nudge(what=b"x"):
    try:                                    # the running part looks right away
        with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as s:
            s.setblocking(False)
            s.sendto(what, SOCK)
    except OSError:
        pass


def save(d):
    write(CONFIG, json.dumps(clean(d), indent=1, ensure_ascii=False))
    nudge()


def over():
    """What a rule or a game has set for now."""
    o = read(OVER, {})
    o = o if isinstance(o, dict) else {}
    return {"lights": o["lights"] if light_word(o.get("lights")) else "mine", "dpi": o["dpi"] if whole(o.get("dpi"), 100, 26000) else "mine"}


def light_word(v):
    return isinstance(v, str) and (v in ("off", "accent", "mine") or v in UPSTREAM or bool(HEX.match(v)))


def accent():
    try:
        with open(ACCENT, encoding="utf-8") as f:
            c = f.read(20).strip().lower()
        return c if HEX.match(c) else "#5b6cff"
    except (OSError, ValueError):
        return "#5b6cff"


# ---------------------------------------------------------------- OpenLinkHub
def rgb(c, dim=1.0):
    return {"red": round(int(c[1:3], 16) * dim), "green": round(int(c[3:5], 16) * dim), "blue": round(int(c[5:7], 16) * dim), "brightness": 1}


def lamp(c):
    """A colour from the screen, made to look like itself on a light: pale ones come out white."""
    h, s, v = colorsys.rgb_to_hsv(*(int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)))
    if s < 0.12:
        return c
    return "#%02x%02x%02x" % tuple(round(x * 255) for x in colorsys.hsv_to_rgb(h, min(1.0, s * 1.35), max(v, 0.85)))


class Call(http.client.HTTPConnection):
    def __init__(self):
        super().__init__("vertex", timeout=8)

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX)
        self.sock.settimeout(8)
        self.sock.connect(API)


def ask(method, path, body=None):
    c = Call()
    try:
        c.request(method, path, None if body is None else json.dumps(body), {"Content-Type": "application/json"})
        r = json.loads(c.getresponse().read(20_000_000))
        return r if isinstance(r, dict) else {}
    except (OSError, ValueError, http.client.HTTPException):
        return {}
    finally:
        c.close()


def did(method, path, body):
    return ask(method, path, body).get("status") == 1


def plugged():
    """The kinds of our devices that are plugged in."""
    try:
        names = os.listdir(HID)
    except OSError:
        return set()
    out = set()
    for n in names:
        m = re.match(r"^[0-9A-Fa-f]{4}:1B1C:([0-9A-Fa-f]{4})\.", n, re.I)
        if m and int(m.group(1), 16) in KINDS:
            out.add(KINDS[int(m.group(1), 16)])
    return out


class Hub:
    """OpenLinkHub, and what we've told it so far."""

    def __init__(self):
        self.p, self.told, self.keys, self.macros, self.tries, self.again, self.since, self.problem = None, {}, {}, {}, 0, 0.0, 0.0, ""
        self.stage = os.path.join(RUNTIME, "gear")
        self.game_step, self.made = None, 0
        self.board = None                       # (which run of it, the keyboard) for the turn signals

    def running(self):
        return self.p is not None and self.p.poll() is None

    def start(self):
        self.remember()                         # (it may have stopped by itself)
        shutil.rmtree(self.stage, ignore_errors=True)
        os.makedirs(os.path.join(self.stage, "static/css/themes"), mode=0o700)
        shutil.copytree(os.path.join(HOME, "database"), os.path.join(self.stage, "database"), copy_function=shutil.copyfile)
        self.fix()
        # what it remembers itself: which DPI step you were on, and no flash of its own colours
        for sub in ("profiles", "rgb"):
            for n in os.listdir(os.path.join(STATE, sub)) if os.path.isdir(os.path.join(STATE, sub)) else []:
                d = read(os.path.join(STATE, sub, n), None)
                if re.match(r"^[A-Za-z0-9]{1,64}\.json$", n) and isinstance(d, dict) and d:
                    write(os.path.join(self.stage, "database", sub, n), json.dumps(d))
        write(os.path.join(self.stage, "config.json"), json.dumps({"listenPort": 0, "listenAddress": "127.0.0.1", "frontend": False, "metrics": False, "logLevel": "error", "logFile": "",
              "resumeDelay": 2000, "enableGamepad": False, "enableOpenRGBTargetServer": False, "memory": False, "enableMotherboard": False, "enableHwmon": False, "appMonitor": False, "checkDevicePermission": False}))
        try:
            os.unlink(API)
        except OSError:
            pass
        self.told, self.keys, self.macros, self.since = {}, {}, {}, time.monotonic()
        self.p = subprocess.Popen([os.path.join(HOME, "OpenLinkHub")], cwd=self.stage, env=dict(os.environ, VERTEX_GEAR_SOCKET=API), stdin=subprocess.DEVNULL,
                                  stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def fix(self):
        """Two things in its own files: colours at full strength, and Caps Lock, which has the
        number of the = key on the K70 Core (changing one would change the other)."""
        path = os.path.join(self.stage, "database", "rgb.json")
        d = read(path, {})
        for p in d.get("profiles", {}).values():
            for k in ("start", "middle", "end"):
                if isinstance(p.get(k), dict) and p[k].get("brightness"):
                    p[k]["brightness"] = 1
        write(path, json.dumps(d))
        for n in ("k70core.json", "k70core-fr.json"):
            path = os.path.join(self.stage, "database", "keyboard", n)
            d, seen = read(path, {}), set()
            for row in d.get("row", {}).values():
                for i in list(row.get("keys", {})):
                    if i in seen and (row["keys"][i].get("keyData") or [0])[0] == 57:
                        row["keys"]["60"] = row["keys"].pop(i)
                seen |= set(row.get("keys", {}))
            write(path, json.dumps(d))

    def stop(self):
        if self.p is None:
            return
        self.remember()
        self.p.terminate()                      # it hands the devices back to their own memory first
        try:
            self.p.wait(6)
        except subprocess.TimeoutExpired:
            self.p.kill()
            self.p.wait()
        self.p = None
        shutil.rmtree(self.stage, ignore_errors=True)

    def remember(self):
        for sub in ("profiles", "rgb"):
            at = os.path.join(self.stage, "database", sub)
            for n in os.listdir(at) if os.path.isdir(at) else []:
                d = read(os.path.join(at, n), None)
                if n.endswith(".json") and isinstance(d, dict) and d and d != read(os.path.join(STATE, sub, n), None):
                    try:
                        write(os.path.join(STATE, sub, n), json.dumps(d))
                    except OSError:
                        pass

    def devices(self):
        """{"mouse": {...}, "keyboard": {...}} as OpenLinkHub knows them."""
        out = {}
        for serial, d in (ask("GET", "/api/devices/").get("devices") or {}).items():
            kind = {"HARPOON V2": "mouse", "K70 CORE RGB": "keyboard"}.get(d.get("Product"))
            if kind and (kind not in out or not out[kind].get("Usb")):      # on its cable: the same mouse, seen twice
                full = ask("GET", "/api/devices/" + serial).get("device")
                if isinstance(full, dict) and isinstance(full.get("DeviceProfile"), dict):
                    out[kind] = dict(full, serial=serial)
        return out

    def codes(self):
        """Its own number for each key, by the number Linux uses."""
        if not self.keys:
            for w in ("media", "keyboard", "mouse"):
                for k, v in (ask("GET", "/api/input/" + w).get("data") or {}).items():
                    self.keys.setdefault(v.get("CommandCode"), int(k))
        return self.keys

    def macro(self, steps):
        """The number of a macro with these steps, made if it isn't there yet."""
        name = json.dumps(steps)
        if name in self.macros:
            return self.macros[name]
        self.made += 1
        n = "vertex%d" % self.made
        if not did("PUT", "/api/macro/new", {"macroName": n}):
            return None
        got = [int(k) for k, v in (ask("GET", "/api/macro/").get("data") or {}).items() if v.get("name", v.get("Name")) == n]
        if not got:
            return None
        i, hold = 0, []
        for s in steps:
            todo = [{"macroType": 3, "macroValue": self.codes().get(k)} for k in s.get("keys", [])]
            if "wait" in s:
                todo = [{"macroType": 5, "macroDelay": s["wait"]}]
            elif "text" in s:
                todo = [{"macroType": 6, "macroText": s["text"], "textDelayMs": 12, "textDelayJitterMs": 0}]
            for j, t in enumerate(todo):
                if not did("POST", "/api/macro/newValue", dict(t, macroId=got[0])):
                    return None
                if "keys" in s and j < len(todo) - 1:
                    hold.append(i)              # Ctrl stays down for the C after it
                i += 1
        for i in hold:                          # (last: it won't have a macro of only held keys)
            if not did("POST", "/api/macro/updateValue", {"macroId": got[0], "macroIndex": i, "pressAndHold": True, "textDelayMs": 12}):
                return None
        self.macros[name] = got[0]
        return got[0]

    def assign(self, path, serial, index, a, cfg):
        q = {"deviceId": serial, "keyIndex": index, "enabled": a is None, "keyAssignmentType": 0, "keyAssignmentValue": 0, "pressAndHold": False}
        steps = None
        if a and a["do"] == "keys":
            if len(a["keys"]) == 1:
                q.update(keyAssignmentType=3, keyAssignmentValue=self.codes().get(a["keys"][0], 0), pressAndHold=True)
            else:
                steps = [{"keys": a["keys"]}]
        elif a and a["do"] == "click":
            q.update(keyAssignmentType=9, keyAssignmentValue=self.codes().get(a["click"], 0), pressAndHold=True)
        elif a and a["do"] == "macro":
            steps = next((m["steps"] for m in cfg["macros"] if m["id"] == a["macro"]), [])
        elif a and a["do"] == "dpi":
            q.update(keyAssignmentType=2)
        elif a and a["do"] == "aim":
            q.update(keyAssignmentType=8, pressAndHold=True)
        if steps:                               # an empty macro does nothing, like "none"
            n = self.macro(steps)
            if n is None:
                return False
            q.update(keyAssignmentType=10, keyAssignmentValue=n)
        return did("POST", path, q)

    def tell(self, serial, what, value, do):
        """Say it once; again only when it's different, or when it didn't work."""
        t = self.told.setdefault(serial, {})
        if t.get(what) != value and do():
            t[what] = value

    def light(self, kind, serial, l):
        name = UPSTREAM[l["effect"] if l["effect"] != "spin" or kind == "keyboard" else "breathe"]
        c = lamp(l["color"])
        end = {"colorpulse": rgb(c, 0), "wave": rgb(c, 0.25), "flickering": rgb(c, 0.45), "spinner": rgb(c, 0), "storm": rgb("#ffffff")}.get(name, rgb(c))
        start = rgb(c, 0.25) if name == "storm" else rgb(c)
        if not l["on"]:
            name, start, end = "static", rgb("#000000"), rgb("#000000")
        self.tell(serial, "brightness", l["brightness"], lambda: did("POST", "/api/brightness/gradual", {"deviceId": serial, "brightness": l["brightness"]}))
        self.tell(serial, "lights", [name, start, end, l["speed"]], lambda:
                  did("PUT", "/api/color/change", {"deviceId": serial, "profile": name, "startColor": start, "endColor": end, "middleColor": rgb(c), "speed": 11 - l["speed"]})
                  and did("POST", "/api/color", {"deviceId": serial, "channelId": 0, "profile": name}))

    def apply(self, cfg, o, col, devs):
        for kind, d in devs.items():
            serial = d["serial"]
            if kind == "mouse" and d.get("Connected") is not True:
                continue                        # asleep or off: when it's back
            l = dict(cfg["lights"]["mouse" if cfg["together"] else kind])
            if o["lights"] == "off":
                l["on"] = False
            elif o["lights"] == "accent" or o["lights"].startswith("#"):
                l.update(on=True, color=o["lights"], effect="still")
            elif o["lights"] != "mine":
                l.update(on=True, effect=o["lights"])
            if l["color"] == "accent":
                l["color"] = col
            self.light(kind, serial, l)
            if kind == "mouse":
                stages = cfg["dpi"] + [cfg["aim"]]
                now = d["DeviceProfile"].get("Profile")
                if o["dpi"] == "mine":
                    self.game_step = None
                elif self.game_step is None and whole(now, 0, 4):
                    self.game_step = now
                if self.game_step is not None:
                    stages[self.game_step] = o["dpi"]
                self.tell(serial, "dpi", stages, lambda: did("POST", "/api/mouse/dpi", {"deviceId": serial, "stages": {str(i): v for i, v in enumerate(stages)}}))
                for b, _ in BUTTONS:
                    a = cfg["buttons"].get(b)
                    steps = next((m["steps"] for m in cfg["macros"] if a and m["id"] == a.get("macro")), None)
                    self.tell(serial, "b" + b, [a, steps], lambda: self.assign("/api/mouse/updateKeyAssignment", serial, int(b), a, cfg))
            else:
                board = d["DeviceProfile"].get("Keyboards", {}).get(d["DeviceProfile"].get("Profile"), {}).get("row", {})
                for row in board.values():
                    for i, k in row.get("keys", {}).items():
                        code = PLACES.get((k.get("keyData") or [0])[0])
                        if code is None:
                            continue
                        a = cfg["keys"].get(str(code))
                        steps = next((m["steps"] for m in cfg["macros"] if a and m["id"] == a.get("macro")), None)
                        if a is None and k.get("default") is True:
                            self.told.setdefault(serial, {})["k%d" % code] = [None, None]
                        self.tell(serial, "k%d" % code, [a, steps], lambda: self.assign("/api/keyboard/updateKeyAssignment", serial, int(i), a, cfg))


def shows(devs, kinds, problem):
    """What Settings shows about them."""
    out = {"plugged": sorted(kinds), "problem": problem, "mouse": None, "keyboard": None}
    m, k = devs.get("mouse"), devs.get("keyboard")
    if m:
        p = m["DeviceProfile"]
        i = p.get("Profile") if whole(p.get("Profile"), 0, 4) else 0
        v = (p.get("Profiles") or {}).get(str(i), {}).get("Value", 0)
        b = m.get("BatteryLevel")
        out["mouse"] = {"awake": m.get("Connected") is True, "wired": m.get("Usb") is True, "battery": b if whole(b, 1, 100) else None, "step": i, "dpi": v,
                        "last": m.get("LastButton", 0), "presses": m.get("Presses", 0)}
    if k:
        out["keyboard"] = {"brightness": round((k["DeviceProfile"].get("BrightnessLevel") or 0) / 10)}
    return out


class Battery:
    """Says it once at 20 %, and once more at 10 %."""

    def __init__(self):
        self.said = 101

    def look(self, m):
        if not m or not m["battery"] or not m["awake"]:
            return
        b = m["battery"]
        if m["wired"] or b >= 30:
            self.said = 101
        elif b <= 20 and (self.said > 20 or (b <= 10 < self.said)):
            self.said = b
            try:
                subprocess.run(["notify-send", "-a", "Aphelion", "-i", "battery-low", "--", "Mouse battery: %d%%" % b, "Plug in its cable to charge it. You can keep using it."], timeout=10)
            except (OSError, subprocess.TimeoutExpired):
                pass


# 3.3.1: the truck on the keyboard. Keys by their USB number, as the K70 Core reports them.
_ROWS = [[(41, 1), (0, 1), (58, 1), (59, 1), (60, 1), (61, 1), (0, .5), (62, 1), (63, 1), (64, 1), (65, 1), (0, .5), (66, 1), (67, 1), (68, 1), (69, 1), (0, .25), (70, 1), (71, 1), (72, 1)],
         [(k, 1) for k in (53, *range(30, 40), 45, 46)] + [(42, 2), (0, .25), (73, 1), (74, 1), (75, 1), (0, .25), (83, 1), (84, 1), (85, 1), (86, 1)],
         [(43, 1.5)] + [(k, 1) for k in (20, 26, 8, 21, 23, 28, 24, 12, 18, 19, 47, 48)] + [(49, 1.5), (0, .25), (76, 1), (77, 1), (78, 1), (0, .25), (95, 1), (96, 1), (97, 1), (87, 1)],
         [(57, 1.75)] + [(k, 1) for k in (4, 22, 7, 9, 10, 11, 13, 14, 15, 51, 52)] + [(40, 2.25), (0, 3.5), (92, 1), (93, 1), (94, 1)],
         [(106, 1.25), (100, 1)] + [(k, 1) for k in (29, 27, 6, 25, 5, 17, 16, 54, 55, 56)] + [(110, 2.75), (0, 1.25), (82, 1), (0, 1.25), (89, 1), (90, 1), (91, 1), (88, 1)],
         [(105, 1.25), (108, 1.25), (107, 1.25), (44, 6.25), (111, 1.25), (122, 1.25), (101, 1.25), (109, 1.25), (0, .25), (80, 1), (81, 1), (79, 1), (0, .25), (98, 2), (99, 1)]]
ACROSS = {}                                     # where a key is, from 0 (left) to 1 (right)
for _r in _ROWS:
    _x = 0
    for _k, _w in _r:
        if _k:
            ACROSS[_k] = (_x + _w / 2) / 22.5
        _x += _w
ENDS = ((41, 58, 59, 60, 61, 53, 30, 31, 32, 33, 34, 43, 20, 26, 8, 21, 23, 57, 4, 22, 7, 9, 10, 106, 100, 29, 27, 6, 25, 5, 105, 108, 107), tuple(range(70, 100)))
LETTERS = tuple(range(4, 30))
NUMPAD = tuple(range(83, 100))
DIGITS = {"0": 98, **{str(i): 88 + i for i in range(1, 10)}}
BOTTOM = (105, 108, 107, 44, 111, 122, 101, 109)
CAB = [("start", "Starting up"), ("revs", "Engine speed"), ("fuel", "Fuel"), ("brakes", "Brakes and reverse"), ("limit", "Speed limit"), ("speed", "Too fast"), ("lamps", "Warning lamps"), ("done", "Delivery")]
AMBER, DARK, RED, GREEN, WHITE, BLUE, ICE = "ff5a00", "000000", "ff0000", "00ff28", "ffffff", "0028ff", "00b4ff"


def faded(c, by):
    return "%02x%02x%02x" % tuple(round(int(c[i:i + 2], 16) * max(0.0, min(1.0, by))) for i in (0, 2, 4))


KEY_ON, CATCH = 1.9, 0.9                        # seconds each part of starting up takes
BELT, BELT_KEY = 20, 73                         # the seat belt lamp flashes this long after the key: Insert, under the other lamps


def key_on(t):
    """Turning the key, t seconds ago: every lamp comes on and the gauges swing up and back, as
    a truck does to show they all work. Then the lamps go out one after the other."""
    out = dict.fromkeys(ACROSS, DARK)
    swing = max(0.0, min(1.0, 1.35 - abs(t - 0.75) / 0.45))     # up, held for a moment, and back down
    for i in range(12):
        if i < round(12 * swing):
            out[58 + i] = GREEN if i < 7 else AMBER if i < 10 else RED
    for i in range(10):
        if i < round(10 * swing):
            out[30 + i] = WHITE
    glow = min(1.0, t / 0.15)
    for keys, color, until in ((ENDS[0][10:], AMBER, 1.0), (ENDS[1][3:13], AMBER, 1.0), (NUMPAD, ICE, 1.2), (BOTTOM, RED, 1.35), ((70,), BLUE, 1.5), ((71,), RED, 1.65), ((72,), AMBER, 1.8)):
        if t < until:
            out.update({k: faded(color, glow) for k in keys if not (58 <= k < 70 or 30 <= k < 40)})
    return out


def catch(t, after):
    """The engine catches: a warm wave from the middle outwards, and behind it your keys come back."""
    out, head = {}, t / CATCH * 0.85
    for k, x in ACROSS.items():
        far = head - abs(x - 0.45)
        if far < 0:
            out[k] = DARK
        elif far < 0.22:
            out[k] = faded("ffb060" if far < 0.07 else AMBER, 1 - far / 0.3)
        elif k in after:
            out[k] = after[k]
    return out


class Cab(threading.Thread):
    """3.3.1: your truck on the keyboard, while you drive. The ends blink with the turn signals: that
    follows the lamps themselves, so it's in step with the click in the cab. The rest is like a
    dashboard: see keys(). Your own lights stay on every key that isn't needed."""

    def __init__(self, hub):
        super().__init__(daemon=True)
        self.hub, self.signals, self.cab, self.told, self.lit = hub, False, (), None, [-9.0, -9.0]
        self.seen, self.d, self.count, self.cheer, self.fast = None, {}, None, -9.0, False
        self.was, self.keyed, self.caught, self.belt = None, -9.0, -9.0, -99.0       # the power and the engine, and when they came on

    def read(self, now=None):
        """What the game says, or None when nobody's driving."""
        try:
            fd = os.open(TRUCK, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
            with os.fdopen(fd, "rb") as f:
                st = os.fstat(f.fileno())
                if not stat.S_ISREG(st.st_mode) or st.st_uid != os.getuid() or abs((time.time() if now is None else now) - st.st_mtime) > 2:
                    return None
                if (st.st_ino, st.st_mtime_ns) != self.seen:
                    d = json.loads(f.read(8192))
                    self.seen = (st.st_ino, st.st_mtime_ns)
                    self.d = {k: v for k, v in d.items() if type(v) in (int, bool)} if isinstance(d, dict) else {}
                    self.d["miles"] = not isinstance(d, dict) or d.get("game") != "eut2"
                return self.d
        except (OSError, ValueError, RecursionError):
            return None

    def keys(self, d, clock):
        """{a key: its colour}, for what the game says now (None: nothing) at this moment."""
        out, d, gauges = {}, d or {}, ()
        has = d.get
        driving = has("driving") is True
        if driving and has("power") == 1:
            # too fast: from 5 mph over, until you're back at the limit
            self.fast = has("limit", 0) > 0 and abs(has("speed", 0)) - has("limit", 0) > (400 if self.fast else 2235)
            if self.fast and "speed" in self.cab:
                out.update(dict.fromkeys(LETTERS, RED))
            sign = []
            if "limit" in self.cab and has("limit", 0) > 0:
                # in reading order: the first number white, what comes after it light blue.
                # So 65 is a white 6 and a blue 5, and 55 only a blue 5
                n = str(round(has("limit") * 3.6 / 1000 * (0.621371 if has("miles", True) else 1)))
                out.update(dict.fromkeys(NUMPAD, DARK))
                sign = [DIGITS[c] for c in n]
                out.update({DIGITS[c]: ICE if i else WHITE for i, c in enumerate(n)})
            if "revs" in self.cab:
                most = has("rpmMost", 0) if has("rpmMost", 0) > 1000 else 2500
                n = round(12 * min(1, max(0, has("rpm", 0) - 400) / (most - 400))) if has("running") == 1 else 0
                out.update({58 + i: (GREEN if i < 7 else AMBER if i < 10 else RED) if i < n else DARK for i in range(12)})
            if "fuel" in self.cab and "fuel" in d:
                n = min(10, max(1, -(-has("fuel") // 10)))
                out.update({30 + i: (RED if has("fuelLow") == 1 else WHITE) if i < n else DARK for i in range(10)})
            if "lamps" in self.cab:
                out.update({70: BLUE if has("highBeam") == 1 else DARK, 71: RED if has("parked") == 1 else DARK, 72: AMBER if has("fuelLow") == 1 else DARK})
            gauges = {k for k in out if 30 <= k < 40 or 58 <= k < 73 or k in sign}     # the signals go around these
            if "brakes" in self.cab and (has("brake") == 1 or has("reverse") == 1):
                out.update(dict.fromkeys(BOTTOM, RED if has("brake") == 1 else WHITE))
        else:
            self.fast = False
        # the power and the engine coming on. (A truck that's already running when we first see it isn't starting.)
        if driving:
            now, fresh = (has("power") == 1, has("running") == 1), self.was is not None
            if fresh and now[0] and not self.was[0]:
                self.belt = clock
                if "start" in self.cab:
                    self.keyed = clock
            if fresh and now[1] and not self.was[1] and "start" in self.cab:
                self.caught = max(clock, self.keyed + KEY_ON)           # (both at once: one after the other)
            if not now[0]:
                self.keyed, self.caught, self.belt = -9.0, -9.0, -99.0
            self.was = now
        elif not d:
            self.was, self.keyed, self.caught, self.belt = None, -9.0, -9.0, -99.0
        belted = None
        if driving and "lamps" in self.cab and 0 <= clock - self.belt < BELT:
            belted = RED if (clock - self.belt) % 1 < 0.5 else DARK
        for i, side in enumerate(("left", "right")):
            lamp = driving and has(side + "Lamp") == 1
            if lamp:
                self.lit[i] = clock
            # (the switch alone isn't enough: with the key out of the truck nothing flashes)
            on = driving and (has(side) == 1 or has("hazard") == 1) and clock - self.lit[i] < 1.2
            if self.signals and (lamp or on):
                out.update({k: AMBER if lamp else DARK for k in ENDS[i] if k not in gauges})
        # starting up
        if driving and 0 <= clock - self.keyed < KEY_ON:
            out = key_on(clock - self.keyed)
        elif driving and 0 <= clock - self.caught < CATCH:
            out = catch(clock - self.caught, out)
        if belted:
            out[BELT_KEY] = belted
        # a delivery: green runs across, twice
        n = has("delivered")
        if n is not None:
            if self.count is not None and n == self.count + 1 and "done" in self.cab:
                self.cheer = clock
            self.count = n
        at = clock - self.cheer
        if 0 <= at < 2.4:
            head = at % 1.2 / 1.2 * 1.5
            out.update({k: GREEN if head - 0.5 < x <= head else DARK for k, x in ACROSS.items()})
        return out

    def run(self):
        while True:
            board, now = self.hub.board, None
            if board and (self.signals or self.cab):
                now = self.read()
            want = self.keys(now, time.monotonic())
            if board and (self.told is None or self.told[0] != board):
                self.told = (board, {})         # (it starts with none)
            if board and want != self.told[1] and did("POST", "/api/vertex/keys", {"deviceId": board[1], "keys": {str(k): c for k, c in want.items()}}):
                self.told = (board, want)
            time.sleep(1 if now is None and not want else 0.02)


def run():
    if not os.access(os.path.join(HOME, "OpenLinkHub"), os.X_OK):
        return 0
    os.makedirs(RUNTIME, mode=0o700, exist_ok=True)
    try:
        os.unlink(SOCK)
    except OSError:
        pass
    s = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
    s.bind(SOCK)
    os.chmod(SOCK, 0o600)
    s.setblocking(False)
    hub, battery, last, kept = Hub(), Battery(), None, time.monotonic()
    cab = Cab(hub)
    cab.start()

    def end(*_):
        raise SystemExit(0)
    signal.signal(signal.SIGTERM, end)
    signal.signal(signal.SIGINT, end)
    try:
        while True:
            cfg, kinds, devs, now = load(), plugged(), {}, time.monotonic()
            cab.signals, cab.cab = cfg["signals"], tuple(cfg["cab"])
            if not cfg["use"] or not kinds:
                hub.stop()
                hub.tries, hub.again, hub.problem = 0, 0.0, ""
            elif hub.running():
                devs = hub.devices()
                hub.apply(cfg, over(), accent(), devs)
                if devs and now - hub.since > 60:
                    hub.tries, hub.problem = 0, ""
                if devs:
                    hub.problem = ""
                elif now - hub.since > 25:
                    hub.problem = "Aphelion can't reach it. Unplug it, plug it in again, then wait a few seconds."
                if now - kept > 60:
                    kept = now
                    hub.remember()
            elif now >= hub.again:
                # it also stops by itself after sleep, and expects to be started again
                hub.tries += 1
                hub.again = now + (2 if hub.tries < 4 else 60)
                if hub.tries >= 4:
                    hub.problem = "The part that talks to it keeps stopping. Aphelion keeps trying."
                hub.start()
            hub.board = (hub.p.pid, devs["keyboard"]["serial"]) if hub.running() and "keyboard" in devs else None
            v = shows(devs, kinds, hub.problem)
            battery.look(v["mouse"])
            if v != last:
                last = v
                write(SHOWS, json.dumps(v))
            quick = hub.running() and not devs and now - hub.since < 25
            if select.select([s], [], [], 0.5 if quick else 3)[0]:
                try:
                    while True:
                        s.recv(16)
                except OSError:
                    pass
    finally:
        hub.stop()
        for p in (SOCK, SHOWS):
            try:
                os.unlink(p)
            except OSError:
                pass


# ---------------------------------------------------------------- what Settings asks
def keyname(k):
    return KEYS.get(k) or ("< (beside Shift)" if k == 86 else "?")


def says(a, cfg):
    """What a button or key does now, in words."""
    if a is None:
        return "Normal"
    if a["do"] == "keys":
        return " + ".join(map(keyname, a["keys"]))
    if a["do"] == "click":
        return CLICKS[a["click"]]
    if a["do"] == "macro":
        return next((m["name"] for m in cfg["macros"] if m["id"] == a["macro"]), "?")
    return {"dpi": "Next DPI step", "aim": "Slow down while held", "none": "Nothing"}[a["do"]]


def status(cfg):
    v = read(SHOWS, {})
    v = v if isinstance(v, dict) else {}
    return {"ok": True, "use": cfg["use"], "together": cfg["together"], "signals": cfg["signals"], "cab": [{"id": k, "name": n, "on": k in cfg["cab"]} for k, n in CAB], "lights": cfg["lights"], "dpi": cfg["dpi"], "aim": cfg["aim"], "accent": accent(), "over": over(),
            "buttons": [{"id": b, "name": n, "says": says(cfg["buttons"].get(b), cfg), "changed": b in cfg["buttons"]} for b, n in BUTTONS],
            "keys": [{"id": k, "name": keyname(int(k)), "says": says(cfg["keys"][k], cfg)} for k in sorted(cfg["keys"], key=int)],
            "macros": [dict(m, says=[" + ".join(map(keyname, s["keys"])) if "keys" in s else "Wait %g s" % (s["wait"] / 1000) if "wait" in s else "Type “%s”" % s["text"] for s in m["steps"]]) for m in cfg["macros"]],
            "effects": [{"id": i, "name": n, "colour": c, "keyboard": k} for i, n, c, k in EFFECTS],
            "plugged": v.get("plugged") or sorted(plugged()), "problem": v.get("problem") or "", "mouse": v.get("mouse"), "keyboard": v.get("keyboard")}


def change(d, q):
    """One request. "" when it worked, or what to tell you."""
    if isinstance(q.get("set"), dict):
        for k, v in q["set"].items():
            if k in ("use", "together", "signals", "cab", "dpi", "aim"):
                d[k] = v
    if isinstance(q.get("lights"), dict):
        who = ("mouse", "keyboard") if d["together"] or q.get("who") not in ("mouse", "keyboard") else (q["who"],)
        for w in who:
            d["lights"][w].update(q["lights"])
    ids = {m["id"] for m in d["macros"]}
    if "button" in q or "key" in q:
        mouse = "button" in q
        k, a = str(q["button"] if mouse else q["key"]), act(q.get("act"), ids, mouse)
        if (k not in dict(BUTTONS)) if mouse else not (k.isdigit() and int(k) in PLACES.values()):
            return "That key can't be changed." if not mouse else "That button can't be changed."
        if a is None and q.get("act") is not None:
            return "Aphelion doesn't know that key."
        where = d["buttons" if mouse else "keys"]
        if a is None or (not mouse and a == {"do": "keys", "keys": [int(k)]}):
            where.pop(k, None)
        else:
            where[k] = a
    if "macro" in q:
        m = next((m for m in d["macros"] if m["id"] == q["macro"]), None)
        if q["macro"] == "new":
            if len(d["macros"]) >= 50:
                return "That's as many macros as fit. Remove one first."
            n = 1 + max([int(m["id"][2:]) for m in d["macros"]] or [0])
            m = {"id": "m-%d" % n, "name": " ".join(str(q.get("name") or "").split())[:30] or "Macro %d" % n, "steps": []}
            d["macros"].append(m)
        elif m is None:
            return "That macro isn't there any more."
        if q.get("remove") is True:
            d["macros"].remove(m)
            for w in ("buttons", "keys"):       # what used it goes back to normal
                d[w] = {k: a for k, a in d[w].items() if a.get("macro") != m["id"]}
        if isinstance(q.get("name"), str) and q["name"].strip():
            m["name"] = " ".join(q["name"].split())[:30]
        if "add" in q:
            s = step(q["add"])
            if s is None:
                return "Text can have letters, numbers and signs from an English keyboard." if isinstance(q["add"], dict) and "text" in q["add"] else "Aphelion doesn't know that key."
            if len(m["steps"]) >= 50:
                return "A macro can have 50 steps."
            m["steps"].append(s)
        if whole(q.get("cut"), 0, len(m["steps"]) - 1):
            del m["steps"][q["cut"]]
    return ""


def out(o):
    print(json.dumps(o, ensure_ascii=False), flush=True)
    return 0


def edit():
    for line in sys.stdin:
        try:
            q = json.loads(line[:5000])
        except (ValueError, RecursionError):
            continue
        if not isinstance(q, dict):
            continue
        d, err = load(), ""
        if q:
            err = change(d, q)
            if not err:
                try:
                    save(d)
                    if "lights" in q and over()["lights"] != "mine":     # you changed them: that's what you see
                        write(OVER, json.dumps(dict(over(), lights="mine")))
                        nudge()
                except OSError:
                    err = "Couldn't save that. Is the drive full?"
        else:
            nudge(b"look")
        r = status(load())
        out(dict(r, ok=False, error=err) if err else r)
    return 0


def main(a):
    if a == ["run"]:
        return run()
    if a == ["status"]:
        return out(status(load()))
    if a == ["edit"]:
        return edit()
    if len(a) == 2 and a[0] == "get" and a[1] in ("lights", "dpi"):
        print(over()[a[1]])
        return 0
    if len(a) == 3 and a[0] == "use" and a[1] in ("lights", "dpi"):
        v = int(a[2]) if a[1] == "dpi" and a[2].isascii() and a[2].isdigit() else a[2]
        if not (light_word(v) if a[1] == "lights" else v == "mine" or whole(v, 100, 26000)):
            print("not something it can be", file=sys.stderr)
            return 1
        write(OVER, json.dumps(dict(over(), **{a[1]: v})))
        nudge()
        return 0
    if len(a) == 2 and a[0] == "accent" and HEX.match(a[1].lower()):
        if accent() != a[1].lower():
            write(ACCENT, a[1].lower())
            nudge()
        return 0
    if a == ["export"]:
        return out(load())
    if a == ["import"]:
        save(json.loads(sys.stdin.read(1_000_000)))
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except BrokenPipeError:
        sys.exit(0)
