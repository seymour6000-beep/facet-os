#!/usr/bin/python3 -I
"""Alloy 3.4.0: clipboard history (Super+V).

    clipboard.py store text|image   (run by wl-paste --watch) save what was copied
    clipboard.py list               JSON list for the panel, newest first
    clipboard.py copy ID            put that item back on the clipboard
    clipboard.py delete ID | clear  forget one / everything

Keeps the last 25 things you copied (text and pictures) in
~/.local/state/facet/clipboard, only on this PC, only for you. Passwords copied
from a password manager (marked "sensitive") are never kept.
"""
import fcntl
import hashlib
import json
import os
import subprocess
import sys
import time

KEEP = 25
MAX_TEXT = 200_000          # characters kept per text item
MAX_IMAGE = 15_000_000      # bytes kept per picture
DIR = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "facet", "clipboard")
INDEX = os.path.join(DIR, "index.json")


def load():
    try:
        with open(INDEX) as f:
            d = json.load(f)
        return d if isinstance(d, list) else []
    except (OSError, ValueError):
        return []


def save(items):
    os.makedirs(DIR, mode=0o700, exist_ok=True)
    with open(INDEX + ".tmp", "w") as f:
        json.dump(items, f)
    os.replace(INDEX + ".tmp", INDEX)


def lock():
    """One change at a time: the text and picture watchers run side by side."""
    os.makedirs(DIR, mode=0o700, exist_ok=True)
    f = open(os.path.join(DIR, ".lock"), "w")
    fcntl.flock(f, fcntl.LOCK_EX)
    return f


def path_for(item):
    return os.path.join(DIR, item["id"] + (".png" if item["kind"] == "image" else ".txt"))


def emoji_pasting():
    """4.2: the emoji picker borrows the clipboard for a moment; that isn't something you copied."""
    try:
        return -1 < time.time() - os.stat(os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "/tmp", "facet", "emoji-pasting")).st_mtime < 1.5
    except OSError:
        return False


def secret():
    """Marked by a password manager. wl-paste's own CLIPBOARD_STATE only says so in newer versions."""
    try:
        p = subprocess.run(["wl-paste", "--list-types"], capture_output=True, text=True, errors="replace", timeout=2)
        return "x-kde-passwordManagerHint" in p.stdout.split()
    except (OSError, subprocess.SubprocessError):
        return False


def store(kind, data, now=None):
    if emoji_pasting():
        return None
    if os.environ.get("CLIPBOARD_STATE") in ("sensitive", "clear", "nil"):
        return None
    if not data or not data.strip():
        return None
    if kind == "text":
        try:
            text = data.decode("utf-8")
        except UnicodeDecodeError:
            return None
        text = text[:MAX_TEXT]
        data = text.encode("utf-8")
        preview = " ".join(text.split())[:160]
    elif kind == "image":
        if len(data) > MAX_IMAGE:
            return None
        preview = "Picture"
    else:
        return None
    digest = hashlib.sha256(data).hexdigest()[:20]
    items = [i for i in load() if i.get("id") != digest]       # copied again: move to the top
    item = {"id": digest, "kind": kind, "preview": preview, "time": int((now or time.time()) * 1000)}
    os.makedirs(DIR, mode=0o700, exist_ok=True)
    with open(path_for(item), "wb") as f:
        f.write(data)
    items.insert(0, item)
    for old in items[KEEP:]:
        try:
            os.remove(path_for(old))
        except OSError:
            pass
    items = items[:KEEP]
    save(items)
    return item


def find(item_id):
    for i in load():
        if i.get("id") == item_id:
            return i
    return None


def main(argv):
    if argv[:1] == ["store"] and len(argv) == 2:
        data = sys.stdin.buffer.read()
        if secret():
            return 0
        with lock():
            store(argv[1], data)
        return 0
    if argv == ["list"]:
        out = []
        for i in load():
            j = dict(i)
            if i["kind"] == "image":
                j["file"] = path_for(i)
            out.append(j)
        print(json.dumps(out))
        return 0
    if argv[:1] == ["copy"] and len(argv) == 2:
        i = find(argv[1])
        if not i:
            return 1
        with open(path_for(i), "rb") as f:
            data = f.read()
        # say it's text: left to guess, wl-copy offers code or JSON as that kind of file only.
        # It stays behind to hand the text out, so it gets no pipe of ours to hold on to.
        cmd = ["wl-copy", "--type", "image/png" if i["kind"] == "image" else "text/plain"]
        return subprocess.run(cmd, input=data, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode
    if argv[:1] == ["delete"] and len(argv) == 2:
        with lock():
            items = load()
            for i in items:
                if i.get("id") == argv[1]:
                    try:
                        os.remove(path_for(i))
                    except OSError:
                        pass
            save([i for i in items if i.get("id") != argv[1]])
        return 0
    if argv == ["clear"]:
        with lock():
            for i in load():
                try:
                    os.remove(path_for(i))
                except OSError:
                    pass
            save([])
        return 0
    print(__doc__.strip(), file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
