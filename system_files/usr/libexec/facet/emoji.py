#!/usr/bin/python3 -I
"""Vertex 4.2: the emoji picker's (Super+.) helper.

  emoji.py recent            JSON list of the ones you used last, newest first
  emoji.py type EMOJI        put it where you were typing

Typing is done by pasting: every app takes a paste, while many (Steam, Discord) drop
emoji sent as key presses. What you had copied is put back afterwards, and the emoji
stays out of the clipboard history (clipboard.py looks for the note left here).
"""
import json
import os
import subprocess
import sys
import time

STATE = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "facet")
RECENT = os.path.join(STATE, "emoji-recent.json")
RUN = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "/tmp", "facet")
NOTE = os.path.join(RUN, "emoji-pasting")
DATA = os.environ.get("FACET_EMOJI", "/usr/share/vertex/emoji.json")
KEEP = 24
MAX_KEEP = 15_000_000           # bytes of what you had copied
# In a terminal Ctrl+V means something else; there it's Ctrl+Shift+V.
TERMINALS = {"org.gnome.ptyxis", "org.gnome.ptyxis.devel", "org.kde.konsole", "org.kde.yakuake", "kitty", "alacritty", "foot",
             "org.wezfurlong.wezterm", "com.mitchellh.ghostty", "xterm", "org.gnome.terminal", "org.gnome.console", "com.raggesilver.blackbox"}


def known():
    try:
        with open(DATA, encoding="utf-8") as f:
            return {i[0] for g in json.load(f) for i in g["items"]}
    except (OSError, ValueError, KeyError, IndexError, TypeError):
        return set()


def recent():
    try:
        with open(RECENT, encoding="utf-8") as f:
            d = json.load(f)
        return [e for e in d if isinstance(e, str)][:KEEP] if isinstance(d, list) else []
    except (OSError, ValueError):
        return []


def remember(e):
    os.makedirs(STATE, exist_ok=True)
    with open(RECENT + ".tmp", "w", encoding="utf-8") as f:
        json.dump(([e] + [x for x in recent() if x != e])[:KEEP], f, ensure_ascii=False)
    os.replace(RECENT + ".tmp", RECENT)


def run(cmd, data=None):
    try:
        return subprocess.run(cmd, input=data, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        return subprocess.CompletedProcess(cmd, 1, b"")


def copy(data, kind=None):
    # wl-copy stays behind to hand the text out, holding on to any pipe it's given
    try:
        return subprocess.run(["wl-copy"] + (["--type", kind] if kind else []), input=data, stdout=subprocess.DEVNULL,
                              stderr=subprocess.DEVNULL, timeout=5).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def copied():
    """What's on the clipboard now, as (type, data); None if it can't be put back as it was."""
    types = run(["wl-paste", "--list-types"]).stdout.decode("utf-8", "replace").split("\n")
    if "x-kde-passwordManagerHint" in types:
        return None                 # a password: not touched any more than needed
    for want, kind in (("image/png", "image/png"), ("text/uri-list", "text/uri-list"),
                       ("text/plain;charset=utf-8", None), ("text/plain", None), ("UTF8_STRING", None)):
        if want in types:
            r = run(["wl-paste", "--no-newline", "--type", want])
            return (kind, r.stdout) if r.returncode == 0 and 0 < len(r.stdout) <= MAX_KEEP else None
    return None


def in_terminal():
    r = run(["niri", "msg", "--json", "focused-window"])
    try:
        return str((json.loads(r.stdout) or {}).get("app_id", "")).lower() in TERMINALS
    except (ValueError, AttributeError):
        return False


def note():
    os.makedirs(RUN, mode=0o700, exist_ok=True)
    with open(NOTE, "w"):
        pass


def put(e):
    before = copied()
    note()
    if not copy(e.encode("utf-8")):
        return 1
    time.sleep(0.2)                 # the picker is gone and your window has the keyboard again
    keys = ["-M", "ctrl", "-M", "shift", "v", "-m", "shift", "-m", "ctrl"] if in_terminal() else ["-M", "ctrl", "v", "-m", "ctrl"]
    r = run(["wtype"] + keys)
    if r.returncode == 0 and before:
        time.sleep(0.5)             # slow apps read the clipboard a moment after the key
        note()
        copy(before[1], before[0])
    return r.returncode


def main(argv):
    if argv == ["recent"]:
        print(json.dumps(recent(), ensure_ascii=False))
        return 0
    if len(argv) == 2 and argv[0] == "type":
        if argv[1] not in known():
            return 2
        remember(argv[1])
        return put(argv[1])
    print(__doc__.strip(), file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
