#!/usr/bin/python3 -I
"""home.py — your home on Alloy, through Harbour (3.3).

  home.py link [ADDRESS]   find Harbour (or use ADDRESS) and link this PC to it with a code you
                           type into Harbour; says how it goes, one line of JSON at a time
  home.py unlink           sign this PC out of Harbour again
  home.py live             what's on and off, one line of JSON whenever it changes; reads what
                           to change from standard input, one line of JSON at a time:
     {"do": "light", "ids": ["light.x"], "set": {"on": true, "bri": 40}}
     {"do": "other", "id": "lock.x", "set": {"locked": true}}
     {"do": "scene", "name": "Movie", "keep": true}      keep: remember how the lights were
     {"do": "back"}                                       and put them back like that

Alloy never sees your password: Harbour gives this PC its own pass, kept in
~/.config/alloy/harbour.json (only you can read it). Nothing leaves your network.
"""
import http.client
import ipaddress
import json
import os
import queue
import re
import socket
import subprocess
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from urllib.parse import urlsplit

PORTS = (8080, 8099)
NAMES = ("homeassistant.local", "homeassistant")
MOST = 4 * 1024 * 1024
LIGHT = re.compile(r"^light\.[a-z0-9_]{1,100}$")
OTHER = re.compile(r"^(switch|binary_sensor|climate|lock)\.[a-z0-9_]{1,100}$")
COLOR = re.compile(r"^#[0-9a-fA-F]{6}$")
# Harbour's own scenes (automations.js); yours are saved in it
SCENES = {"Evening": {"on": True, "bri": 45, "color": "#ffb35c"}, "Movie": {"on": True, "bri": 12, "color": "#8fc1ff"},
          "Bright": {"on": True, "bri": 100, "color": "#fff1d6"}, "All off": {"on": False}}


class Problem(Exception):
    def __init__(self, said, code=0):
        super().__init__(said)
        self.code = code


def pass_file():
    return os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "alloy/harbour.json")


def before_file():
    return os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "facet/home-before.json")


def read(path):
    try:
        with open(path, encoding="utf-8") as f:
            d = json.load(f)
        return d if isinstance(d, dict) else {}
    except (OSError, ValueError):
        return {}


def told_file():
    return os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "facet/car-told.json")


def write(path, d):
    os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
    tmp = path + ".new"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(d, f)
    os.replace(tmp, path)


def forget(path):
    try:
        os.unlink(path)
    except FileNotFoundError:
        pass


out_lock = threading.Lock()


def say(**d):
    with out_lock:
        print(json.dumps(d, separators=(",", ":")), flush=True)


def address(text):
    """http://host:port from what was typed, or None."""
    s = str(text or "").strip()
    if not s or len(s) > 200:
        return None
    if "://" not in s:
        s = "http://" + s
    try:
        u = urlsplit(s)
        port = u.port
    except ValueError:
        return None
    if u.scheme not in ("http", "https") or not u.hostname or u.username or u.password or not re.match(r"^[A-Za-z0-9.:-]+$", u.hostname):
        return None
    host = "[" + u.hostname + "]" if ":" in u.hostname else u.hostname
    return u.scheme + "://" + host + ":" + str(port or (443 if u.scheme == "https" else 8080))


class Harbour:
    def __init__(self, url, sid=""):
        self.url, self.sid = url, sid

    def connect(self, timeout):
        u = urlsplit(self.url)
        kind = http.client.HTTPSConnection if u.scheme == "https" else http.client.HTTPConnection
        return kind(u.hostname, u.port, timeout=timeout)

    def headers(self):
        h = {"Accept": "application/json", "X-Requested-With": "lumora", "User-Agent": "Alloy"}
        if self.sid:
            h["Cookie"] = "lumora_sid=" + self.sid
        return h

    def ask(self, method, path, body=None, timeout=8):
        """(answer, the pass it gave us). Redirects aren't followed: the pass is for this address only."""
        h = self.headers()
        data = None
        if body is not None:
            data = json.dumps(body).encode()
            h["Content-Type"] = "application/json"
        c = self.connect(timeout)
        try:
            c.request(method, path, data, h)
            r = c.getresponse()
            text = r.read(MOST + 1)
            sid = ""
            for v in r.headers.get_all("Set-Cookie") or []:
                m = re.match(r"lumora_sid=([A-Za-z0-9_-]{20,200})(;|$)", v)
                sid = m.group(1) if m else sid
        except (OSError, http.client.HTTPException) as e:
            raise Problem("Harbour can't be reached right now.") from e
        finally:
            c.close()
        try:
            d = json.loads(text) if len(text) <= MOST else None
        except ValueError:
            d = None
        if r.status == 401:
            raise Problem("Harbour has signed this PC out. Link it again.", 401)
        if r.status >= 400 or not isinstance(d, dict):
            raise Problem(str((d or {}).get("message") or (d or {}).get("error") or "Harbour didn't understand that.")[:200] if isinstance(d, dict) else "That isn't Harbour.", r.status)
        return d, sid


