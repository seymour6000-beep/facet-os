#!/usr/bin/env python3
"""6.1: the equalizer. Ten bands on everything you hear, with its own setting per sound device.

  eq.py run          keep it going (Vertex Core starts this; the fallback too)
  eq.py status       {on, use, bands, custom, curve, cut, device, presets, own}
  eq.py edit         the same after each line of JSON on stdin (Settings, while you drag):
                       {"on": true} {"use": "bass"} {"band": 3, "gain": 4.5} {"save": "My mix"} {"remove": "own-1"} {}
  eq.py use ID|off   a preset for the device in use (rules, a game's own settings, the control deck)
  eq.py current      the preset in use, or "off"
  eq.py export | import     for backups and going back

The sound goes through PipeWire's own filter-chain. WirePlumber's "smart filter" puts it
between the apps and whichever device is in use, so your devices and volumes stay as they
are, and with the equalizer off the filter isn't there at all.
"""
import json
import math
import os
import re
import select
import signal
import socket
import subprocess
import sys
import time

CONFIG = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "facet", "equalizer.json")
RUNTIME = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "/tmp", "vertex")
SOCK = os.path.join(RUNTIME, "eq.sock")
NODE = "vertex.equalizer"
BANDS = [31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
MAX, RATE, Q = 12.0, 48000.0, 1.41
PRESETS = [
    ("flat", "Flat", [0] * 10),
    ("bass", "More bass", [6, 5, 4, 2, 0, 0, 0, 0, 0, 0]),
    ("voices", "Clear voices", [-4, -3, -1, 0, 2, 4, 4, 3, 1, 0]),
    ("music", "Music", [4, 3, 1, 0, -1, -1, 0, 2, 3, 4]),
    ("movies", "Movies", [4, 4, 2, 0, 0, 1, 2, 2, 2, 1]),
    ("engines", "Engines", [5, 6, 4, 2, 1, 0, -1, 0, 0, 0]),
    ("footsteps", "Footsteps", [-5, -4, -2, 0, 1, 2, 4, 5, 3, 1]),
    ("night", "Night", [-8, -6, -3, -1, 0, 1, 2, 1, 0, -1]),
]
OWN = re.compile(r"^own-\d{1,4}$")
SINK = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._:+@-]{0,199}$")


# ---------------------------------------------------------------- your settings
def gains(v):
    """Ten numbers from -12 to 12, or None."""
    if not isinstance(v, list) or len(v) != 10 or not all(isinstance(x, (int, float)) and not isinstance(x, bool) and math.isfinite(x) for x in v):
        return None
    return [round(max(-MAX, min(MAX, float(x))), 1) for x in v]


def clean(d):
    """Anything wrong is left out, so a damaged file is only a reset."""
    d = d if isinstance(d, dict) else {}
    own, seen = [], set()
    for p in d.get("presets") if isinstance(d.get("presets"), list) else []:
        if isinstance(p, dict) and isinstance(p.get("id"), str) and OWN.match(p["id"]) and p["id"] not in seen and isinstance(p.get("name"), str) and gains(p.get("bands")):
            name = " ".join(p["name"].split())[:30]
            if name and len(own) < 30:
                seen.add(p["id"])
                own.append({"id": p["id"], "name": name, "bands": gains(p["bands"])})
    known = {p[0] for p in PRESETS} | seen | {"custom"}
    dev = {}
    for k, v in (d.get("devices") if isinstance(d.get("devices"), dict) else {}).items():
        if SINK.match(k) and isinstance(v, dict) and len(dev) < 100:
            dev[k] = {"on": v.get("on") is True, "use": v["use"] if isinstance(v.get("use"), str) and v["use"] in known else "flat", "custom": gains(v.get("custom")) or [0.0] * 10}
    return {"devices": dev, "presets": own}


def load():
    try:
        with open(CONFIG, encoding="utf-8") as f:
            return clean(json.loads(f.read(1_000_000)))
    except (OSError, ValueError, RecursionError):
        return clean({})


def save(d):
    os.makedirs(os.path.dirname(CONFIG), exist_ok=True)
    tmp = CONFIG + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(clean(d), f, indent=1, ensure_ascii=False)
    os.replace(tmp, CONFIG)
    try:                                    # the running part looks right away
        with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as s:
            s.setblocking(False)
            s.sendto(b"x", SOCK)
    except OSError:
        pass


