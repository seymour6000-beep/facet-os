#!/usr/bin/env python3
"""6.1: the equalizer. Ten bands on everything you hear, with its own setting per sound device.

  eq.py run          keep it going (Alloy Core starts this; the fallback too)
  eq.py status       {on, use, bands, custom, curve, cut, device, presets, own, tone, balance, width, feed, phones}
  eq.py edit         the same after each line of JSON on stdin (Settings, while you drag):
                       {"on": true} {"use": "bass"} {"band": 3, "gain": 4.5} {"save": "My mix"} {"remove": "own-1"} {}
                       2.1: {"tone": "bass", "gain": 3} {"balance": -20} {"width": 130} {"feed": true}
                       {"phones": false} {"hold": true} (hear it without, until {"hold": false})
  eq.py phones find WORDS | use ID     2.1: corrections for some 6000 headphones (AutoEq's, from the internet)
  eq.py meter        2.1: ten numbers from 0 to 1 a few times a second: what's playing, band by band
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
import urllib.parse
import urllib.request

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
    # 2.1
    ("rock", "Rock", [4, 3, 2, 0, -1, 0, 2, 3, 3, 2]),
    ("country", "Country", [2, 3, 2, 0, 0, 1, 2, 3, 2, 1]),
    ("podcasts", "Podcasts", [-6, -4, -1, 1, 2, 3, 3, 2, 0, -2]),
    ("quiet", "Quiet listening", [6, 5, 3, 1, 0, 0, 0, 1, 3, 4]),
    ("small", "Small speakers", [-8, -2, 4, 5, 2, 0, 0, 1, 2, 2]),
    ("soft", "Softer highs", [0, 0, 0, 0, 0, 0, -1, -3, -4, -5]),
]
TONES = {"bass": (0, 1, 2, 3), "voices": (4, 5, 6), "treble": (7, 8, 9)}        # what the three simple sliders move
FEED = 0.32                                                                     # how much of the other side headphones get
OWN = re.compile(r"^own-\d{1,4}$")
SINK = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._:+@-]{0,199}$")


# ---------------------------------------------------------------- your settings
def gains(v):
    """Ten numbers from -12 to 12, or None."""
    if not isinstance(v, list) or len(v) != 10 or not all(isinstance(x, (int, float)) and not isinstance(x, bool) and math.isfinite(x) for x in v):
        return None
    return [round(max(-MAX, min(MAX, float(x))), 1) for x in v]


def number(v, low, high, other):
    return int(max(low, min(high, round(v)))) if isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v) else other


def phones_of(v):
    if not isinstance(v, dict) or not isinstance(v.get("name"), str) or not gains(v.get("bands")):
        return None
    return {"name": " ".join(v["name"].split())[:80], "by": " ".join(str(v.get("by") or "").split())[:60], "bands": gains(v["bands"])}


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
            dev[k] = {"on": v.get("on") is True, "use": v["use"] if isinstance(v.get("use"), str) and v["use"] in known else "flat", "custom": gains(v.get("custom")) or [0.0] * 10,
                      "balance": number(v.get("balance"), -100, 100, 0), "width": number(v.get("width"), 0, 200, 100), "feed": v.get("feed") is True, "phones": phones_of(v.get("phones"))}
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
    poke(b"x")


def poke(what):                             # the running part looks right away
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as s:
            s.setblocking(False)
            s.sendto(what, SOCK)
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
    return d["devices"].get(dev) or {"on": False, "use": "flat", "custom": [0.0] * 10, "balance": 0, "width": 100, "feed": False, "phones": None}


def bands_of(d, m):
    if m["use"] == "custom":
        return m["custom"]
    for p in PRESETS:
        if p[0] == m["use"]:
            return [float(x) for x in p[2]]
    return next((p["bands"] for p in d["presets"] if p["id"] == m["use"]), [0.0] * 10)


def total(d, m):
    """What each band really gets: the preset, on top of your headphones' correction."""
    fix = m["phones"]["bands"] if m["phones"] else [0.0] * 10
    return [round(max(-18.0, min(18.0, a + b)), 1) for a, b in zip(bands_of(d, m), fix)]


