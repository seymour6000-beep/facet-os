#!/usr/bin/python3 -I
"""ford.py — your Ford on Alloy, straight from Ford (3.4).

  ford.py link       one line on stdin: {"id": "…", "secret": "…"}, from your own free app at
                     developer.ford.com ({"again": true}: the ones from last time). Prints {"open": "https://…"} to sign in there, waits for
                     Ford to send the browser back to this PC, then prints {"linked": true, …}
  ford.py live       says how the car is, as JSON lines; "look" on stdin asks again now
  ford.py unlink     forgets all of it

It uses FordConnect Query, Ford's own service for reading your car. It can only read: nothing here
can lock, start or find it. The key Ford gives is kept in ~/.config/alloy/ford.json, for you only.
Your Ford password is typed on Ford's own page, never here. The car's number (VIN) and where it is
are never kept, shown or passed on.
"""
import hmac
import html
import http.server
import json
import math
import os
import re
import secrets
import select
import socket
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone

FORD = os.environ.get("ALLOY_FORD_URL") or "https://api.vehicle.ford.com"
SIGN_IN = FORD + "/fcon-public/v1/auth/init"
TOKEN = FORD + "/dah2vb2cprod.onmicrosoft.com/oauth2/v2.0/token?p=B2C_1A_FCON_AUTHORIZE"
QUERY = FORD + "/fcon-query/v1"
PORT = int(os.environ.get("ALLOY_FORD_PORT") or 8080)
BACK = "http://localhost:%d/callback" % PORT        # exactly what you type at developer.ford.com
EVERY = float(os.environ.get("ALLOY_FORD_EVERY") or 300)
SOONEST = float(os.environ.get("ALLOY_FORD_SOONEST") or 60)
WAIT = float(os.environ.get("ALLOY_FORD_WAIT") or 600)
WHEELS = (("FRONT_LEFT", "frontLeft", "Front left"), ("FRONT_RIGHT", "frontRight", "Front right"), ("REAR_LEFT", "rearLeft", "Rear left"), ("REAR_RIGHT", "rearRight", "Rear right"))
DOORS = {"TAILGATE": "The tailgate", "INNER_TAILGATE": "The tailgate", "REAR_LEFT": "A back door", "REAR_RIGHT": "A back door", "UNSPECIFIED_REAR": "A back door", "FRUNK": "The hood"}


class Problem(Exception):
    def __init__(self, says, code="", wait=0):
        super().__init__(says)
        self.says, self.code, self.wait = says, code, wait


# ── files ──
def pass_file():
    return os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "alloy/ford.json")


def state_file(name):
    return os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "facet", name)


def read(path):
    try:
        with open(path, encoding="utf-8") as f:
            d = json.loads(f.read(200_000))
        return d if isinstance(d, dict) else {}
    except (OSError, ValueError, RecursionError):
        return {}


def write(path, d):
    """Whole or not at all, and only you can read it."""
    os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
    tmp = "%s.%d.new" % (path, os.getpid())
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(d, f)
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, path)


def forget(path):
    try:
        os.unlink(path)
    except OSError:
        pass


def word(v, n):
    return " ".join("".join(c for c in v if c.isprintable()).split())[:n] if isinstance(v, str) else ""


def say(d):
    print(json.dumps(d, ensure_ascii=False), flush=True)


# ── Ford ──
class Stay(urllib.request.HTTPRedirectHandler):
    """The key goes to Ford's own address and nowhere else."""
    def redirect_request(self, *a, **k):
        return None


opener = urllib.request.build_opener(Stay)


def call(url, form=None, token=None):
    head = {"Accept": "application/json", "User-Agent": "AlloyOS"}
    if token:
        head["Authorization"] = "Bearer " + token
    body = urllib.parse.urlencode(form).encode() if form is not None else None
    try:
        with opener.open(urllib.request.Request(url, data=body, headers=head), timeout=30) as r:
            d = json.loads(r.read(4_000_000))
    except urllib.error.HTTPError as e:
        try:
            d = json.loads(e.read(50_000))
        except (OSError, ValueError, RecursionError):
            d = {}
        why = word(d.get("error"), 60) if isinstance(d, dict) else ""
        if e.code == 429:
            try:
                wait = min(3600, max(60, int(e.headers.get("Retry-After") or 120)))
            except ValueError:
                wait = 120
            raise Problem("Ford asked Alloy to wait a little.", "wait", wait) from None
        raise Problem("Ford answered with an error (%d)." % e.code, why or str(e.code)) from None
    except (OSError, ValueError, RecursionError):
        raise Problem("Ford isn't answering right now.", "away") from None
    return d


