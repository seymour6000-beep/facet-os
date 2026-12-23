#!/usr/bin/python3 -I
"""Vertex 3.0.1 (Niri): what's on your desktop, for the shell's desktop icons.

    desktop-items.py            JSON list of the files and shortcuts in ~/Desktop
    desktop-items.py trash PATH move one desktop item to the Trash
    desktop-items.py newfolder  make "New folder" (or "New folder 2"...) on the desktop

Each item: {"path", "name", "icon", "dir"}. Shortcuts (.desktop files) show
their own name and icon; folders show the folder icon; other files the icon
for their kind (picture, document, video...). Hidden files are left out.
On KDE, Plasma's desktop showed these; on Niri the shell does.
"""
import configparser
import json
import mimetypes
import os
import subprocess
import sys

DESK = os.path.join(os.path.expanduser("~"), "Desktop")


def desktop_folder():
    try:
        out = subprocess.run(["xdg-user-dir", "DESKTOP"], capture_output=True, text=True, timeout=3).stdout.strip()
        if out and os.path.isdir(out):
            return out
    except (OSError, subprocess.TimeoutExpired):
        pass
    return DESK


def shortcut(path):
    cp = configparser.ConfigParser(interpolation=None, strict=False)
    try:
        cp.read(path, encoding="utf-8")
        e = cp["Desktop Entry"]
    except (configparser.Error, KeyError, OSError, UnicodeDecodeError):
        return None
    name = e.get("Name") or os.path.basename(path)[:-8]
    return {"name": name, "icon": e.get("Icon") or "application-x-executable"}


def icon_for(path):
    t, _ = mimetypes.guess_type(path)
    if not t:
        return "text-x-generic"
    if t == "application/pdf":
        return "application-pdf"
    major = t.split("/")[0]
    if major in ("image", "video", "audio", "text"):
        return major + "-x-generic"
    if any(k in t for k in ("zip", "compressed", "tar", "7z", "rar")):
        return "package-x-generic"
    return t.replace("/", "-")


def items(folder):
    out = []
    try:
        names = sorted(os.listdir(folder), key=lambda n: (not os.path.isdir(os.path.join(folder, n)), n.lower()))
    except OSError:
        return out
    for n in names:
        if n.startswith("."):
            continue
        p = os.path.join(folder, n)
        if os.path.isdir(p):
            out.append({"path": p, "name": n, "icon": "folder", "dir": True})
        elif n.endswith(".desktop"):
            s = shortcut(p)
            if s:
                out.append({"path": p, "name": s["name"], "icon": s["icon"], "dir": False})
        else:
            out.append({"path": p, "name": n, "icon": icon_for(p), "dir": False})
    return out


def new_folder(folder):
    """3.4.0: a new empty folder on the desktop; returns its path."""
    os.makedirs(folder, exist_ok=True)
    n = 1
    while True:
        name = "New folder" if n == 1 else "New folder %d" % n
        p = os.path.join(folder, name)
        try:
            os.mkdir(p)
            return p
        except FileExistsError:
            n += 1


def main(argv):
    folder = desktop_folder()
    if argv[:1] == ["trash"] and len(argv) == 2:
        # the item itself, not what a link points to
        a = os.path.abspath(argv[1])
        p = os.path.join(os.path.realpath(os.path.dirname(a)), os.path.basename(a))
        if os.path.dirname(p) != os.path.realpath(folder):
            return 2          # only things that sit on the desktop
        return subprocess.run(["gio", "trash", "--", p], timeout=20).returncode
    if argv[:1] == ["newfolder"]:
        print(new_folder(folder))
        return 0
    print(json.dumps(items(folder)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