# ---------------------------------------------------------------- the sound
def kind(i):
    return "bq_lowshelf" if i == 0 else "bq_highshelf" if i == 9 else "bq_peaking"


def response(g, f):
    """How much louder (dB) a tone of f Hz gets: the same filters PipeWire uses."""
    z, total_db = complex(math.cos(2 * math.pi * f / RATE), -math.sin(2 * math.pi * f / RATE)), 0.0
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
        total_db += 20 * math.log10(abs(b[0] + b[1] * z + b[2] * z * z) / abs(c[0] + c[1] * z + c[2] * z * z))
    return total_db


POINTS = [20 * (1000 ** (i / 63)) for i in range(64)]           # 20 Hz to 20 kHz


def cut(g):
    """How far everything is turned down first, so a boost can't crackle (dB, 0 or less)."""
    return -max(0.0, max(response(g, f) for f in POINTS)) if any(x > 0 for x in g) else 0.0


def sides(m):
    """2.1: how the two sides are mixed: [own, other, other turned over, other's lows] for left and right.
    Together they never come to more than 1, so this can't crackle either."""
    w, feed = m["width"] / 100, FEED if m["feed"] else 0.0
    own, other = (1 + w) / 2, (1 - w) / 2
    full = own + abs(other) + feed
    out = []
    for bal in (min(1.0, 1 - m["balance"] / 100), min(1.0, 1 + m["balance"] / 100)):
        out.append([round(x / full * bal, 5) for x in (own, max(0.0, other), max(0.0, -other), feed)])
    return out


PLAIN = {"width": 100, "feed": False, "balance": 0}


def controls(g, m=PLAIN, level=None):
    """Everything the filter is set to. `level`: how loud instead of the usual cut (dB)."""
    out = []
    for c, mix in zip("lr", sides(m)):
        out += [(c + "p:Mult", round(10 ** ((cut(g) if level is None else level) / 20), 5))] + [("%s%d:Gain" % (c, i), x) for i, x in enumerate(g)]
        out += [("%sm:Gain %d" % (c, i + 1), x) for i, x in enumerate(mix)]
    return out