# ── finding it ──
def is_harbour(url, timeout):
    try:
        d, _ = Harbour(url).ask("GET", "/api/boot", timeout=timeout)
    except Problem:
        return None
    return url if d.get("server") is True and isinstance(d.get("version"), str) else None


def my_networks():
    """The home network this PC is on, as its 254 addresses."""
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("192.0.2.1", 9))         # (nothing is sent: it only picks the way out)
        ip = ipaddress.ip_address(s.getsockname()[0])
    except OSError:
        return []
    finally:
        s.close()
    if not ip.is_private or ip.is_loopback:
        return []
    return [str(a) for a in ipaddress.ip_network(str(ip) + "/24", strict=False).hosts()]


def find():
    for n in NAMES:
        for p in PORTS:
            if is_harbour("http://%s:%d" % (n, p), 1.5):
                return "http://%s:%d" % (n, p)
    pool = ThreadPoolExecutor(48)
    try:
        jobs = [pool.submit(is_harbour, "http://%s:%d" % (a, p), 0.9) for p in PORTS for a in my_networks()]
        for j in as_completed(jobs):
            if j.result():
                return j.result()
    finally:
        pool.shutdown(wait=False, cancel_futures=True)
    return None


def link(typed):
    if typed:
        url = address(typed)
        if not url or not is_harbour(url, 6):
            say(error="There's no Harbour at that address.")
            return 1
    else:
        say(looking=True)
        url = find()
        if not url:
            say(error="Harbour wasn't found on your network. Type its address instead.", ask=True)
            return 1
    h = Harbour(url)
    try:
        d, _ = h.ask("POST", "/api/tv/start", {})
        code, secret = str(d.get("code", "")), str(d.get("secret", ""))
        if not re.match(r"^\d{6}$", code) or not secret:
            raise Problem("This Harbour is too old for that. Update it first.")
        say(code=code, url=url)
        end = time.monotonic() + 295
        while time.monotonic() < end:
            time.sleep(float(os.environ.get("ALLOY_HOME_WAIT") or 2))
            d, sid = h.ask("POST", "/api/tv/poll", {"secret": secret})
            if d.get("pending"):
                continue
            if sid:
                write(pass_file(), {"url": url, "sid": sid, "name": str((d.get("user") or {}).get("name") or "")[:60]})
                say(linked=True)
                return 0
        say(error="That code ran out. Get a new one.")
    except Problem as e:
        say(error="That code ran out. Get a new one." if e.code == 410 else str(e))
    return 1


def unlink():
    p = read(pass_file())
    if p.get("url") and p.get("sid"):
        try:
            Harbour(p["url"], p["sid"]).ask("POST", "/api/logout", {}, timeout=4)
        except Problem:
            pass
    forget(pass_file())
    forget(before_file())
    forget(told_file())
    return 0


# ── what's on ──
def word(v, n=40):
    return re.sub(r"[\x00-\x1f]", "", str(v or "")).strip()[:n]


def saved(data, key, kind):
    try:
        v = json.loads(data.get(key) or "null")
    except (ValueError, TypeError):
        v = None
    return v if isinstance(v, kind) else kind()


# ── the car (Harbour 11.1 reads it from Home Assistant; an older Harbour just doesn't have one) ──
WHEELS = (("frontLeft", "Front left"), ("frontRight", "Front right"), ("rearLeft", "Rear left"), ("rearRight", "Rear right"))


