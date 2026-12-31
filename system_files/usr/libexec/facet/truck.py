#!/usr/bin/python3 -I
"""truck.py — the logbook for American Truck Simulator and Euro Truck Simulator 2 (3.1).

  truck.py book     what the Logbook window shows, as JSON (also collects new deliveries)
  truck.py on       put the add-on in the games' folders
  truck.py off      take it out again (your trips stay)

The add-on (build_files/alloy-truck/logbook.cpp) is a small file in the game's own plugins
folder, made with the game maker's official kit. It writes one line for every delivery to
~/.local/share/alloy/truck/trips.jsonl. Under Proton it writes next to itself instead, and
"book" collects those lines. This program only ever writes its own two file names in a game's
folder, and never starts Steam or touches the network.
"""
import importlib.util
import json
import os
import sys
import time
from datetime import datetime, timedelta
from importlib.machinery import SourceFileLoader

SHIPPED = os.environ.get("ALLOY_TRUCK_DIR") or "/usr/lib64/alloy-truck"
STEAM = os.environ.get("ALLOY_STEAM_RECENT") or "/usr/bin/facet-steam-recent"
# Steam id -> (the game's name for itself in the kit, its name, money, miles?)
GAMES = {"270880": ("ats", "American Truck Simulator", "$", True), "227300": ("eut2", "Euro Truck Simulator 2", "€", False)}
KINDS = (("linux_x64", "alloy-logbook.so"), ("win_x64", "alloy-logbook.dll"))
LEFT = "alloy-trips.jsonl"          # what the Windows one writes, next to itself
MOST = 8 * 1024 * 1024


def home():
    return os.path.expanduser("~")


def trips_file():
    return os.path.join(home(), ".local/share/alloy/truck/trips.jsonl")


def steam():
    loader = SourceFileLoader("steam_recent", STEAM)
    m = importlib.util.module_from_spec(importlib.util.spec_from_loader("steam_recent", loader))
    sys.dont_write_bytecode = True
    loader.exec_module(m)
    return m


def folders():
    """[(Steam id, a plugins folder, our file's name)] for every truck game that's installed."""
    try:
        s = steam()
        libs = s.libraries(s.steam_roots(home()))
    except Exception:       # no Steam, or files we can't read: no games
        return []
    out = []
    for lib in libs:
        for appid in GAMES:
            state = s.get(s.read_vdf(os.path.join(lib, "steamapps", "appmanifest_%s.acf" % appid)), "AppState")
            name = s.get(state, "installdir") if isinstance(state, dict) else None
            if not isinstance(name, str) or not name or "/" in name or name in (".", ".."):
                continue
            for kind, ours in KINDS:
                if os.path.isdir(os.path.join(lib, "steamapps/common", name, "bin", kind)):
                    out.append((appid, os.path.join(lib, "steamapps/common", name, "bin", kind, "plugins"), ours))
    return out


def read(path):
    try:
        if os.path.getsize(path) > MOST:
            return b""
        with open(path, "rb") as f:
            return f.read()
    except OSError:
        return b""


def put(plugins, name):
    """Our file into a game's plugins folder, whole or not at all."""
    data = read(os.path.join(SHIPPED, name))
    if not data:
        return False
    at = os.path.join(plugins, name)
    if read(at) == data:
        return True
    tmp = at + ".new"
    try:
        os.makedirs(plugins, exist_ok=True)
        with open(tmp, "wb") as f:
            f.write(data)
        os.chmod(tmp, 0o755)
        os.replace(tmp, at)     # (a game that has the old one open keeps it until it quits)
        return True
    except OSError:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        return False


def line_ok(line):
    try:
        d = json.loads(line)
    except ValueError:
        return None
    if not isinstance(d, dict) or not isinstance(d.get("when"), int) or not isinstance(d.get("to"), str):
        return None
    return d


def gather(places):
    """Deliveries the Windows add-on left next to itself go into the one book, once."""
    have = None
    for _, plugins, name in places:
        if not name.endswith(".dll"):
            continue
        for line in read(os.path.join(plugins, LEFT)).split(b"\n"):
            line = line.strip()
            if not line or line_ok(line) is None:
                continue
            if have is None:
                have = {x.strip() for x in read(trips_file()).split(b"\n")}
            if line in have:
                continue
            os.makedirs(os.path.dirname(trips_file()), exist_ok=True)
            with open(trips_file(), "ab") as f:
                f.write(line + b"\n")
            have.add(line)