def keep(p, t):
    """The new key from Ford. Each one can be used once, so it's written down right away."""
    if not isinstance(t, dict) or not isinstance(t.get("access_token"), str) or not t["access_token"]:
        raise Problem("Ford's answer wasn't a key.", "odd")
    try:
        last = min(86400, max(60, int(float(t.get("expires_in") or 1200))))
    except (TypeError, ValueError, OverflowError):
        last = 1200
    p = dict(p, access=t["access_token"], until=time.time() + last, refresh=t["refresh_token"] if isinstance(t.get("refresh_token"), str) and t["refresh_token"] else p.get("refresh", ""))
    write(pass_file(), p)
    return p


def key(p, fresh=False):
    if not fresh and p.get("access") and time.time() < float(p.get("until") or 0) - 60:
        return p
    if not p.get("refresh"):
        raise Problem("Sign in to Ford again.", "signin")
    try:
        return keep(p, call(TOKEN, {"grant_type": "refresh_token", "refresh_token": p["refresh"], "client_id": p["id"], "client_secret": p["secret"]}))
    except Problem as e:
        if e.code in ("wait", "away") or re.fullmatch(r"5\d\d", e.code):
            raise
        raise Problem("Sign in to Ford again.", "signin") from None        # (it asks for that about once a year)


def ask(p, what):
    """(the answer, the pass as it is now)"""
    p = key(p)
    try:
        return call(QUERY + "/" + what, token=p["access"]), p
    except Problem as e:
        if e.code not in ("401", "invalid_token", "unauthorized"):
            raise
    p = key(p, fresh=True)
    try:
        return call(QUERY + "/" + what, token=p["access"]), p
    except Problem as e:
        if e.code in ("401", "403", "invalid_token", "unauthorized"):
            raise Problem("Sign in to Ford again.", "signin") from None
        raise


# ── what it says about the car ──
def name_of(garage):
    g = garage[0] if isinstance(garage, list) and garage else garage
    for k in ("vehicles", "garage"):
        if isinstance(g, dict) and isinstance(g.get(k), list) and g[k]:
            g = g[k][0]
    if not isinstance(g, dict):
        return "My Ford"
    n = word(g.get("modelName"), 24) or re.sub(r"^(19|20)\d\d\s+", "", word(g.get("vehicleType"), 30))[:24]
    return re.sub(r"^ford\s+", "", n, flags=re.I) or "My Ford"