def chain(g, m=PLAIN):
    v, nodes, links = dict(controls(g, m)), [], []
    for c, o in ("lr", "rl"):
        nodes.append('{ type = builtin name = %sp label = linear control = { "Mult" = %s "Add" = 0.0 } }' % (c, v[c + "p:Mult"]))
        nodes += ['{ type = builtin name = %s%d label = %s control = { "Freq" = %d.0 "Q" = %s "Gain" = %s } }' % (c, i, kind(i), f, Q if kind(i) == "bq_peaking" else 0.7071, g[i]) for i, f in enumerate(BANDS)]
        nodes.append('{ type = builtin name = %si label = linear control = { "Mult" = -1.0 "Add" = 0.0 } }' % c)              # turned over: what makes it wider
        nodes.append('{ type = builtin name = %sx label = bq_lowpass control = { "Freq" = 700.0 "Q" = 0.7071 } }' % c)         # the lows the other ear hears too
        nodes.append('{ type = builtin name = %sm label = mixer control = { %s } }' % (c, " ".join('"Gain %d" = %s' % (i, v["%sm:Gain %d" % (c, i)]) for i in range(1, 5))))
        names = [c + "p"] + ["%s%d" % (c, i) for i in range(10)]
        links += ['{ output = "%s:Out" input = "%s:In" }' % p for p in zip(names, names[1:])]
        links += ['{ output = "%s9:Out" input = "%s:In" }' % (c, x) for x in (c + "i", c + "x")]
        links += ['{ output = "%s:Out" input = "%sm:In %d" }' % (a, c, i + 1) for i, a in enumerate((c + "9", o + "9", o + "i", o + "x"))]
    return """context.properties = { log.level = 0 }
context.spa-libs = { audio.convert.* = audioconvert/libspa-audioconvert support.* = support/libspa-support }
context.modules = [
  { name = libpipewire-module-rt args = { nice.level = -11 } flags = [ ifexists nofail ] }
  { name = libpipewire-module-protocol-native }
  { name = libpipewire-module-client-node }
  { name = libpipewire-module-adapter }
  { name = libpipewire-module-filter-chain
    args = {
      node.description = "Aphelion equalizer"
      media.name = "Aphelion equalizer"
      audio.rate = 48000
      filter.graph = {
        nodes = [ %s ]
        links = [ %s ]
        inputs = [ "lp:In" "rp:In" ]
        outputs = [ "lm:Out" "rm:Out" ]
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
        self.now = None

    def running(self):
        return self.p is not None and self.p.poll() is None

    def start(self, g, m):
        path = os.path.join(RUNTIME, "equalizer.conf")
        with open(path, "w", encoding="utf-8") as f:
            f.write(chain(g, m))
        self.p = subprocess.Popen(["pipewire", "-c", path], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.now = controls(g, m)

    def stop(self):
        if self.p is not None:
            self.p.terminate()
            try:
                self.p.wait(3)
            except subprocess.TimeoutExpired:
                self.p.kill()
                self.p.wait()
            self.p = None

    def set(self, g, m, level=None):
        want = controls(g, m, level)
        new = [c for c in want if c not in (self.now or [])]
        if not new:
            return
        text = "{ params = [ %s ] }" % " ".join('"%s" %s' % c for c in new)
        r = subprocess.run(["pw-cli", "set-param", NODE, "Props", text], capture_output=True, text=True, timeout=5)
        if r.returncode or "rror" in r.stderr + r.stdout:          # it isn't there yet, or won't: start over with these
            self.stop()
            self.start(g, m)
        self.now = want


def as_loud(g):
    """How loud the plain sound must be to seem as loud as with these bands, for comparing."""
    f = [x for x in POINTS if 80 < x < 9000]
    return min(0.0, sum(response(g, x) for x in f) / len(f) + cut(g))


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
    held = 0.0                                  # comparing: the plain sound until then
    while True:
        d = load()
        m = mine(d, dev)
        if dev and m["on"]:
            g = total(d, m)
            if not f.running():
                f.stop()
                f.start(g, m)
            elif time.monotonic() < held:
                f.set([0.0] * 10, PLAIN, as_loud(g))
            else:
                f.set(g, m)
        else:
            f.stop()
        while True:
            left = held - time.monotonic()
            ready = select.select([s, sub.stdout], [], [], max(0.05, min(30, left)) if left > 0 else 30)[0]
            if held and time.monotonic() >= held:           # nobody let go: it doesn't stay that way
                held = 0.0
                break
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
                        w = s.recv(16)
                        held = time.monotonic() + 20 if w == b"hold" else 0.0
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
    g, all_ = bands_of(d, m), total(d, m)
    return {"ok": True, "on": m["on"], "use": m["use"], "bands": g, "custom": m["custom"], "device": dev, "cut": round(cut(all_), 1),
            "curve": [round(response(all_, f), 2) for f in POINTS], "tone": {k: round(sum(g[i] for i in v) / len(v), 1) for k, v in TONES.items()},
            "balance": m["balance"], "width": m["width"], "feed": m["feed"], "phones": m["phones"], "own": d["presets"], "presets": [{"id": i, "name": n} for i, n, _ in PRESETS]}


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
    if "tone" in q:                             # bass, voices or treble: its bands go up or down together
        which, g = TONES.get(q["tone"]) if isinstance(q["tone"], str) else None, q.get("gain")
        if not which or type(g) not in (int, float) or not math.isfinite(g):
            return "That value can't be used."
        c = list(bands_of(d, m))
        by = max(-MAX, min(MAX, float(g))) - sum(c[i] for i in which) / len(which)
        for i in which:
            c[i] = round(max(-MAX, min(MAX, c[i] + by)), 1)
        m["use"], m["custom"], m["on"] = "custom", c, True
    for k, low, high in (("balance", -100, 100), ("width", 0, 200)):
        if k in q:
            v = number(q[k], low, high, None)
            if v is None:
                return "That value can't be used."
            m[k], m["on"] = v, True
    if "feed" in q:
        m["feed"] = q["feed"] is True
        m["on"] = m["on"] or m["feed"]
    if "phones" in q:                           # (putting one on: phones_use)
        m["phones"] = phones_of(q["phones"])
        m["on"] = m["on"] or m["phones"] is not None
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


# ---------------------------------------------------------------- your headphones (2.1)
# AutoEq (github.com/jaakkopasanen/AutoEq, MIT) works out from measurements how to make a pair
# of headphones sound even. It has them for ten bands at the same places as ours.
AUTOEQ = os.environ.get("VERTEX_AUTOEQ", "https://raw.githubusercontent.com/jaakkopasanen/AutoEq/master/results/")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "facet", "headphones.md")
BEST = ["oratory1990", "Rtings", "crinacle", "Innerfidelity", "Headphone.com Legacy", "Super Review"]           # whose measurements first
ENTRY = re.compile(r"^- \[(.+?)\]\(\./(.+)\) by (.+?)(?: on (.+))?$")


def fetch(path, most):
    with urllib.request.urlopen(urllib.request.Request(AUTOEQ + path, headers={"User-Agent": "Alloy"}), timeout=15) as r:
        return r.read(most).decode("utf-8", "replace")


def phones_list():
    """[(name, id, whose)], kept for a month."""
    try:
        old = time.time() - os.path.getmtime(CACHE)
    except OSError:
        old = None
    if old is None or old > 30 * 86400:
        try:
            text = fetch("INDEX.md", 8_000_000)
            if text.count("\n- [") < 100:
                raise ValueError("not the list")
            os.makedirs(os.path.dirname(CACHE), exist_ok=True)
            with open(CACHE + ".tmp", "w", encoding="utf-8") as f:
                f.write(text)
            os.replace(CACHE + ".tmp", CACHE)
        except (OSError, ValueError):
            if old is None:
                raise
    with open(CACHE, encoding="utf-8") as f:
        return [(m[1], m[2], m[3]) for m in map(ENTRY.match, f.read().splitlines()) if m]


def rank(by):
    return BEST.index(by) if by in BEST else len(BEST)


def phones_find(words):
    words = re.findall(r"[a-z0-9]+", words.lower())[:8]
    if not words:
        return []
    got = {}
    for name, path, by in phones_list():
        n = name.lower()
        have = re.findall(r"[a-z0-9]+", n)
        if all(any(h.startswith(w) for h in have) or (len(w) > 2 and w in n) for w in words):
            if n not in got or rank(by) < rank(got[n]["by"]):
                got[n] = {"id": path, "name": name, "by": by}
    # the closest first: nothing left over in its name, then the shortest
    return sorted(got.values(), key=lambda p: (len(re.findall(r"[a-z0-9]+", p["name"].lower())) - len(words), p["name"].lower()))[:40]


def phones_bands(text):
    """AutoEq's ten, made to fit our two shelves at the ends."""
    got = {int(m[1]): float(m[2]) for m in re.finditer(r"^Filter \d+: ON PK Fc (\d+) Hz Gain (-?\d+(?:\.\d+)?) dB Q 1\.41", text, re.M)}
    if sorted(got) != BANDS:
        return None
    want = [sum(peak(got[c], c, f) for c in BANDS) for f in BANDS]
    g = [0.0] * 10
    for _ in range(12):
        g = [max(-MAX, min(MAX, a + 0.6 * (w - response(g, f)))) for a, w, f in zip(g, want, BANDS)]
    return gains([min(8.0, g[0])] + g[1:9] + [min(6.0, g[9])])          # (not too much at the very ends: measurements mean little there)