def trips():
    out = []
    for n, line in enumerate(read(trips_file()).split(b"\n")):
        d = line_ok(line) if line.strip() else None
        if d is None:
            continue

        def num(k):
            v = d.get(k)
            return v if isinstance(v, (int, float)) and not isinstance(v, bool) and v >= 0 else 0

        def word(k):
            return str(d.get(k) or "")[:100]

        g = next((v for v in GAMES.values() if v[0] == d.get("game")), GAMES["270880"])
        miles = g[3]
        driven, burned = num("drivenM") / 1000, num("burnedMl") / 1000
        # a fuel figure only for a drive long enough to mean something
        fuel = None
        if driven >= 8 and burned >= 1:
            fuel = round((driven * 0.621371) / (burned * 0.264172), 1) if miles else round(100 * burned / driven, 1)
        out.append({"id": n, "game": g[0], "when": d["when"], "from": word("from"), "to": word("to"), "fromCompany": word("fromCompany"), "toCompany": word("toCompany"),
                    "cargo": word("cargo"), "weight": round(num("kg") * 2.20462 / 100) * 100 if miles else round(num("kg") / 1000, 1),
                    "pay": num("pay"), "xp": num("xp"), "damage": num("damage") / 10,
                    "far": round(num("km") * 0.621371) if miles else round(num("km")), "minutes": num("minutes"), "fuel": fuel,
                    "miles": miles, "money": g[2]})
    out.sort(key=lambda t: (t["when"], t["id"]), reverse=True)
    return out


def book(now=None):
    places = folders()
    on = bool(places) and all(os.path.isfile(os.path.join(p, n)) for _, p, n in places)
    some = any(os.path.isfile(os.path.join(p, n)) for _, p, n in places)
    if some:
        for _, p, n in places:          # after an Alloy update: the new add-on (only where there was one)
            if os.path.isfile(os.path.join(p, n)):
                put(p, n)
    try:
        gather(places)
    except OSError:
        pass
    all_ = trips()
    day = datetime.fromtimestamp(now or time.time()).replace(hour=0, minute=0, second=0, microsecond=0)
    monday = (day - timedelta(days=day.weekday())).timestamp()
    weeks = {}
    for t in all_:
        if t["when"] < monday:
            continue
        w = weeks.setdefault(t["game"], {"far": 0, "trips": 0, "pay": 0, "best": None})
        w["far"] += t["far"]
        w["trips"] += 1
        w["pay"] += t["pay"]
        if t["fuel"] is not None:
            better = w["best"] is None or (t["fuel"] > w["best"][0] if t["miles"] else t["fuel"] < w["best"][0])
            if better:
                w["best"] = [t["fuel"], t["id"]]
    ids = sorted({a for a, _, _ in places}, key=lambda a: a != "270880")
    return {"games": [{"appid": a, "game": GAMES[a][0], "name": GAMES[a][1]} for a in ids], "on": on, "trips": all_[:400], "count": len(all_), "week": weeks}


def main(argv):
    if argv == ["book"]:
        print(json.dumps(book(), separators=(",", ":")))
        return 0
    if argv == ["on"]:
        places = folders()
        if not places:
            print("No truck game is installed.", file=sys.stderr)
            return 1
        ok = [put(p, n) for _, p, n in places]
        if not all(ok):
            print("Couldn't write to the game's folder.", file=sys.stderr)
            return 1
        return 0
    if argv == ["off"]:
        bad = 0
        places = folders()
        try:
            gather(places)
        except OSError:
            print("Couldn't save the last trips, so nothing was removed.", file=sys.stderr)
            return 1
        for _, p, n in places:
            for f in (n,) + ((LEFT,) if n.endswith(".dll") else ()):
                try:
                    os.unlink(os.path.join(p, f))
                except FileNotFoundError:
                    pass
                except OSError:
                    bad = 1
        if bad:
            print("Couldn't remove it from the game's folder.", file=sys.stderr)
        return bad
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