def car_of(raw, name):
    """Only what the page shows. The VIN and the position are in there too: they're not looked at."""
    t = raw.get("telemetry", raw) if isinstance(raw, dict) else raw
    if isinstance(t, list):
        t = next((x for x in t if isinstance(x, dict) and isinstance(x.get("metrics"), dict)), {})
    m = t.get("metrics") if isinstance(t, dict) else None
    if not isinstance(m, dict) or not m:
        raise Problem("Ford has no news from your car yet.", "empty")

    def all_(k):
        v = m.get(k)
        return [x for x in (v if isinstance(v, list) else [v]) if isinstance(x, dict)]

    def one(k):
        v = all_(k)
        return v[0].get("value") if v else None

    def number(k, lo, hi):
        v = one(k)
        return v if isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v) and lo <= v <= hi else None

    def says(x):
        return word(x.get("value"), 40).upper()
    miles = str(one("displaySystemOfMeasure")).upper() == "IMPERIAL"

    def far(v):
        return None if v is None else round(v * (0.621371 if miles else 1))
    tires = []
    for ford, at, n in WHEELS:
        p = next((x for x in all_("tirePressure") if x.get("vehicleWheel") == ford), None)
        s = next((says(x) for x in all_("tirePressureStatus") if x.get("vehicleWheel") == ford), "")
        kpa = p.get("value") if p else None
        kpa = kpa if isinstance(kpa, (int, float)) and not isinstance(kpa, bool) and 0 <= kpa <= 1500 else None
        if kpa is None and not s:
            continue
        should = p.get("wheelPlacardFront", p.get("wheelPlacardRear")) if p else None
        soft = kpa is not None and isinstance(should, (int, float)) and not isinstance(should, bool) and kpa < should * 0.75
        tires.append({"at": at, "name": n, "pressure": "" if kpa is None else "%d psi" % round(kpa * 0.1450377) if miles else "%d kPa" % round(kpa), "low": soft or any(w in s for w in ("LOW", "ALERT", "WARN", "CRITICAL"))})
    # the doors: all of them together if it says so, otherwise one by one
    locks = [(x.get("vehicleDoor"), says(x)) for x in all_("doorLockStatus")]
    whole = [s for d, s in locks if d == "ALL_DOORS" and s in ("LOCKED", "UNLOCKED")]
    each = [s for _, s in locks if "LOCKED" in s]
    locked = whole[0] == "LOCKED" if whole else None if not each else not any(s.startswith("UNLOCKED") for s in each)
    doors = [(x.get("vehicleDoor"), says(x)) for x in all_("doorStatus")] + [("FRUNK", says(x)) for x in all_("hoodStatus")]
    known = [s for _, s in doors if s in ("CLOSED", "OPEN", "AJAR")]
    opened = [DOORS.get(d, "A door") for d, s in doors if s in ("OPEN", "AJAR")]
    gaps = []
    for x in all_("windowStatus"):
        r = x["value"].get("doubleRange") if isinstance(x.get("value"), dict) else None
        v = r.get("upperBound") if isinstance(r, dict) else None
        if isinstance(v, (int, float)) and not isinstance(v, bool):
            gaps.append(v)
    turned = says({"value": one("ignitionStatus")})
    near = number("batteryStateOfCharge", 0, 100)
    fuel, charge = number("fuelLevel", 0, 110), number("xevBatteryStateOfCharge", 0, 100)
    left = number("fuelRange", 0, 3000)
    if left is None and fuel is None:
        left = number("xevBatteryRange", 0, 3000)
    when = 0
    try:
        when = int(datetime.fromisoformat(str(t.get("updateTime")).replace("Z", "+00:00")).astimezone(timezone.utc).timestamp() * 1000)
    except (ValueError, OverflowError, OSError):
        pass
    unit = "mi" if miles else "km"
    return {"id": "ford", "name": name, "fuel": fuel, "charge": charge if fuel is None else None, "range": far(left), "rangeUnit": unit, "odometer": far(number("odometer", 0, 5e6)), "odometerUnit": unit,
            "locked": locked, "doorsOpen": bool(opened) if known else None, "opened": opened[0] if opened else "", "windowsOpen": any(v > 0 for v in gaps) if gaps else None,
            "running": None if not turned else turned in ("ON", "RUN", "START", "STARTED", "ACCESSORY"), "tires": tires, "oil": number("oilLifeRemaining", 0, 100), "battery": near,
            "outside": None if number("outsideTemperature", -90, 90) is None else round(number("outsideTemperature", -90, 90) * (1.8 if miles else 1) + (32 if miles else 0)), "at": when}