def peak(db, at, f):
    a, w, z = 10 ** (db / 40), 2 * math.pi * at / RATE, complex(math.cos(2 * math.pi * f / RATE), -math.sin(2 * math.pi * f / RATE))
    al, cs = math.sin(w) / (2 * 1.41), math.cos(w)
    return 20 * math.log10(abs((1 + al * a) - 2 * cs * z + (1 - al * a) * z * z) / abs((1 + al / a) - 2 * cs * z + (1 - al / a) * z * z))


def phones(a):
    try:
        if a[0] == "find":
            return out({"ok": True, "found": phones_find(" ".join(a[1:]))})
        p = next((p for p in phones_list() if p[1] == a[1]), None)
        b = phones_bands(fetch(p[1] + "/" + p[1].rsplit("/", 1)[-1] + "%20FixedBandEQ.txt", 100_000)) if p else None
    except (OSError, ValueError) as e:
        if getattr(e, "code", 0) == 404:
            return out({"ok": False, "error": "There's no correction for that one."})
        return out({"ok": False, "error": "Couldn't get the headphone list. Check the internet and try again."})
    if not b:
        return out({"ok": False, "error": "There's no correction for that one."})
    d, dev = load(), device()
    err = change(d, dev, {"phones": {"name": p[0], "by": p[2], "bands": b}})
    if err:
        return out({"ok": False, "error": err})
    save(d)
    return out(status(load(), dev))


