#!/usr/bin/python3 -I
"""Vertex 4.2: Settings > Backup. Your settings in one file, and back again.

  backup.py places              where a backup can go: Documents, and USB sticks that are open
  backup.py save [FOLDER]       {ok, path, name}
  backup.py list                the backups found on this PC and on USB sticks
  backup.py restore FILE        {ok, skipped: [...], now: {corners, motion, autohide}, undo}
  backup.py snapshot            6.0: a point to go back to, if anything changed {saved, changed: [...]}
  backup.py undo-list           6.0: those points, newest first
  backup.py undo ID             6.0: go back to one (like restore)

What's in it: colours, corners, taskbar style, pinned apps, background (your own picture
too), where your desktop icons sit, keyboard, mouse, power, night light, notifications,
default apps, apps that open at sign-in, your weather town and the gaming switches.
Never in it: passwords, accounts, the GitHub or mail sign-in, Wi-Fi, browser data, your
files. Only the settings named here are ever read; nothing is copied wholesale.

The file is a zip with settings.json (and background.jpg...). Restoring treats it as
untrusted: every value is checked, then set with the same commands Settings uses, and
nothing from the file is ever run. A copy of the settings you had goes next to it first.
"""
import fcntl
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import zipfile
import zlib

HOME = os.path.expanduser("~")
STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.join(HOME, ".local/state"), "facet")
LIB = os.environ.get("FACET_LIB", "/usr/libexec/facet")
EXT = ".vertexbackup"
FOLDER = "Alloy backups"
VERTEX_FOLDER = "Vertex backups"       # backups made before the PC moved to Alloy still work
# things Vertex had that Alloy doesn't, and what they become ("" = left out quietly)
FROM_VERTEX = {("theme", "halo"): "alloy", ("taskbar", "glow"): "halo"}
OLD_WALLS = ("cabin", "xmastree", "village", "winterhaul", "baubles", "candycane")
MAX_JSON = 1_000_000
MAX_PICTURE = 80_000_000
PICTURES = ("jpg", "png", "webp", "bmp")

# from facet-settings, with the values it takes
SWITCHES = ("mouse", "search", "motion", "warm", "clips", "cliplen", "overlay", "needswindows",
            "screenoff", "sleep", "drive", "nightmode", "nightwarm")
# everything a damaged or made-up file can throw: one bad backup must not hide the good ones
DAMAGED = (OSError, ValueError, OverflowError, RuntimeError, NotImplementedError, EOFError, zlib.error, zipfile.BadZipFile)
LOOK = ("theme", "accent", "corners", "taskbar", "icons")
WORD = re.compile(r"^[a-z0-9][a-z0-9-]{0,40}$")


def out(obj):
    print(json.dumps(obj))


def fail(msg):
    out({"ok": False, "error": msg})
    sys.exit(1)


def run(cmd, timeout=60):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, stdin=subprocess.DEVNULL)
        return p.returncode, p.stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return 1, ""


def ask(*cmd):
    """What a helper says, as JSON (None if it can't)."""
    code, text = run(list(cmd))
    try:
        return json.loads(text) if code == 0 else None
    except ValueError:
        return None


def read_state(name):
    try:
        with open(os.path.join(STATE, name), encoding="utf-8") as f:
            return f.read(MAX_JSON).strip()
    except (OSError, UnicodeDecodeError):
        return ""


def clean_spots(d):
    """Where desktop icons sit: {file name: [column, row]}."""
    if not isinstance(d, dict):
        return {}
    return {k: [v[0], v[1]] for k, v in list(d.items())[:1000]
            if isinstance(k, str) and k and "/" not in k and len(k) <= 255 and isinstance(v, list) and len(v) == 2
            and all(type(n) is int and 0 <= n < 500 for n in v)}


def documents():
    code, d = run(["xdg-user-dir", "DOCUMENTS"], timeout=5)
    return d if code == 0 and d.startswith("/") and os.path.isdir(d) and d.rstrip("/") != HOME.rstrip("/") else os.path.join(HOME, "Documents")


def sticks():
    found = ask(os.path.join(LIB, "files.py"), "drives")
    return [d for d in found or [] if d.get("eject") and d.get("path")]


def places():
    return [{"id": os.path.join(documents(), FOLDER), "name": "Documents"}] + \
           [{"id": os.path.join(d["path"], FOLDER), "name": d["name"]} for d in sticks() if not d.get("readonly")]