class Notices:
    """Says once when the car needs something, and again only after it was fine in between."""
    def __init__(self):
        t = read(state_file("car-told.json")).get("told")
        self.told = [x for x in t if isinstance(x, str)] if isinstance(t, list) else []
        self.since = None

    def look(self, car, now=None):
        now = time.time() if now is None else now
        name, level, out, kept = car["name"], car["fuel"] if car["fuel"] is not None else car["charge"], {}, set()
        if level is not None and level <= 15:
            out["fuel"] = ("The %s needs %s" % (name, "gas" if car["fuel"] is not None else "a charge"), "%d%% left" % level + (", about %d %s" % (car["range"], car["rangeUnit"]) if car["range"] is not None else ""))
        elif level is not None and level < 25:
            kept.add("fuel")                    # (it goes up and down a little: not told again for that)
        for t in car["tires"]:
            if t["low"]:
                out["tire-" + t["at"]] = ("A tire is low on the " + name, t["name"] + (", " + t["pressure"] if t["pressure"] else ""))
        if car["oil"] is not None and car["oil"] <= 10:
            out["oil"] = ("The %s needs an oil change soon" % name, "%d%% oil life left" % car["oil"])
        # unlocked, parked, and it has been for a while (and Ford heard from it lately)
        if car["locked"] is False and car["running"] is not True and now - car["at"] / 1000 < 7200:
            self.since = now if self.since is None else self.since
            if now - self.since >= 600:
                out["open"] = ("The %s is unlocked" % name, "Lock it with FordPass or your key")
        elif car["locked"] is True:
            self.since = None
        else:
            kept.add("open")
        new = [v for k, v in out.items() if k not in self.told]
        after = list(out) + [k for k in self.told if k in kept and k not in out]
        if sorted(after) != sorted(self.told):
            self.told = after
            try:
                write(state_file("car-told.json"), {"told": after})
            except OSError:
                pass
        for title, text in new:
            try:
                subprocess.run(["notify-send", "-a", name, "-i", "facet-car", "--", title, text], timeout=10, check=False)
            except (OSError, subprocess.SubprocessError):
                pass


# ── what runs ──
def live():
    lines, gone = [], threading.Event()
    r, w = os.pipe()

    def listen():
        for line in sys.stdin:
            lines.append(line.strip())
            os.write(w, b"x")
        gone.set()
        os.write(w, b"x")
    threading.Thread(target=listen, daemon=True).start()
    notices, car, last, soon, told = Notices(), read(state_file("car.json")) or None, 0.0, 0.0, None
    while not gone.is_set():
        p, now = read(pass_file()), time.monotonic()
        if not p.get("id") or not p.get("refresh"):
            say({"t": "car", "linked": False, "ok": False, "error": "", "signin": False, "car": None})
            return 0
        out = {"t": "car", "linked": True, "ok": True, "error": "", "signin": False}
        wait = EVERY
        try:
            raw, p = ask(p, "telemetry")
            car = car_of(raw, p.get("name") or "My Ford")
            try:
                write(state_file("car.json"), car)
            except OSError:
                pass
            notices.look(car)
        except Problem as e:
            out.update(ok=False, error=e.says, signin=e.code == "signin")
            wait = max(EVERY, e.wait) if e.code != "away" else min(EVERY, 60)
        last = now
        out["car"] = car
        if out != told:
            told = out
            say(out)
        soon = time.monotonic() + wait
        while not gone.is_set() and time.monotonic() < soon:
            if select.select([r], [], [], max(0.0, soon - time.monotonic()))[0]:
                os.read(r, 64)
                if "look" in lines:
                    lines.clear()
                    if out["error"] == "" or wait <= EVERY:
                        soon = min(soon, last + SOONEST)
    return 0


PAGE = """<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Alloy</title>
<style>body{margin:0;min-height:100vh;display:grid;place-items:center;background:linear-gradient(115deg,#0c6b7c 0 38%%,#dfe7eb 38%% 100%%);font:500 20px/1.5 Barlow,system-ui,sans-serif;color:#12191d}
main{background:#fffffff2;padding:44px 56px;border-radius:14px;max-width:520px;box-shadow:0 20px 60px #0004}h1{margin:0 0 8px;font-size:38px}</style><main><h1>%s</h1><p>%s</p></main></html>"""