def car_of(x):
    def number(k, lo, hi):
        v = x.get(k)
        return v if isinstance(v, (int, float)) and not isinstance(v, bool) and lo <= v <= hi else None

    def yes(k):
        return x[k] if isinstance(x.get(k), bool) else None
    t = x.get("tires") if isinstance(x.get("tires"), dict) else {}
    tires = [{"at": k, "name": n, "pressure": word(t[k].get("pressure"), 16), "low": t[k].get("low") is True} for k, n in WHEELS if isinstance(t.get(k), dict)]
    return {"id": word(x.get("id"), 12), "name": word(x.get("name"), 30) or "Your car", "fuel": number("fuel", 0, 110), "charge": number("charge", 0, 100), "range": number("range", 0, 5000), "rangeUnit": word(x.get("rangeUnit"), 6),
            "odometer": number("odometer", 0, 5e6), "odometerUnit": word(x.get("odometerUnit"), 6), "locked": yes("locked"), "doorsOpen": yes("doorsOpen"), "windowsOpen": yes("windowsOpen"), "running": yes("running"), "tires": tires,
            "oil": number("oil", 0, 100), "battery": number("battery", 0, 100), "outside": number("outside", -90, 90), "outsideUnit": word(x.get("outsideUnit"), 4), "at": number("at", 0, 1e14) or 0}


class Notices:
    """Says once when the car needs something, and again only after it was fine in between."""
    def __init__(self):
        self.told = [x for x in saved({"x": json.dumps(read(told_file()).get("told"))}, "x", list) if isinstance(x, str)]
        self.open_since = {}

    def look(self, car, now=None):
        now = time.time() if now is None else now
        name, level, out, keep = car["name"], car["fuel"] if car["fuel"] is not None else car["charge"], {}, set()
        if level is not None and level <= 15:
            out["fuel"] = ("The %s needs %s" % (name, "gas" if car["fuel"] is not None else "a charge"), "%d%% left" % level + (", about %d %s" % (car["range"], car["rangeUnit"]) if car["range"] is not None else ""))
        elif level is not None and level < 25:
            keep.add("fuel")                    # (it goes up and down a little: not told again for that)
        for t in car["tires"]:
            if t["low"]:
                out["tire-" + t["at"]] = ("A tire is low on the " + name, t["name"] + (", " + t["pressure"] if t["pressure"] else ""))
        if car["oil"] is not None and car["oil"] <= 10:
            out["oil"] = ("The %s needs an oil change soon" % name, "%d%% oil life left" % car["oil"])
        # unlocked, parked, and it has been for a while (and we heard from it lately)
        if car["locked"] is False and car["running"] is not True and now - car["at"] / 1000 < 3600:
            if now - self.open_since.setdefault(car["id"], now) >= 600:
                out["open"] = ("The %s is unlocked" % name, "Lock it with FordPass or your key")
        elif car["locked"] is True:
            self.open_since.pop(car["id"], None)
        else:
            keep.add("open")
        mine = car["id"] + ":"
        before = [x for x in self.told if x.startswith(mine)]
        after = [mine + k for k in out] + [x for x in before if x[len(mine):] in keep]
        new = [v for k, v in out.items() if mine + k not in before]
        if sorted(after) != sorted(before):
            self.told = [x for x in self.told if not x.startswith(mine)] + after
            write(told_file(), {"told": self.told})
        for title, text in new:
            try:
                subprocess.run(["notify-send", "-a", name, "-i", "facet-home", "--", title, text], timeout=10, check=False)
            except (OSError, subprocess.SubprocessError):
                pass