# ---------------------------------------------------------------- save
def collect():
    s = {}
    got = ask("facet-settings", "get") or {}
    s["switches"] = {k: str(got[k]) for k in SWITCHES if k in got}
    s["look"] = {}
    for k in LOOK:
        code, v = run(["facet-look", k, "status"])
        if code == 0 and WORD.match(v):
            s["look"][k] = v
    s["bar"] = dict(l.split("=", 1) for l in run(["facet-look", "bar", "status"])[1].splitlines() if re.match(r"^[a-z]+=[a-z]+$", l))     # 4.3
    s["snap"] = dict(l.split("=", 1) for l in run(["facet-look", "snap", "status"])[1].splitlines() if re.match(r"^[a-z]+=[a-z0-9]+$", l))     # Alloy 2.4
    code, v = run(["facet-taskbar", "autohide", "status"])
    s["autohide"] = v if v in ("on", "off") else "off"
    code, v = run(["facet-wallpaper", "current"])
    s["background"] = v if WORD.match(v) else "on"
    s["pins"] = read_state("pins")
    try:
        s["spots"] = clean_spots(json.loads(read_state("desktop-spots.json") or "{}"))
    except ValueError:
        s["spots"] = {}
    try:                    # Alloy's own strip (Wallpaper.qml); "spots" was Vertex's grid
        s["strip"] = clean_spots(json.loads(read_state("desktop-strip.json") or "{}"))
    except ValueError:
        s["strip"] = {}
    for k in ("keyboard", "mouse", "access"):
        s[k] = ask("facet-system", k) or {}
    s["clock24"] = bool((ask("facet-system", "time") or {}).get("clock24"))
    s["muted"] = [a["name"] for a in (ask("facet-system", "notify") or {}).get("apps", []) if not a.get("on")]
    s["apps"] = {a["kind"]: a["current"] for a in ask("facet-system", "apps") or [] if a.get("current")}
    s["startup"] = [{"id": a["id"], "name": a["name"]} for a in (ask("facet-system", "startup") or {}).get("apps", []) if a.get("on")]
    w = ask("facet-weather", "config") or {}
    s["weather"] = {k: w[k] for k in ("enabled", "unit", "place", "region", "country", "lat", "lon") if k in w}
    s["equalizer"] = ask(os.path.join(LIB, "eq.py"), "export") or {}          # 6.1
    s["corsair"] = ask(os.path.join(LIB, "gear.py"), "export") or {}           # 6.2
    s["tablet"] = ask(os.path.join(LIB, "tablet.py"), "export") or {}          # 6.3
    return s


def own_picture():
    p = read_state("own-picture").split("\n")[0]
    ext = os.path.splitext(p)[1][1:].lower()
    keep = os.path.realpath(os.path.join(STATE, "backgrounds"))
    if ext in PICTURES and os.path.isfile(p) and os.path.dirname(os.path.realpath(p)) == keep and os.path.getsize(p) <= MAX_PICTURE:
        return p, ext
    return None, ""


def version():
    try:
        with open("/usr/share/facet/version") as f:
            return f.read(32).strip()
    except OSError:
        return ""


