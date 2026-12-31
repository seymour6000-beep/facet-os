#!/usr/bin/python3 -I
"""company.py — your Software Inc. company on Alloy (3.3).

  company.py book     what the page shows, as JSON (also collects what the game has written)
  company.py on       put Alloy's add-on in the game's folder
  company.py off      take it out again (what's collected stays)

The add-on (/usr/share/alloy/softwareinc) is a small code mod the game compiles itself. It may
not write files, so it writes a line about your company to the game's own log each month, and
"book" reads it there. You switch it on inside the game, under Options, Mods. This program only
ever writes its own folder in the game's DLLMods.
"""
import glob
import importlib.util
import json
import os
import re
import sys
from importlib.machinery import SourceFileLoader

APP = "362620"
SHIPPED = os.environ.get("ALLOY_COMPANY_DIR") or "/usr/share/alloy/softwareinc/AlloyCompany"
STEAM = os.environ.get("ALLOY_STEAM_RECENT") or "/usr/bin/facet-steam-recent"
FILES = ("AlloyCompany.cs", "meta.tyd")
MARK = "ALLOY-COMPANY "
MOST = 64 * 1024 * 1024


def home():
    return os.path.expanduser("~")


def book_file():
    return os.path.join(home(), ".local/share/alloy/softwareinc/company.json")


def libraries():
    try:
        sys.dont_write_bytecode = True
        loader = SourceFileLoader("steam_recent", STEAM)
        s = importlib.util.module_from_spec(importlib.util.spec_from_loader("steam_recent", loader))
        loader.exec_module(s)
        return s, s.libraries(s.steam_roots(home()))
    except Exception:       # no Steam, or files we can't read: no game
        return None, []


def places():
    """(the game's folder or None, its logs, the older one first)"""
    s, libs = libraries()
    game, logs = None, glob.glob(os.path.join(glob.escape(home()), ".config/unity3d/*/Software Inc*/Player*.log"))
    for lib in libs:
        state = s.get(s.read_vdf(os.path.join(lib, "steamapps", "appmanifest_%s.acf" % APP)), "AppState")
        name = s.get(state, "installdir") if isinstance(state, dict) else None
        if isinstance(name, str) and name and "/" not in name and name not in (".", "..") and os.path.isdir(os.path.join(lib, "steamapps/common", name)):
            game = game or os.path.join(lib, "steamapps/common", name)
        logs += glob.glob(os.path.join(glob.escape(lib), "steamapps/compatdata", APP, "pfx/drive_c/users/*/AppData/LocalLow/*/Software Inc*/Player*.log"))
    logs = [p for p in logs if os.path.isfile(p)]
    return game, sorted(logs, key=lambda p: (os.path.getmtime(p), "prev" not in p))


def read(path):
    try:
        with open(path, "rb") as f:
            return f.read(1 << 20)
    except OSError:
        return b""


def folder(game):
    return os.path.join(game, "DLLMods", "AlloyCompany")


def is_on(game):
    return game is not None and os.path.isfile(os.path.join(folder(game), FILES[0]))


def put(game):
    for n in FILES:
        data = read(os.path.join(SHIPPED, n))
        if not data:
            return False
        at = os.path.join(folder(game), n)
        if read(at) == data:
            continue
        try:
            os.makedirs(folder(game), exist_ok=True)
            with open(at + ".new", "wb") as f:
                f.write(data)
            os.replace(at + ".new", at)
        except OSError:
            return False
    return True


def word(v):
    return re.sub(r"[\x00-\x1f]", " ", str(v or "")).strip()[:80]


def num(v):
    return v if isinstance(v, (int, float)) and not isinstance(v, bool) and abs(v) < 1e15 else 0


def line_ok(text):
    try:
        d = json.loads(text)
    except ValueError:
        return None
    if not isinstance(d, dict) or not word(d.get("name")) or not isinstance(d.get("money"), (int, float)):
        return None
    return {"name": word(d["name"]), "money": num(d["money"]), "year": int(num(d.get("year"))), "month": int(num(d.get("month"))), "people": int(num(d.get("people"))), "teams": int(num(d.get("teams"))),
            "making": [word(x) for x in d.get("making") or [] if word(x)][:6] if isinstance(d.get("making"), list) else [],
            "products": [{"name": word(p.get("name")), "users": int(num(p.get("users"))), "price": num(p.get("price")) / 100, "out": int(num(p.get("out")))} for p in d.get("products") or [] if isinstance(p, dict)][:40] if isinstance(d.get("products"), list) else []}


def told(path):
    """(every company line in a log, did the add-on give up)"""
    out, stopped = [], False
    try:
        if os.path.getsize(path) > MOST:
            return [], False
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                if line.startswith(MARK):
                    d = line_ok(line[len(MARK):])
                    if d:
                        out.append(d)
                elif line.startswith("ALLOY-COMPANY-STOPPED"):
                    stopped = True
    except OSError:
        pass
    return out, stopped


def load():
    try:
        with open(book_file(), encoding="utf-8") as f:
            d = json.load(f)
        if isinstance(d, dict) and isinstance(d.get("companies"), dict):
            return d
    except (OSError, ValueError):
        pass
    return {"companies": {}, "latest": ""}


def gather(logs):
    b, stopped = load(), False
    before = json.dumps(b, sort_keys=True)
    for p in logs:
        lines, stopped = told(p)
        for d in lines:
            c = b["companies"].setdefault(d["name"], {"months": [], "last": None})
            at = d["year"] * 12 + d["month"]
            # an older save was opened: what came after it hasn't happened
            c["months"] = [m for m in c["months"] if m[0] < at] + [[at, d["money"]]]
            c["months"] = c["months"][-60:]
            c["last"] = d
            b["latest"] = d["name"]
    if json.dumps(b, sort_keys=True) != before:
        os.makedirs(os.path.dirname(book_file()), exist_ok=True)
        with open(book_file() + ".new", "w", encoding="utf-8") as f:
            json.dump(b, f)
        os.replace(book_file() + ".new", book_file())
    return b, stopped


def book():
    game, logs = places()
    if is_on(game):
        put(game)                       # after an Alloy update: the new one
    b, stopped = gather(logs)
    c = b["companies"].get(b.get("latest"))
    out = {"installed": game is not None, "on": is_on(game), "stopped": stopped, "company": None}
    if c and c.get("last"):
        months = c["months"][-12:]
        d = dict(c["last"])
        d["products"] = sorted(d["products"], key=lambda p: -p["users"])[:12]
        out["company"] = dict(d, months=[m[1] for m in months], up=months[-1][1] - months[-2][1] if len(months) > 1 else None)
    return out


def main(argv):
    if argv == ["book"]:
        print(json.dumps(book(), separators=(",", ":")))
        return 0
    if argv in (["on"], ["off"]):
        game = places()[0]
        if game is None:
            print("Software Inc. isn't installed on this PC.", file=sys.stderr)
            return 1
        if argv == ["on"]:
            if put(game):
                return 0
            print("Couldn't write to the game's folder.", file=sys.stderr)
            return 1
        gather(places()[1])
        try:
            for n in FILES:
                if os.path.exists(os.path.join(folder(game), n)):
                    os.unlink(os.path.join(folder(game), n))
            if os.path.isdir(folder(game)) and not os.listdir(folder(game)):
                os.rmdir(folder(game))
        except OSError:
            print("Couldn't remove it from the game's folder.", file=sys.stderr)
            return 1
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