class Home:
    def __init__(self, h):
        self.h = h
        self.cars, self.cars_at, self.notices = [], -1e9, Notices()
        self.lights, self.others, self.scenes = [], [], {}
        self.states, self.other_states = {}, {}
        self.user = ""
        self.last = None
        self.lock = threading.RLock()

    def load(self):
        """Which lights, rooms, devices and scenes you have in Harbour."""
        d, _ = self.h.ask("GET", "/api/boot")
        if not isinstance(d.get("user"), dict):
            raise Problem("Harbour has signed this PC out. Link it again.", 401)
        data = d.get("data") if isinstance(d.get("data"), dict) else {}
        gone = set(x for x in saved(data, "hub-removed", list) if isinstance(x, str))
        with self.lock:
            self.user = word(d["user"].get("name"))
            seen = set()
            self.lights = []
            for x in saved(data, "hub-lights", list):
                if isinstance(x, dict) and LIGHT.match(str(x.get("id"))) and x["id"] not in gone and x["id"] not in seen:
                    seen.add(x["id"])
                    self.lights.append({"id": x["id"], "name": word(x.get("name")) or x["id"], "room": word(x.get("room"), 30) or "Home"})
            self.lights = self.lights[:100]
            self.others = [{"id": x["id"], "name": word(x.get("name")) or x["id"]} for x in saved(data, "hub-others", list) if isinstance(x, dict) and OTHER.match(str(x.get("id")))][:60]
            self.scenes = {}
            for n, s in {**{k: {"*": v} for k, v in SCENES.items()}, **saved(data, "hub-scenes", dict)}.items():
                if isinstance(s, dict) and word(n):
                    self.scenes[word(n)] = s

    def look(self):
        """How they are right now."""
        ids, more = [x["id"] for x in self.lights], [x["id"] for x in self.others]
        s = self.h.ask("POST", "/api/devices/state", {"ids": ids})[0].get("states") if ids else {}
        o = self.h.ask("POST", "/api/others/state", {"ids": more})[0].get("states") if more else {}
        with self.lock:
            self.states = s if isinstance(s, dict) else {}
            self.other_states = o if isinstance(o, dict) else {}
        if time.monotonic() - self.cars_at > 120:
            self.cars_at = time.monotonic()
            self.look_cars()

    def look_cars(self):
        try:
            v = self.h.ask("GET", "/api/vehicles")[0].get("vehicles")
        except Problem as e:
            if e.code == 401:
                raise
            if e.code in (403, 404):            # an older Harbour, or a guest's account
                self.cars_at += 900
                self.cars = []
            return
        self.cars = [car_of(x) for x in v if isinstance(x, dict)][:4] if isinstance(v, list) else []
        for c in self.cars:
            self.notices.look(c)

    def view(self):
        with self.lock:
            rooms = {}
            for x in self.lights:
                s = self.states.get(x["id"])
                s = s if isinstance(s, dict) else {"online": False}
                bri = s.get("bri")
                rooms.setdefault(x["room"], []).append({"id": x["id"], "name": x["name"], "on": s.get("on") is True and s.get("online") is not False, "online": s.get("online") is not False,
                                                        "bri": int(bri) if isinstance(bri, (int, float)) else 100, "color": s["color"] if COLOR.match(str(s.get("color"))) else ""})
            others = []
            for x in self.others:
                s = self.other_states.get(x["id"])
                s = s if isinstance(s, dict) else {}
                o = {"id": x["id"], "name": x["name"], "online": s.get("online") is True, "kind": {"switch": "plug", "lock": "lock", "climate": "heat"}.get(x["id"].split(".")[0], "sensor")}
                if o["kind"] == "plug":
                    o["on"] = s.get("on") is True
                elif o["kind"] == "lock":
                    o["locked"] = s.get("locked") is True
                elif o["kind"] == "sensor":
                    o["active"], o["label"], o["cls"] = s.get("active") is True, word(s.get("label")), word(s.get("cls"))
                else:
                    for k in ("temp", "target", "min", "max", "step"):
                        o[k] = s[k] if isinstance(s.get(k), (int, float)) else None
                    o["mode"], o["unit"] = word(s.get("mode")), word(s.get("unit"), 4)
                others.append(o)
            return {"t": "home", "ok": True, "user": self.user, "rooms": [{"name": n, "lights": l} for n, l in rooms.items()], "others": others, "cars": self.cars, "scenes": list(self.scenes)}

    def tell(self):
        v = self.view()
        if v != self.last:
            self.last = v
            say(**v)

    # ── changing something ──
    def patch(self, given):
        p = {}
        if isinstance(given.get("on"), bool):
            p["on"] = given["on"]
        if p.get("on") is not False:
            for k, lo, hi in (("bri", 1, 100), ("temp", 1500, 9000)):
                if isinstance(given.get(k), (int, float)) and not isinstance(given.get(k), bool):
                    p[k] = max(lo, min(hi, round(given[k])))
            if "temp" not in p and COLOR.match(str(given.get("color"))):
                p["color"] = given["color"]
        return p

    def set_light(self, i, p):
        if LIGHT.match(i) and p:
            self.h.ask("POST", "/api/devices/" + i + "/set", p)
            with self.lock:                  # (it says so itself in a moment; this is so the plate doesn't jump back)
                s = dict(self.states.get(i) or {"online": True})
                s.update(p)
                if "bri" in p and "on" not in p:
                    s["on"] = True
                self.states[i] = s

    def do(self, q):
        what = q.get("do")
        if what == "light":
            p = self.patch(q.get("set") if isinstance(q.get("set"), dict) else {})
            for i in [x for x in q.get("ids") or [] if any(l["id"] == x for l in self.lights)]:
                self.set_light(i, p)
        elif what == "other":
            i, s = str(q.get("id")), q.get("set") if isinstance(q.get("set"), dict) else {}
            if not any(o["id"] == i for o in self.others):
                raise Problem("That isn't in Harbour any more.")
            p = {k: s[k] for k in ("on", "locked") if isinstance(s.get(k), bool)}
            if isinstance(s.get("target"), (int, float)) and not isinstance(s.get("target"), bool):
                p["target"] = max(5, min(95, s["target"]))
            self.h.ask("POST", "/api/others/" + i + "/set", p)
        elif what == "scene":
            s = self.scenes.get(str(q.get("name")))
            if s is None:
                raise Problem("That scene isn't in Harbour any more.")
            if q.get("keep") and not read(before_file()):
                self.look()
                write(before_file(), {"lights": {i: {k: v.get(k) for k in ("on", "bri", "temp", "color")} for i, v in self.states.items() if isinstance(v, dict) and v.get("online") is not False}})
            for l in self.lights:
                look = s.get(l["id"]) or s.get("*")
                if isinstance(look, dict) and (self.states.get(l["id"]) or {}).get("online") is not False:
                    self.set_light(l["id"], self.patch(look))
        elif what == "back":
            was = read(before_file()).get("lights")
            forget(before_file())
            for i, look in (was.items() if isinstance(was, dict) else ()):
                if isinstance(look, dict) and any(l["id"] == i for l in self.lights):
                    self.set_light(i, self.patch(look))