def save(folder, title="Alloy settings"):
    os.makedirs(folder, exist_ok=True)
    now = time.time()
    base = "%s %s" % (title, time.strftime("%Y-%m-%d %H-%M", time.localtime(now)))
    path, n = os.path.join(folder, base + EXT), 2
    while os.path.lexists(path):
        path, n = os.path.join(folder, "%s (%d)%s" % (base, n, EXT)), n + 1
    data = {"format": 1, "made": int(now), "version": version(), "settings": collect()}
    pic, ext = own_picture()
    tmp = path + ".part"
    try:
        with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as z:
            z.writestr("settings.json", json.dumps(data, indent=1, ensure_ascii=False))
            if pic:
                z.write(pic, "background." + ext, zipfile.ZIP_STORED)
        read_backup(tmp)             # it opens again: only then does it get its name
        os.rename(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise
    run(["sync", "-f", path])        # on the stick, not just in memory
    return path


# ---------------------------------------------------------------- 6.0: automatic undo
# Alloy Core asks for a snapshot shortly after you change something. Each one is an
# ordinary backup in Alloy's own folder; "what changed after it" is worked out from
# the one that follows, so nothing has to be written down before a change.
UNDO = os.path.join(os.path.dirname(STATE), "vertex-core", "undo")
UNDO_KEEP = 20
UNDO_BYTES = 300_000_000
SOON = 600          # changes this close together are one step back
UNDO_ID = re.compile(r"^\d{12}$")
LABELS = {"look": "Theme & colours", "bar": "Taskbar", "snap": "Window snapping", "autohide": "Taskbar", "background": "Background", "pins": "Pinned apps",
          "spots": "Desktop icons", "strip": "Desktop icons", "keyboard": "Keyboard", "mouse": "Mouse", "access": "Accessibility", "clock24": "Clock",
          "muted": "Notifications", "apps": "Default apps", "startup": "Startup apps", "weather": "Weather", "equalizer": "Equalizer", "corsair": "Corsair", "tablet": "Touch and tablet"}
SWITCH_LABELS = {"mouse": "Mouse", "search": "File search", "motion": "Motion", "warm": "Startup apps", "screenoff": "Power & sleep",
                 "sleep": "Power & sleep", "drive": "Power & sleep", "nightmode": "Night light", "nightwarm": "Night light"}
LOOK_LABELS = {"accent": "Accent colour", "corners": "Corner style", "taskbar": "Taskbar", "icons": "Icons"}


def changed(a, b):
    """What's different between two sets of settings, in the words Settings uses."""
    res = []
    for k in list(b) + [k for k in a if k not in b]:
        x, y = a.get(k), b.get(k)
        if x == y:
            continue
        if k in ("switches", "look") and isinstance(x, dict) and isinstance(y, dict):
            names = SWITCH_LABELS if k == "switches" else LOOK_LABELS
            # one that couldn't be read this time isn't a change
            res += [names.get(i, "Gaming" if k == "switches" else LABELS["look"]) for i in y if i in x and x[i] != y[i]]
        elif x and y or isinstance(y, (list, bool, str)):
            res.append(LABELS.get(k, "Settings"))
    return list(dict.fromkeys(res))


def undo_points():
    """[(id, settings data)], oldest first."""
    try:
        names = sorted(n[:-len(EXT)] for n in os.listdir(UNDO) if n.endswith(EXT) and UNDO_ID.match(n[:-len(EXT)]))
    except OSError:
        return []
    res = []
    for n in names:
        try:
            res.append((n, read_backup(os.path.join(UNDO, n + EXT))[0]))
        except (TypeError,) + DAMAGED:
            continue
    return res


def snapshot(now=None):
    now = int(now or time.time())
    old = undo_points()
    path = save(UNDO, "new")
    data = read_backup(path)[0]
    diff = []
    if old:
        diff = changed(old[-1][1]["settings"], data["settings"])
        same_picture = _picture_mark(os.path.join(UNDO, old[-1][0] + EXT)) == _picture_mark(path)
        if not same_picture and "Background" not in diff:
            diff.append("Background")
        if not diff and old[-1][1].get("version") == data.get("version"):
            os.unlink(path)
            return {"saved": False, "changed": []}
        # a few changes in a row are one step: drop the in-between point
        if len(old) > 1 and now - int(old[-1][0]) < SOON and old[-1][1].get("version") == data.get("version") == old[-2][1].get("version"):
            os.unlink(os.path.join(UNDO, old[-1][0] + EXT))
            if changed(old[-2][1]["settings"], data["settings"]) == [] and _picture_mark(os.path.join(UNDO, old[-2][0] + EXT)) == _picture_mark(path):
                os.unlink(path)                      # back to how it was: nothing to undo
                return {"saved": True, "changed": []}
    n = max([now] + [int(i) + 1 for i, _ in old])          # always the newest, even if the clock went back
    os.rename(path, os.path.join(UNDO, "%012d%s" % (n, EXT)))
    left, size = [i for i, _ in undo_points()], 0
    for k, i in enumerate(reversed(left)):
        p = os.path.join(UNDO, i + EXT)
        size += os.path.getsize(p)
        if k >= UNDO_KEEP or (k > 1 and size > UNDO_BYTES):
            os.unlink(p)
    return {"saved": True, "changed": diff}


def _picture_mark(path):
    with zipfile.ZipFile(path) as z:
        return sorted((i.filename, i.CRC) for i in z.infolist() if i.filename != "settings.json")


def undo_list():
    pts, res = undo_points(), []
    for (i, a), (j, b) in zip(pts, pts[1:]):         # the newest one is how things are now
        what = changed(a["settings"], b["settings"])
        up = b.get("version") if a.get("version") != b.get("version") else ""
        if _picture_mark(os.path.join(UNDO, i + EXT)) != _picture_mark(os.path.join(UNDO, j + EXT)) and "Background" not in what:
            what.append("Background")
        res.append({"id": i, "made": int(j), "what": what, "update": up if isinstance(up, str) and re.match(r"^[0-9.]{1,16}$", up) else ""})
    return res[::-1]


def undo(i):
    if not UNDO_ID.match(i) or not os.path.isfile(os.path.join(UNDO, i + EXT)):
        fail("That point isn't there any more.")
    snapshot()                                       # so going back can be undone too
    if not os.path.isfile(os.path.join(UNDO, i + EXT)):
        fail("That point isn't there any more.")
    r = restore(os.path.join(UNDO, i + EXT), keep=False)
    snapshot()
    return r


# ---------------------------------------------------------------- list
def read_backup(path):
    """(data, picture's name in the zip or "") or an error. Sizes are checked before reading."""
    with zipfile.ZipFile(path) as z:
        names = {i.filename: i for i in z.infolist()}
        info = names.get("settings.json")
        if info is None or info.file_size > MAX_JSON:
            raise ValueError("not an Alloy backup")
        with z.open(info) as f:
            data = json.loads(f.read(MAX_JSON + 1).decode("utf-8"))
        if not isinstance(data, dict) or data.get("format") != 1 or not isinstance(data.get("settings"), dict):
            raise ValueError("not an Alloy backup")
        pic = next(("background." + e for e in PICTURES if "background." + e in names
                    and names["background." + e].file_size <= MAX_PICTURE), "")
        return data, pic


def found():
    docs = documents()
    where = [(os.path.join(docs, FOLDER), "Documents"), (os.path.join(docs, VERTEX_FOLDER), "Documents"), (docs, "Documents"), (os.path.join(HOME, "Downloads"), "Downloads"),
             (os.path.join(HOME, "Desktop"), "Desktop")]
    for d in sticks():
        where += [(os.path.join(d["path"], FOLDER), d["name"]), (os.path.join(d["path"], VERTEX_FOLDER), d["name"]), (d["path"], d["name"])]
    res = []
    for folder, label in where:
        try:
            names = os.listdir(folder)
        except OSError:
            continue
        for n in names:
            p = os.path.join(folder, n)
            if not n.endswith(EXT) or not os.path.isfile(p):
                continue
            try:
                data, _ = read_backup(p)
                made = int(data.get("made") or 0)
            except (TypeError,) + DAMAGED:
                continue
            v = data.get("version")
            res.append({"path": p, "name": n[:-len(EXT)], "where": label, "made": made,
                        "version": v if isinstance(v, str) and re.match(r"^[0-9.]{1,16}$", v) else ""})
    res.sort(key=lambda r: -r["made"])
    return res[:20]


# ---------------------------------------------------------------- restore
def text(v, limit=120):
    """A short piece of plain text, or ""."""
    return v if isinstance(v, str) and 0 < len(v) <= limit and v.isprintable() and not v.startswith("-") else ""


def dig(d, k, kind):
    v = d.get(k) if isinstance(d, dict) else None
    return v if isinstance(v, kind) else kind()


def restore(path, keep=True):
    try:
        data, pic = read_backup(path)
    except DAMAGED:
        fail("That file isn't an Alloy backup, or it's damaged. Nothing was changed.")
    s = data["settings"]
    try:
        undo = save(os.path.join(documents(), FOLDER), "Before restoring") if keep else ""
    except DAMAGED:
        fail("Couldn't keep a copy of the settings you have now, so nothing was changed. Is the drive full?")
    skipped = []

    def do(label, *cmd):
        code, _ = run(list(cmd), timeout=600 if "clips" in cmd else 90)
        if code != 0 and label and label not in skipped:
            skipped.append(label)

    # look
    look = dig(s, "look", dict)
    for k in LOOK:
        v = look.get(k)
        v = FROM_VERTEX.get((k, v), v) if isinstance(v, str) else v
        if isinstance(v, str) and WORD.match(v) and v != "status":
            do({"accent": "Accent colour", "corners": "Corner style", "taskbar": "Taskbar style", "icons": "Icons"}.get(k, "Theme & colours"), "facet-look", k, v)
    for k, v in list(dig(s, "bar", dict).items())[:20]:
        if isinstance(k, str) and isinstance(v, str) and re.match(r"^[a-z]+$", k) and WORD.match(v):
            do("Taskbar choices", "facet-look", "bar", k, v)
    for k, v in list(dig(s, "snap", dict).items())[:10]:
        if isinstance(k, str) and isinstance(v, str) and re.match(r"^[a-z]+$", k) and WORD.match(v):
            do("Window snapping", "facet-look", "snap", k, v)
    if s.get("autohide") in ("on", "off"):
        do("Auto-hide taskbar", "facet-taskbar", "autohide", s["autohide"])
    if text(s.get("pins"), 12000):
        do("Pinned apps", "facet-settings", "set", "pins", s["pins"])
    # background: your own picture is kept again even if another one is showing
    bg = s.get("background")
    if bg in OLD_WALLS:
        bg = "alloy"
    if pic:
        with tempfile.TemporaryDirectory() as t:
            target = os.path.join(t, pic)
            try:
                with zipfile.ZipFile(path) as z, z.open(pic) as f, open(target, "wb") as o:
                    left = MAX_PICTURE
                    while True:
                        part = f.read(min(1 << 20, left + 1))
                        if not part:
                            break
                        left -= len(part)
                        if left < 0:
                            raise ValueError("too big")
                        o.write(part)
                do("Your background picture", "facet-wallpaper", "picture", target)
            except DAMAGED:
                skipped.append("Your background picture")
    if isinstance(bg, str) and WORD.match(bg) and bg not in ("own", "status", "current", "list", "picture"):
        do("Background", "facet-wallpaper", bg)
    for key, name in (("spots", "desktop-spots.json"), ("strip", "desktop-strip.json")):
        spots = clean_spots(s.get(key))
        if not spots:
            continue
        os.makedirs(STATE, exist_ok=True)
        p = os.path.join(STATE, name)
        with open(p + ".tmp", "w", encoding="utf-8") as f:
            json.dump(spots, f)
        os.replace(p + ".tmp", p)

    # equalizer (6.1) and Corsair (6.2): eq.py and gear.py keep only what they know
    for key, tool, name in (("equalizer", "eq.py", "Equalizer"), ("corsair", "gear.py", "Corsair"), ("tablet", "tablet.py", "Touch and tablet")):
        if isinstance(s.get(key), dict) and s[key]:
            try:
                if subprocess.run([os.path.join(LIB, tool), "import"], input=json.dumps(s[key]), text=True, capture_output=True, timeout=20).returncode:
                    skipped.append(name)
            except (OSError, subprocess.TimeoutExpired):
                skipped.append(name)

    # switches
    sw = dig(s, "switches", dict)
    now = ask("facet-settings", "get") or {}
    for k in SWITCHES:
        v = sw.get(k)
        if isinstance(v, str) and WORD.match(v) and v != str(now.get(k)):
            do({"clips": "Clips", "cliplen": "Clips", "overlay": "FPS overlay"}.get(k, "Some switches"), "facet-settings", "set", k, v)

    # keyboard, mouse, accessibility, clock
    kb = dig(s, "keyboard", dict)
    if text(kb.get("layout"), 40):
        do("Keyboard layout", "facet-system", "keyboard", "layout", kb["layout"])
    if type(kb.get("delay")) is int and type(kb.get("rate")) is int:
        do("Keyboard", "facet-system", "keyboard", "repeat", str(kb["delay"]), str(kb["rate"]))
    if isinstance(kb.get("numlock"), bool):
        do("Keyboard", "facet-system", "keyboard", "numlock", "on" if kb["numlock"] else "off")
    m = dig(s, "mouse", dict)
    for k in ("speed", "scroll"):
        if type(m.get(k)) is int:
            do("Mouse", "facet-system", "mouse", k, str(m[k]))
    if isinstance(m.get("left"), bool):
        do("Mouse", "facet-system", "mouse", "buttons", "left" if m["left"] else "right")
    ac = dig(s, "access", dict)
    if text(ac.get("text"), 12):
        do("Text size", "facet-system", "access", "text", ac["text"])
    if type(ac.get("cursor")) is int:
        do("Pointer size", "facet-system", "access", "cursor", str(ac["cursor"]))
    if isinstance(s.get("clock24"), bool):
        do("Clock", "facet-system", "time", "clock24", "on" if s["clock24"] else "off")

    # notifications: muted apps as they were
    if isinstance(s.get("muted"), list):
        want = [text(a, 80) for a in s["muted"][:200] if text(a, 80)]
        have = [a["name"] for a in (ask("facet-system", "notify") or {}).get("apps", []) if not a.get("on")]
        for a in want:
            if a not in have:
                do("Notifications", "facet-system", "notify", a, "off")
        for a in have:
            if a not in want:
                do("Notifications", "facet-system", "notify", a, "on")

    # apps: only ones that are installed (facet-system knows; nothing from the file runs)
    kinds = {a["kind"]: a for a in ask("facet-system", "apps") or []}
    for kind, app in dig(s, "apps", dict).items():
        if kind not in kinds or not text(app) or kinds[kind].get("current") == app:
            continue
        if app in [c["id"] for c in kinds[kind].get("choices", [])]:
            do(kinds[kind]["label"], "facet-system", "apps", "set", kind, app)
        else:
            skipped.append("%s: %s isn't installed" % (kinds[kind]["label"], app[:-8] if app.endswith(".desktop") else app))
    st = ask("facet-system", "startup") or {}
    known = {a["id"]: a.get("on", False) for a in st.get("apps", []) + st.get("more", [])}
    for a in dig(s, "startup", list)[:100]:
        i, name = (text(a.get("id")), text(a.get("name"))) if isinstance(a, dict) else ("", "")
        if not i or known.get(i):
            continue
        if i in known:
            do(name or i, "facet-system", "startup", i, "on")
        else:
            skipped.append("%s isn't installed, so it won't open at sign-in" % (name or i))

    # weather
    w = dig(s, "weather", dict)
    lat, lon = w.get("lat"), w.get("lon")
    if text(w.get("place")) and all(type(x) in (int, float) for x in (lat, lon)) and abs(lat) <= 90 and abs(lon) <= 180:
        do("Weather town", "facet-weather", "set", "place", w["place"], text(w.get("region")), text(w.get("country")), str(lat), str(lon))
    if w.get("unit") in ("c", "f"):
        do("Weather", "facet-weather", "set", "unit", w["unit"])
    if isinstance(w.get("enabled"), bool):
        do("Weather", "facet-weather", "set", "enabled", "on" if w["enabled"] else "off")

    code, corners = run(["facet-look", "corners", "status"])
    code, hide = run(["facet-taskbar", "autohide", "status"])
    motion = (ask("facet-settings", "get") or {}).get("motion", "full")
    return {"ok": True, "skipped": skipped, "undo": os.path.basename(undo)[:-len(EXT)],
            "now": {"corners": corners, "motion": motion, "autohide": hide == "on"}}


def main(argv):
    if argv == ["places"]:
        return out(places())
    if argv == ["list"]:
        return out(found())
    if argv[:1] == ["save"] and len(argv) <= 2:
        ok = [p["id"] for p in places()]
        folder = argv[1] if len(argv) == 2 else ok[0]
        if folder not in ok:
            fail("That drive isn't there any more.")
        try:
            p = save(folder)
        except DAMAGED:
            fail("Couldn't save it there. Is the drive full?")
        return out({"ok": True, "path": p, "name": os.path.basename(p)[:-len(EXT)]})
    if argv[:1] == ["restore"] and len(argv) == 2:
        return out(restore(argv[1]))
    if argv in (["snapshot"], ["undo-list"]) or argv[:1] == ["undo"] and len(argv) == 2:
        os.makedirs(UNDO, mode=0o700, exist_ok=True)
        with open(os.path.join(UNDO, ".lock"), "w") as lock:       # one at a time
            fcntl.flock(lock, fcntl.LOCK_EX)
            try:
                return out(snapshot() if argv == ["snapshot"] else undo_list() if argv == ["undo-list"] else undo(argv[1]))
            except DAMAGED:
                fail("That didn't work. Is the drive full?")
    print(__doc__.strip(), file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
