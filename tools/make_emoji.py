#!/usr/bin/env python3
"""Makes system_files/usr/share/vertex/emoji.json, the list behind the emoji picker (4.2).

  npm i --ignore-scripts unicode-emoji-json emojilib     (both MIT)
  python3 tools/make_emoji.py path/to/node_modules

Emoji newer than Unicode's 15.1 set are left out: fonts and apps may not have them yet.
"""
import json
import os
import re
import sys

mods = sys.argv[1]
groups = json.load(open(os.path.join(mods, "unicode-emoji-json/data-by-group.json"), encoding="utf-8"))
words = json.load(open(os.path.join(mods, "emojilib/dist/emoji-en-US.json"), encoding="utf-8"))
NAMES = {"Smileys & Emotion": ("Smileys", "😀"), "People & Body": ("People", "👋"), "Animals & Nature": ("Nature", "🐻"),
         "Food & Drink": ("Food", "🍔"), "Travel & Places": ("Travel", "🚚"), "Activities": ("Activities", "🎮"),
         "Objects": ("Objects", "💡"), "Symbols": ("Symbols", "❤️"), "Flags": ("Flags", "🇨🇦")}
out = []
for g in groups:
    label, icon = NAMES[g["name"]]
    items = []
    for e in g["emojis"]:
        if float(e["emoji_version"]) > 15.1:
            continue
        have = set(re.findall(r"[a-z0-9]+", e["name"].lower()))
        extra = []
        for w in words.get(e["emoji"], []):
            w = w.replace("_", " ").lower()
            if w not in extra and not set(re.findall(r"[a-z0-9]+", w)) <= have or re.fullmatch(r"[^a-z0-9 ]+.?", w):
                extra.append(w)
        items.append([e["emoji"], e["name"], " ".join(extra)])
    out.append({"name": label, "icon": icon, "items": items})
path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../system_files/usr/share/vertex/emoji.json")
with open(path, "w", encoding="utf-8") as f:
    json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
    f.write("\n")
print(sum(len(g["items"]) for g in out), "emoji,", os.path.getsize(path), "bytes")