def live():
    p = read(pass_file())
    if not p.get("url") or not p.get("sid"):
        say(t="home", ok=False, linked=False, error="")
        return 0
    h = Harbour(p["url"], p["sid"])
    home = Home(h)
    todo = queue.Queue()

    def hear():
        for line in sys.stdin:
            try:
                q = json.loads(line)
            except ValueError:
                continue
            if isinstance(q, dict):
                todo.put(q)
        os._exit(0)             # the desktop is gone

    def follow():
        """Harbour says it when a light changes, from anywhere."""
        while True:
            c = h.connect(75)
            try:
                c.request("GET", "/api/events", headers={**h.headers(), "Accept": "text/event-stream"})
                r = c.getresponse()
                while r.status == 200:
                    line = r.readline(65536)
                    if not line:
                        break
                    if line.startswith((b"event: light", b"event: other")):
                        todo.put({"do": "look"})
            except (OSError, http.client.HTTPException):
                pass
            finally:
                c.close()
            time.sleep(15)

    threading.Thread(target=hear, daemon=True).start()
    started = False
    loaded = -1e9
    while True:
        try:
            if time.monotonic() - loaded > 300:
                home.load()
                home.look()
                loaded = time.monotonic()
                home.tell()
                if not started:
                    started = True
                    threading.Thread(target=follow, daemon=True).start()
            try:
                q = todo.get(timeout=45)
            except queue.Empty:
                q = {"do": "look"}
            # everything that's waiting: a slider sends many, and only the last one counts
            batch = [q]
            time.sleep(0.12)
            while not todo.empty():
                batch.append(todo.get_nowait())
            keep = []
            for n, q in enumerate(batch):
                same = [x for x in batch[n + 1:] if x.get("do") == q.get("do")]
                if q.get("do") == "look" or q.get("do") in ("light", "other") and any(x.get("ids") == q.get("ids") and x.get("id") == q.get("id") and set(x.get("set") or {}) >= set(q.get("set") or {}) for x in same):
                    continue
                keep.append(q)
            for q in keep:
                if q.get("do") == "load":
                    loaded = home.cars_at = -1e9
                    continue
                try:
                    home.do(q)
                except Problem as e:
                    if e.code == 401:
                        raise
                    say(t="said", error=str(e))
            if keep:
                home.tell()
                time.sleep(0.6)
            home.look()
            home.tell()
        except Problem as e:
            home.last = None
            say(t="home", ok=False, linked=e.code != 401, error=str(e))
            if e.code == 401:
                forget(pass_file())
                return 0
            loaded = -1e9
            time.sleep(20)
            # what you asked for while it was away isn't done late
            while not todo.empty():
                todo.get_nowait()


def main(argv):
    if argv[:1] == ["link"] and len(argv) <= 2:
        return link(argv[1] if len(argv) == 2 else "")
    if argv == ["unlink"]:
        return unlink()
    if argv == ["live"]:
        return live()
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except (KeyboardInterrupt, BrokenPipeError):
        os._exit(0)