def wait_for(state):
    """Ford sends the browser back to this PC with a code that works once. Only this PC can reach it."""
    got = {}

    class Door(http.server.BaseHTTPRequestHandler):
        timeout = 10

        def log_message(self, *a):
            pass

        def do_GET(self):
            u = urllib.parse.urlsplit(self.path)
            q = {k: v[0] for k, v in urllib.parse.parse_qs(u.query).items()}
            host = (self.headers.get("Host") or "").rsplit(":", 1)[0]
            if u.path != "/callback" or host not in ("localhost", "127.0.0.1", "[::1]") or not hmac.compare_digest(q.get("state", "").encode(), state.encode()):
                code, title, text = 404, "Nothing here", "Start from Alloy, and sign in with the page it opens."
            elif q.get("code"):
                got["code"] = q["code"][:4000]
                code, title, text = 200, "You're signed in", "Go back to Alloy. You can close this page."
            else:
                got["error"] = word(q.get("error_description") or q.get("error"), 120) or "Ford didn't say why."
                code, title, text = 200, "That didn't work", "Go back to Alloy and try again."
            b = (PAGE % (html.escape(title), html.escape(text))).encode()
            self.send_response(code)
            for k, v in (("Content-Type", "text/html; charset=utf-8"), ("Content-Length", str(len(b))), ("Cache-Control", "no-store"), ("Referrer-Policy", "no-referrer"), ("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'")):
                self.send_header(k, v)
            self.end_headers()
            self.wfile.write(b)

    class Server(http.server.ThreadingHTTPServer):
        daemon_threads = True

    class Server6(Server):
        address_family = socket.AF_INET6
    try:
        doors = [Server(("127.0.0.1", PORT), Door)]
    except OSError:
        raise Problem("Another program on this PC is using port %d. Close it and try again." % PORT, "busy") from None
    try:
        doors.append(Server6(("::1", PORT), Door))
    except OSError:
        pass                                    # (no such thing on this PC, or it's taken: the other one will do)
    for d in doors:
        threading.Thread(target=d.serve_forever, daemon=True).start()
    return got, doors


def link():
    try:
        q = json.loads(sys.stdin.readline(4000))
        if q.get("again") is True:              # signing in again: what you typed the first time
            q = read(pass_file())
        me, secret = q["id"].strip(), q["secret"].strip()
    except (ValueError, KeyError, AttributeError, TypeError, RecursionError):
        me = secret = ""
    if not re.fullmatch(r"[\x21-\x7e]{8,200}", me) or not re.fullmatch(r"[\x21-\x7e]{8,300}", secret):
        say({"error": "Copy the Client ID and the Secret from your app at developer.ford.com."})
        return 1
    state = secrets.token_hex(8)                # (Ford takes 16 letters at most)
    try:
        got, doors = wait_for(state)
        say({"open": SIGN_IN + "?" + urllib.parse.urlencode({"response_type": "code", "client_id": me, "redirect_uri": BACK, "state": state})})
        end = time.monotonic() + WAIT
        while not got and time.monotonic() < end:
            time.sleep(0.1)
        time.sleep(0.3)                         # the page gets there first
        for d in doors:
            d.shutdown()
            d.server_close()
        if not got:
            raise Problem("Nobody signed in within ten minutes. Try again when you're ready.")
        if "error" in got:
            raise Problem("Ford said no: " + got["error"])
        say({"step": "Getting your truck from Ford"})
        try:
            p = keep({"id": me, "secret": secret}, call(TOKEN, {"grant_type": "authorization_code", "code": got["code"], "redirect_uri": BACK, "client_id": me, "client_secret": secret}))
        except Problem as e:
            if e.code in ("invalid_client", "unauthorized_client", "401"):
                raise Problem("Ford doesn't accept that Client ID or Secret. New ones can take a few hours to work.") from None
            raise
        if not p.get("refresh"):
            forget(pass_file())
            raise Problem("Ford didn't give a lasting key. Try again.")
        try:
            g, p = ask(p, "garage")
            p = dict(p, name=name_of(g))
        except Problem:
            p = dict(p, name="My Ford")
        write(pass_file(), p)
    except Problem as e:
        say({"error": e.says})
        return 1
    except OSError:
        say({"error": "Couldn't save that. Is the drive full?"})
        return 1
    say({"linked": True, "name": p["name"]})
    return 0


def main(a):
    if a == ["link"]:
        return link()
    if a == ["live"]:
        return live()
    if a == ["unlink"]:
        for f in (pass_file(), state_file("car.json"), state_file("car-told.json")):
            forget(f)
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except (BrokenPipeError, KeyboardInterrupt):
        sys.exit(0)
