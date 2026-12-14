#!/usr/bin/python3 -I
"""Build /usr/share/facet/anticheat.json for the "Needs Windows" check (1.4.0).

Usage: make-anticheat-list.py GAMES_JSON|- FALLBACK_JSON OUT_JSON

GAMES_JSON is AreWeAntiCheatYet's games.json (downloaded by CI at image build time,
so the list refreshes with every daily build). Games marked Denied or Broken there
are the ones whose anti-cheat doesn't work on Linux. FALLBACK_JSON (in the repo) is
always merged in, and used alone when the download is missing or looks wrong.
"""
import json
import re
import sys

BLOCKED = {"denied", "broken"}


def from_awacy(data):
    out = []
    if not isinstance(data, list):
        return out
    for g in data:
        if not isinstance(g, dict):
            continue
        if str(g.get("status", "")).strip().lower() not in BLOCKED:
            continue
        name = str(g.get("name", "")).strip()
        if not name or len(name) > 120:
            continue
        ids = g.get("storeIds") or {}
        steam = str(ids.get("steam", "")).strip() if isinstance(ids, dict) else ""
        steam = steam if re.fullmatch(r"\d{1,10}", steam) else ""
        out.append({"name": name, "steam": steam, "exe": [], "status": str(g.get("status")).strip()})
    return out


def main(argv):
    if len(argv) != 4:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    with open(argv[2], encoding="utf-8") as f:
        fallback = json.load(f)["games"]
    fetched = []
    if argv[1] != "-":
        try:
            with open(argv[1], encoding="utf-8") as f:
                fetched = from_awacy(json.load(f))
        except (OSError, ValueError) as e:
            print(f"anticheat: couldn't read the downloaded list ({e}); using the built-in one", file=sys.stderr)
    if 0 < len(fetched) < 20:
        print(f"anticheat: downloaded list has only {len(fetched)} blocked games, ignoring it", file=sys.stderr)
        fetched = []
    games, seen = [], set()
    for g in fallback + fetched:
        key = g["steam"] or g["name"].lower()
        if key in seen:
            continue
        seen.add(key)
        games.append({"name": g["name"], "steam": g.get("steam", ""), "exe": g.get("exe", []),
                      "status": g.get("status", "Denied")})
    games.sort(key=lambda g: g["name"].lower())
    with open(argv[3], "w", encoding="utf-8") as f:
        json.dump({"source": "AreWeAntiCheatYet + Facet" if fetched else "Facet built-in list",
                   "games": games}, f, indent=0)
    print(f"anticheat: {len(games)} games need Windows ({len(fetched)} from AreWeAntiCheatYet)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