# ---------------------------------------------------------------- what's playing (2.1)
def spectrum(x):
    n = len(x)
    if n == 1:
        return x
    a, b = spectrum(x[::2]), spectrum(x[1::2])
    t = [w * y for w, y in zip(TURN[n], b)]
    return [p + q for p, q in zip(a, t)] + [p - q for p, q in zip(a, t)]


SIZE = 2048
TURN = {}


def levels(s):
    """Ten numbers from 0 (quiet) to 1 (as loud as it goes) for SIZE samples of -32768..32767."""
    if not TURN:
        for k in range(1, 12):
            TURN[2 ** k] = [complex(math.cos(2 * math.pi * i / 2 ** k), -math.sin(2 * math.pi * i / 2 ** k)) for i in range(2 ** (k - 1))]
    y = spectrum([complex(v * (0.5 - 0.5 * math.cos(2 * math.pi * i / SIZE)) / 32768) for i, v in enumerate(s)])
    out_ = []
    for f in BANDS:
        lo, hi = max(1, int(f / 1.414 * SIZE / RATE)), max(2, int(f * 1.414 * SIZE / RATE) + 1)
        e = math.sqrt(sum(abs(v) ** 2 for v in y[lo:hi])) / (SIZE / 2)          # (both sides come added together)
        out_.append(round(max(0.0, min(1.0, (20 * math.log10(max(e, 1e-6)) + 60) / 54)), 3))
    return out_


def meter():
    import array
    dev = device()
    # joined to the speakers by hand: asked for by name, WirePlumber hands over the sound from before the equalizer
    p = subprocess.Popen(["parec", "-d", "@DEFAULT_MONITOR@", "--property=node.autoconnect=false", "--raw", "--format=s16le", "--rate=48000", "--channels=1", "--latency-msec=40", "--property=node.name=vertex.equalizer.meter"],
                         stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    signal.signal(signal.SIGTERM, lambda *_: (p.terminate(), os._exit(0)))
    joined = False
    for _ in range(20):
        time.sleep(0.1)
        joined = any([subprocess.run(["pw-link", dev + ":monitor_" + c, "vertex.equalizer.meter:input_" + o], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0
                      for c, o in (("FL", "MONO"), ("FR", "MONO"), ("MONO", "MONO"))])
        if joined or p.poll() is not None:
            break
    if not joined:
        p.terminate()
        return 1
    s, last, quiet = array.array("h", [0] * SIZE), 0.0, False
    try:
        while True:
            b = p.stdout.read(3200)                     # a thirtieth of a second
            if len(b) < 3200:
                return 1
            s = s[1600:] + array.array("h", b)
            if time.monotonic() - last < 0.06:
                continue
            last = time.monotonic()
            now = not any(s)
            if not (now and quiet):                     # nothing playing: say so once
                out([0] * 10 if now else levels(s))
            quiet = now
    except (BrokenPipeError, KeyboardInterrupt):
        return 0
    finally:
        p.terminate()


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
        if "hold" in q:                                 # nothing to keep: only what you hear for now
            poke(b"hold" if q["hold"] is True else b"free")
            out(status(load(), edit.dev))
            continue
        d, dev = load(), device() if not {"band", "tone", "balance", "width"} & set(q) else edit.dev
        edit.dev = dev
        err = change(d, dev, q) if q else ""
        if q and not err:
            try:
                save(d)
            except OSError:
                err = "Couldn't save that. Is the drive full?"
        r = status(load(), dev)
        out(dict(r, ok=False, error=err) if err else r)
    poke(b"free")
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
    if a == ["meter"]:
        return meter()
    if len(a) >= 2 and a[0] == "phones" and (a[1] == "find" or (a[1] == "use" and len(a) == 3)):
        return phones(a[1:])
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