def device():
    try:
        r = subprocess.run(["pactl", "get-default-sink"], capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        return ""
    n = r.stdout.strip()
    return n if r.returncode == 0 and SINK.match(n) and not n.startswith(NODE) and n != "auto_null" else ""


def mine(d, dev):
    return d["devices"].get(dev) or {"on": False, "use": "flat", "custom": [0.0] * 10}


def bands_of(d, m):
    if m["use"] == "custom":
        return m["custom"]
    for p in PRESETS:
        if p[0] == m["use"]:
            return [float(x) for x in p[2]]
    return next((p["bands"] for p in d["presets"] if p["id"] == m["use"]), [0.0] * 10)


# ---------------------------------------------------------------- the sound
def kind(i):
    return "bq_lowshelf" if i == 0 else "bq_highshelf" if i == 9 else "bq_peaking"


def response(g, f):
    """How much louder (dB) a tone of f Hz gets: the same filters PipeWire uses."""
    z, total = complex(math.cos(2 * math.pi * f / RATE), -math.sin(2 * math.pi * f / RATE)), 0.0
    for i, db in enumerate(g):
        if not db:
            continue
        a, w = 10 ** (db / 40), 2 * math.pi * BANDS[i] / RATE
        cs, al = math.cos(w), math.sin(w) / (2 * (Q if kind(i) == "bq_peaking" else 0.7071))
        if kind(i) == "bq_peaking":
            b, c = (1 + al * a, -2 * cs, 1 - al * a), (1 + al / a, -2 * cs, 1 - al / a)
        else:
            s, t = (1 if i == 0 else -1), 2 * math.sqrt(a) * al
            b = (a * ((a + 1) - s * (a - 1) * cs + t), s * 2 * a * ((a - 1) - s * (a + 1) * cs), a * ((a + 1) - s * (a - 1) * cs - t))
            c = ((a + 1) + s * (a - 1) * cs + t, -s * 2 * ((a - 1) + s * (a + 1) * cs), (a + 1) + s * (a - 1) * cs - t)
        total += 20 * math.log10(abs(b[0] + b[1] * z + b[2] * z * z) / abs(c[0] + c[1] * z + c[2] * z * z))
    return total


POINTS = [20 * (1000 ** (i / 63)) for i in range(64)]           # 20 Hz to 20 kHz


def cut(g):
    """How far everything is turned down first, so a boost can't crackle (dB, 0 or less)."""
    return -max(0.0, max(response(g, f) for f in POINTS)) if any(x > 0 for x in g) else 0.0


def controls(g):
    return [("pre:Mult", round(10 ** (cut(g) / 20), 5))] + [("b%d:Gain" % i, x) for i, x in enumerate(g)]


def chain(g):
    nodes = ['{ type = builtin name = pre label = linear control = { "Mult" = %s "Add" = 0.0 } }' % controls(g)[0][1]]
    nodes += ['{ type = builtin name = b%d label = %s control = { "Freq" = %d.0 "Q" = %s "Gain" = %s } }' % (i, kind(i), f, Q if kind(i) == "bq_peaking" else 0.7071, g[i]) for i, f in enumerate(BANDS)]
    names = ["pre"] + ["b%d" % i for i in range(10)]
    links = ['{ output = "%s:Out" input = "%s:In" }' % p for p in zip(names, names[1:])]
    return """context.properties = { log.level = 0 }
context.spa-libs = { audio.convert.* = audioconvert/libspa-audioconvert support.* = support/libspa-support }
context.modules = [
  { name = libpipewire-module-rt args = { nice.level = -11 } flags = [ ifexists nofail ] }
  { name = libpipewire-module-protocol-native }
  { name = libpipewire-module-client-node }
  { name = libpipewire-module-adapter }
  { name = libpipewire-module-filter-chain
    args = {
      node.description = "Vertex equalizer"
      media.name = "Vertex equalizer"
      audio.rate = 48000
      filter.graph = {
        nodes = [ %s ]
        links = [ %s ]
        inputs = [ "pre:In" ]
        outputs = [ "b9:Out" ]
      }
      audio.channels = 2
      audio.position = [ FL FR ]
      capture.props = { node.name = "%s" media.class = Audio/Sink filter.smart = true filter.smart.name = "vertex-equalizer" priority.session = 0 }
      playback.props = { node.name = "%s.out" node.passive = true }
    }
  }
]
""" % ("\n".join(nodes), " ".join(links), NODE, NODE)


class Filter:
    def __init__(self):
        self.p = None
        self.g = None

    def running(self):
        return self.p is not None and self.p.poll() is None

    def start(self, g):
        path = os.path.join(RUNTIME, "equalizer.conf")
        with open(path, "w", encoding="utf-8") as f:
            f.write(chain(g))
        self.p = subprocess.Popen(["pipewire", "-c", path], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.g = g

    def stop(self):
        if self.p is not None:
            self.p.terminate()
            try:
                self.p.wait(3)
            except subprocess.TimeoutExpired:
                self.p.kill()
                self.p.wait()
            self.p = None

    def set(self, g):
        if g == self.g:
            return
        text = "{ params = [ %s ] }" % " ".join('"%s" %s' % c for c in controls(g))
        r = subprocess.run(["pw-cli", "set-param", NODE, "Props", text], capture_output=True, text=True, timeout=5)
        if r.returncode or "rror" in r.stderr + r.stdout:          # it isn't there yet, or won't: start over with these
            self.stop()
            self.start(g)
        self.g = g


def run():
    os.makedirs(RUNTIME, mode=0o700, exist_ok=True)
    try:
        os.unlink(SOCK)
    except OSError:
        pass
    s = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
    s.bind(SOCK)
    os.chmod(SOCK, 0o600)
    sub = subprocess.Popen(["pactl", "subscribe"], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    f = Filter()

    def end(*_):
        f.stop()
        sub.terminate()
        os._exit(0)
    signal.signal(signal.SIGTERM, end)
    signal.signal(signal.SIGINT, end)
    dev = device()
    while True:
        d = load()
        m = mine(d, dev)
        if dev and m["on"]:
            if f.running():
                f.set(bands_of(d, m))
            else:
                f.stop()
                f.start(bands_of(d, m))
        else:
            f.stop()
        while True:
            ready = select.select([s, sub.stdout], [], [], 30)[0]
            if sub.poll() is not None:                  # no sound system (yet): wait for it
                f.stop()
                time.sleep(3)
                sub = subprocess.Popen(["pactl", "subscribe"], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
                time.sleep(0.5)
                dev = device()
                break
            if f.p is not None and not f.running():
                return 1
            if s in ready:
                s.setblocking(False)
                try:
                    while True:
                        s.recv(16)
                except OSError:
                    pass
                break
            if sub.stdout in ready:
                # "Event 'change' on server": maybe another device is in use now
                if b"server" in os.read(sub.stdout.fileno(), 65536):
                    new = device()
                    if new != dev:
                        dev = new
                        break


# ---------------------------------------------------------------- what Settings asks
def status(d, dev):
    m = mine(d, dev)
    g = bands_of(d, m)
    return {"ok": True, "on": m["on"], "use": m["use"], "bands": g, "custom": m["custom"], "device": dev, "cut": round(cut(g), 1),
            "curve": [round(response(g, f), 2) for f in POINTS], "own": d["presets"], "presets": [{"id": i, "name": n} for i, n, _ in PRESETS]}


def change(d, dev, q):
    """One request. "" when it worked, or what to tell you."""
    m = dict(mine(d, dev))
    if not dev:
        return "No speakers or headphones found."
    if "on" in q:
        m["on"] = q["on"] is True
    if "use" in q:
        if q["use"] == "off":
            m["on"] = False
        elif isinstance(q["use"], str) and q["use"] in {p[0] for p in PRESETS} | {p["id"] for p in d["presets"]} | {"custom"}:
            m["use"], m["on"] = q["use"], True
        else:
            return "There's no such preset."
    if "band" in q:
        i, g = q["band"], q.get("gain")
        if type(i) is not int or not 0 <= i < 10 or type(g) not in (int, float) or not math.isfinite(g):
            return "That value can't be used."
        c = list(bands_of(d, m))                # carries on from the preset you were on
        c[i] = round(max(-MAX, min(MAX, float(g))), 1)
        m["use"], m["custom"], m["on"] = "custom", c, True
    if "save" in q:
        name = " ".join(str(q["save"]).split())[:30]
        if not name:
            return "Give it a name first."
        same = next((p for p in d["presets"] if p["name"].lower() == name.lower()), None)
        if same:
            same["bands"] = list(bands_of(d, m))
        elif len(d["presets"]) >= 30:
            return "That's as many presets as fit. Remove one first."
        else:
            n = 1 + max([int(p["id"][4:]) for p in d["presets"]] or [0])
            same = {"id": "own-%d" % n, "name": name, "bands": list(bands_of(d, m))}
            d["presets"].append(same)
        m["use"], m["on"] = same["id"], True
    if "remove" in q:
        for p in [p for p in d["presets"] if p["id"] == q["remove"]]:
            for v in [m] + list(d["devices"].values()):
                if v["use"] == p["id"]:         # sounds the same as before, just without the name
                    v["use"], v["custom"] = "custom", list(p["bands"])
            d["presets"].remove(p)
    d["devices"][dev] = m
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
        d, dev = load(), device() if "band" not in q else edit.dev
        edit.dev = dev
        err = change(d, dev, q) if q else ""
        if q and not err:
            try:
                save(d)
            except OSError:
                err = "Couldn't save that. Is the drive full?"
        r = status(load(), dev)
        out(dict(r, ok=False, error=err) if err else r)
    return 0


edit.dev = ""


def main(a):
    if a == ["run"]:
        return run()
    if a == ["status"]:
        return out(status(load(), device()))
    if a == ["edit"]:
        edit.dev = device()
        return edit()
    if a == ["current"]:
        m = mine(load(), device())
        print(m["use"] if m["on"] else "off")
        return 0
    if len(a) == 2 and a[0] == "use":
        d = load()
        err = change(d, device(), {"use": a[1]})
        if err:
            print(err, file=sys.stderr)
            return 1
        save(d)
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
