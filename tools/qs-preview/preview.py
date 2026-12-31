#!/usr/bin/env python3
"""Alloy QML preview (4.0, for development; not part of the image).

Loads pieces of the Alloy shell in PySide6 with small stand-ins for the
Quickshell types (tools/qs-preview/stubs), on a 3440x1440 "screen" with a
Alloy wallpaper, runs a few steps, prints every QML warning and saves a PNG.
Quickshell itself isn't needed, so this runs anywhere PySide6 does.

  xvfb-run -a python3 tools/qs-preview/preview.py OUT.png "Taskbar {}" [steps.json]

The QML after OUT.png is put inside the preview screen (any shell component,
with properties). steps.json: [[ms, "js expression" or "click X Y" / "rclick X Y" / "move X Y" / "type WORDS" / "press Return"], ...] run against the
root (ids of the snippet are reachable). Env: VP_ACCENT, VP_CORNERS, VP_W, VP_H.
"""
import json
import os
import re
import shutil
import sys
import tempfile
import time

from PySide6.QtCore import QObject, Property, QTimer, QUrl, Slot, Signal, QDateTime
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine
from PySide6.QtQuick import QQuickItem

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
QS = os.path.join(ROOT, "system_files", "usr", "share", "vertex", "quickshell")
W = int(os.environ.get("VP_W", "3440"))
H = int(os.environ.get("VP_H", "1440"))


SHARED = {"facet-files": ["FolderList", "Theme", "Prism", "HaloLine", "VCard", "Icon", "IconButton", "FButton", "SlantBox", "MenuStrip", "Grain"],
          "facet-store": ["Theme", "Prism", "HaloLine", "VCard", "Icon", "IconButton", "FButton", "SlantBox", "MenuStrip", "Grain"],
          "facet-tasks": ["Theme", "Prism", "HaloLine", "VCard", "Icon", "FButton", "SlantBox", "MenuStrip", "Grain"],
          "facet-write": ["Theme", "Glass", "HaloLine", "Icon", "IconButton", "FButton", "SlantBox", "MenuStrip", "Grain"],
          "facet-mail": ["Theme", "Glass", "HaloLine", "Icon", "IconButton", "SlantBox", "MenuStrip", "Grain"],
          "facet-media": ["FolderList", "Theme", "Glass", "HaloLine", "Icon", "IconButton", "FSlider", "SlantBox", "MenuStrip", "Grain"],
          "facet-bandbox": ["Theme", "Glass", "HaloLine", "Icon", "IconButton", "FButton", "FSlider", "FSwitch", "SlantBox", "MenuStrip", "Grain"]}


def phone_lines(now):
    """What phone-live.py says, for the phone window (2.10)."""
    ms = int(now) * 1000
    people = [("11", "Sam Keller", "Running ten minutes late. Can you save me a seat near the front?", 3, True), ("12", "Mom", "Supper is at six on Sunday", 45, True),
              ("13", "Dave", "That last lap was unreal", 141, False), ("14", "Dave, Sam, Kim", "Ice time moved to 9", 2900, False), ("15", "88811", "Your code is 004217", 9000, False), ("16", "Rink office", "Thanks, see you then", 14000, False)]
    pics = [q for q in (os.path.join(ROOT, "system_files/usr/share/wallpapers", n, "contents/images/3440x1440.jpg") for n in ("AlloyRedRock", "AlloyDunes", "AlloyOcean", "AlloyAurora", "AlloyFirstLight")) if os.path.exists(q)]
    said = [("You still coming tonight?", False, 40), ("Yep, leaving in five", True, 38), ("Running ten minutes late. Can you save me a seat near the front?", False, 3), ("Got you one by the glass", True, 1)]
    out = [{"t": "signal", "net": "5G", "bars": 3},
           {"t": "chats", "ready": True, "list": [{"id": i, "name": n, "text": x, "time": ms - a * 60000, "mine": i == "16", "unread": u, "group": False} for i, n, x, a, u in people]},
           {"t": "notes", "list": [{"id": "7", "app": "WhatsApp", "title": "Jess", "text": "Are you bringing the trailer?", "icon": "", "answer": True, "close": True},
                                   {"id": "8", "app": "Gmail", "title": "Home Depot", "text": "Your order is ready for pickup", "icon": "", "answer": False, "close": True}]},
           {"t": "song", "title": "Roll On, Alabama", "artist": "Alabama", "app": "Spotify", "playing": True, "art": "file://" + pics[-1] if pics else ""},
           {"t": "photos", "state": "ok", "list": pics},
           {"t": "talk", "id": "11", "name": "Sam Keller", "more": False, "list": [{"id": k + 1, "text": x, "mine": m, "time": ms - a * 60000, "who": "", "pics": 0, "state": "sending" if k == 3 else ""} for k, (x, m, a) in enumerate(said)]}]
    return "\n".join(json.dumps(o) for o in out)


def preprocess(src_dir, dst_dir):
    os.makedirs(dst_dir, exist_ok=True)
    # the apps get some of the shell's files at build time (build.sh); do the same
    for n in SHARED.get(os.path.basename(src_dir), []):
        shutil.copy(os.path.join(os.path.dirname(src_dir), "facet", n + ".qml"), os.path.join(dst_dir, n + ".qml"))
    if os.path.basename(src_dir) in SHARED:
        shutil.copy(os.path.join(os.path.dirname(src_dir), "facet", "Shapes.js"), dst_dir)
        shutil.copy(os.path.join(os.path.dirname(src_dir), "facet", "grain.frag.qsb"), dst_dir)
    own = os.listdir(src_dir)
    for f in own + [n + ".qml" for n in SHARED.get(os.path.basename(src_dir), []) if n + ".qml" not in own]:
        s = os.path.join(src_dir if f in own else dst_dir, f)
        if os.path.isdir(s):
            preprocess(s, os.path.join(dst_dir, f))
            continue
        if not f.endswith(".qml"):
            shutil.copy(s, os.path.join(dst_dir, f))
            continue
        t = open(s, encoding="utf-8").read().replace("/usr/share/facet/version", os.path.join(ROOT, "VERSION"))
        if os.path.exists(os.path.join(dst_dir, f)) and f[:-4] in SHARED.get(os.path.basename(src_dir), []):
            t = open(os.path.join(dst_dir, f), encoding="utf-8").read()
        for layer, z in (("Overlay", 20), ("Background", 1)):       # what lies over what
            t = re.sub(r"^(\s*)WlrLayershell\.layer: WlrLayer\.%s$" % layer, r"\1z: %d" % z, t, flags=re.M)
        t = re.sub(r"^\s*WlrLayershell\.\w+:.*$", "", t, flags=re.M)
        t = re.sub(r"^\s*BackgroundEffect\.\w+:.*$", "", t, flags=re.M)
        t = re.sub(r"^\s*(exclusionMode|exclusiveZone):.*$", "", t, flags=re.M)
        t = re.sub(r"^\s*mask: Region \{.*\}\s*$", "", t, flags=re.M)
        t = re.sub(r"^( +)mask: Region \{\n.*?^\1\}\n", "", t, flags=re.M | re.S)
        t = re.sub(r"^    margins\.(top|bottom|left|right):", r"    panelMargins.\1:", t, flags=re.M)
        t = re.sub(r"^    anchors\.(top|bottom|left|right): true$", r"    panelAnchors.\1: true", t, flags=re.M)
        # windows inside a Scope: their `anchors {` is the window's too
        t = re.sub(r"(PanelWindow \{(?:(?!\bItem\b|\bRectangle\b).)*?)\n( +)anchors \{", r"\1\n\2panelAnchors {", t, flags=re.S) if f != "Taskbar.qml" else t
        t = t.replace("/usr/share/icons/Halo/names", os.path.join(ROOT, "system_files/usr/share/icons/Halo/names"))
        t = t.replace("ExclusionMode.Ignore", "0").replace("ExclusionMode.Normal", "1")
        for real in ("facet/icons", "icons/Halo", "wallpapers", "plasma/wallpapers"):      # this tree's files, not the PC's
            t = t.replace("file:///usr/share/" + real + "/", "file://" + os.path.join(ROOT, "system_files/usr/share", real) + "/")
        t = t.replace("Qt.quit()", "void 0")            # apps that end when their window closes
        root = re.search(r"^([A-Z]\w*)\s*\{", t, flags=re.M)
        if root and root.group(1) in ("PanelWindow", "BarPopup"):
            t = re.sub(r"^    anchors \{", "    panelAnchors {", t, count=1, flags=re.M)
            t = re.sub(r"^    margins \{", "    panelMargins {", t, count=1, flags=re.M)
        open(os.path.join(dst_dir, f), "w", encoding="utf-8").write(t)
    # plain Qt needs a qmldir for singletons (Quickshell reads `pragma Singleton` itself)
    lines = ["module " + os.path.basename(dst_dir).replace("-", "_")]
    for f in sorted(os.listdir(dst_dir)):
        if f.endswith(".qml") and f != "shell.qml":
            body = open(os.path.join(dst_dir, f), encoding="utf-8").read()
            lines.append(("singleton " if "pragma Singleton" in body else "") + "%s 1.0 %s" % (f[:-4], f))
    if os.path.isdir(os.path.join(dst_dir, "lib")):
        pass
    open(os.path.join(dst_dir, "qmldir"), "w").write("\n".join(lines) + "\n")


class Env(QObject):
    def __init__(self, tmp):
        super().__init__()
        self.tmp = tmp
        self._root = None
        self.vars = {
            "HOME": os.path.join(tmp, "home"), "XDG_RUNTIME_DIR": os.path.join(tmp, "run"),
            "XDG_STATE_HOME": os.path.join(tmp, "state"), "VERTEX_COMPOSITOR": "niri", "USER": "greg",
            "VERTEX_CORNER_STYLE": os.environ.get("VP_CORNERS", "halo"), "FACET_WELCOME": "0",
            "FACET_DEMO": "1",
        }

    rootChanged = Signal()

    def getRoot(self):
        return self._root

    def setRoot(self, r):
        self._root = r
        self.rootChanged.emit()

    root = Property(QQuickItem, getRoot, setRoot, notify=rootChanged)

    @Property(int, constant=True)
    def screenW(self):
        return W

    @Property(int, constant=True)
    def screenH(self):
        return H

    @Property(str, constant=True)
    def screenShot(self):
        return "file://" + os.path.join(self.tmp, "screen.png")

    @Slot(str, result=str)
    def env(self, n):
        return self.vars.get(n, "")

    @Slot(str)
    def log(self, s):
        print("LOG", s, flush=True)

    @Slot(str, result=str)
    def iconPath(self, name):
        if not name:
            return ""
        if name.startswith("/"):
            return "file://" + name if os.path.exists(name) else ""
        for base in (os.path.join(ROOT, "system_files/usr/share/icons/Facet"), "/usr/share/icons/Facet/scalable", "/usr/share/icons/breeze-dark", "/usr/share/icons/breeze",
                     "/usr/share/icons/hicolor", os.path.join(ROOT, "system_files/usr/share/icons/hicolor")):
            for dirpath, _, files in os.walk(base):
                for ext in (".svg", ".png"):
                    if name + ext in files:
                        return "file://" + os.path.join(dirpath, name + ext)
        return ""

    @Slot(str, result="QVariant")
    def readFile(self, p):
        try:
            return open(p.replace("/usr/share/vertex/emoji.json", os.path.join(ROOT, "system_files/usr/share/vertex/emoji.json")), encoding="utf-8").read()
        except (OSError, UnicodeDecodeError):
            return None

    @Slot(str, result=str)
    def run(self, cmdjson):
        cmd = json.loads(cmdjson)
        if os.environ.get("VP_REAL_FILES") and cmd and cmd[0].endswith(("/files.py", "/bandbox.py")):       # the real helper, in the preview's own home
            import subprocess
            return subprocess.run([sys.executable, "-I", os.path.join(ROOT, "system_files/usr/libexec/facet", os.path.basename(cmd[0]))] + cmd[1:], capture_output=True, text=True).stdout
        canned = json.load(open(os.path.join(self.tmp, "canned.json")))
        key = " ".join(cmd[:2]) if cmd else ""
        for k, v in canned.items():
            if key.startswith(k) or " ".join(cmd).startswith(k):
                return v if isinstance(v, str) else json.dumps(v)
        return ""

    @Slot(result="QVariant")
    def apps(self):
        if os.environ.get("VP_APPS") == "real":      # what's on a new PC (from the build's own screenshot)
            real = {"Game": "Lutris Night-Drive Steam", "AudioVideo;Player": "Alloy-Player BandBox",
                    "Graphics;Office": "Alloy-Photos Alloy-Write Kate KDebugSettings KWrite", "Network": "Alloy-Browser Alloy-Mail KDE-Connect-Indicator KRDC Krfb Web-Apps",
                    "System": "Alloy-Updates Alloy-Welcome Ark Bazaar Bazzite-Portal Bold-Brew Btrfs-Assistant Cardwire Discourse Disks Documentation Filelight Files Firewall "
                              "Force-Restart-Waydroid Help-Center Input-Remapper Journald-Browser KFind Konsole NVIDIA-X-Server-Settings ROM-Properties-Page Store System-Updater Task-Manager Waydroid"}
            icons = {"Alloy-Player": "multimedia-video-player", "BandBox": "facet-bandbox", "Alloy-Photos": "image-viewer", "Alloy-Write": "accessories-text-editor", "Alloy-Browser": "vertex-browser",
                     "Alloy-Mail": "internet-mail", "Files": "system-file-manager", "Konsole": "utilities-terminal", "Store": "software-store", "Task-Manager": "utilities-system-monitor", "Steam": "steam", "Alloy-Updates": "system-software-update", "Night-Drive": "vertex-drive"}
            return [{"id": n, "name": n.replace("-", " "), "icon": icons.get(n, "applications-games-app" if c == "Game" else n.lower()), "genericName": "", "comment": "", "keywords": [],
                     "execString": n, "noDisplay": False, "categories": c.split(";")} for c, l in real.items() for n in l.split()]
        rows = [("google-chrome", "Google Chrome", "internet-web-browser"), ("steam", "Steam", "applications-games-app"), ("vertex-files", "Files", "system-file-manager"),
                ("org.gnome.Ptyxis", "Terminal", "utilities-terminal"), ("facet-mail", "Alloy Mail", "internet-mail"), ("facet-photos", "Alloy Photos", "image-viewer"),
                ("facet-player", "Alloy Player", "multimedia-video-player"), ("facet-write", "Alloy Write", "accessories-text-editor"), ("facet-bandbox", "BandBox", "facet-bandbox"),
                ("vertex-browser", "Alloy Browser", "vertex-browser"), ("org.kde.kcalc", "KCalc", "accessories-calculator"), ("org.kde.ark", "Ark", "utilities-file-archiver"),
                ("discord", "Discord", "internet-mail"), ("lutris", "Lutris", "applications-games-app"), ("org.kde.okular", "Okular", "document-viewer"),
                ("org.kde.spectacle", "Spectacle", "accessories-screenshot"), ("missioncenter", "Mission Center", "utilities-system-monitor"), ("kdeconnect", "KDE Connect", "kdeconnect"),
                ("weather", "Weather", "weather-app"), ("clocks", "Clocks", "preferences-system-time"), ("printers", "Printers", "printer-app")]
        return [{"id": i, "name": n, "icon": c, "genericName": "", "comment": "", "keywords": [], "execString": i, "noDisplay": False,
                 "categories": ["Game"] if "game" in c else ["Network"] if c in ("internet-web-browser", "internet-mail", "vertex-browser") else ["Office"] if c in ("accessories-text-editor", "document-viewer", "facet-bandbox", "image-viewer") else ["AudioVideo", "Player"] if "video" in c else ["System"]} for i, n, c in rows]

    @Slot(result="QVariant")
    def audioNodes(self):
        return json.load(open(os.path.join(self.tmp, "audio.json")))

    @Slot(result=QDateTime)
    def now(self):
        return QDateTime.fromString("2026-12-21T19:42:00", "yyyy-MM-ddThh:mm:ss")


def fixtures(tmp):
    home, run, state = (os.path.join(tmp, d) for d in ("home", "run", "state"))
    for d in (home, os.path.join(run, "facet"), os.path.join(state, "facet")):
        os.makedirs(d, exist_ok=True)
    for d in ("Desktop", "Documents", "Downloads", "Pictures/Screenshots", "Music", "Videos", "Documents/Trucking logs"):
        os.makedirs(os.path.join(home, d), exist_ok=True)
    for f, n in (("Documents/Invoice 2026-12.pdf", 40000), ("Documents/Route plan.docx", 18000), ("Documents/Fuel.xlsx", 9000),
                 ("Downloads/bazzite.iso", 3000000), ("Documents/notes.txt", 300)):
        open(os.path.join(home, f), "wb").write(b"x" * n)
    open(os.path.join(state, "facet", "accent"), "w").write(os.environ.get("VP_ACCENT", "petrol"))
    for var, name in (("VP_THEME", "theme"), ("VP_BAR", "taskbar-style"), ("VP_BAROPT", "taskbar-options"), ("VP_SEASON", "season-preview"), ("VP_ICONS", "icon-style")):
        if os.environ.get(var):
            open(os.path.join(state, "facet", name), "w").write(os.environ[var])
    wins = [
        {"id": "{00000000-0000-4000-8000-000000000003}", "app": "google-chrome", "cls": "google-chrome", "min": False, "active": True,
         "title": "YouTube - Truck Life Canada - Google Chrome", "desk": 1, "here": True, "g": [420, 120, 1800, 1000]},
        {"id": "{00000000-0000-4000-8000-000000000004}", "app": "google-chrome", "cls": "google-chrome", "min": False, "active": False,
         "title": "Gmail - Inbox (3) - Google Chrome", "desk": 1, "here": True, "g": [900, 200, 1600, 980]},
        {"id": "{00000000-0000-4000-8000-000000000007}", "app": "org.kde.dolphin", "cls": "org.kde.dolphin", "min": True, "active": False,
         "title": "Downloads — Files", "desk": 0, "here": False},
        {"id": "{00000000-0000-4000-8000-000000000009}", "app": "discord", "cls": "discord", "min": False, "active": False,
         "title": "#general - Discord", "desk": 1, "here": True, "g": [200, 300, 1200, 800]},
    ]
    json.dump(wins, open(os.path.join(run, "facet", "windows.json"), "w"))
    json.dump([{"n": 1, "active": True, "count": 3}, {"n": 2, "active": False, "count": 1}], open(os.path.join(run, "facet", "desktops.json"), "w"))
    weather = os.path.join(ROOT, "tests", "fixtures")
    canned = {"facet-open --running": {"browser": True, "steam": False, "files": True, "terminal": False, "store": False, "settings": False}}
    walls = os.path.join(ROOT, "system_files/usr/share/wallpapers")
    shots = [os.path.join(walls, d, "contents", "screenshot.jpg") for d in ("AlloyNightHaul", "AlloyFirstLight", "AlloyRedRock", "AlloyDunes")]
    names = [("1551360", "Forza Horizon 5", "Yesterday"), ("892970", "Valheim", "3 days ago"), ("252950", "Rocket League", "Last week"), ("227300", "Euro Truck Simulator 2", "2 weeks ago")]
    canned["facet-steam-recent"] = [{"appid": a, "name": n, "when": w, "poster": p, "hero": p.replace("screenshot.jpg", "images/3440x1440.jpg"), "minutes": m}
                                    for (a, n, w), p, m in zip(names, shots, (2520, 1100, 45, 0))]
    now = 1798070000
    canned["/usr/libexec/facet/reports.py status"] = {"connected": os.environ.get("VP_CONNECTED", "1") == "1"}
    canned["/usr/libexec/facet/reports.py list"] = {"ok": True, "items": [
        {"number": 71, "title": "Sound: No sound from my headset after I woke the PC up", "when": now, "state": "sent", "version": ""},
        {"number": 66, "title": "Screen: The taskbar slid away over the previews", "when": now - 2 * 86400, "state": "fixing", "version": ""},
        {"number": 35, "title": "The Alloy desktop crashed", "when": now - 3 * 86400, "state": "fixed", "version": "3.9.4"}]}
    canned["facet-report quick-send"] = {"ok": True, "number": 72}
    canned["facet-recent-files"] = [
        {"path": "/home/greg/Documents/Invoice 2026-12.pdf", "name": "Invoice 2026-12.pdf", "folder": "Documents", "when": "2 hours ago", "kind": "document"},
        {"path": "/home/greg/Pictures/cabin.jpg", "name": "cabin.jpg", "folder": "Pictures", "when": "Yesterday", "kind": "image"},
        {"path": "/home/greg/Videos/Clips/Forza.mp4", "name": "Forza.mp4", "folder": "Clips", "when": "Yesterday", "kind": "video"},
        {"path": "/home/greg/Documents/Route plan.docx", "name": "Route plan.docx", "folder": "Documents", "when": "3 days ago", "kind": "document"}]
    hours = ["Now", "8 PM", "9 PM", "10 PM", "11 PM", "12 AM", "1 AM", "2 AM", "3 AM", "4 AM", "5 AM", "6 AM"]
    canned["facet-weather now"] = {
        "ok": True, "enabled": True, "stale": False, "unit": "c", "updated": 1798070000, "place": "Amherst", "region": "Nova Scotia",
        "high": 2, "low": -6, "current": {"icon": "snow", "temp": -3, "word": "Light snow", "feels": -9, "wind": 22, "windUnit": "km/h", "windDir": "NW", "pop": 70},
        "hourly": [{"label": h, "icon": i, "temp": t, "pop": p} for h, i, t, p in zip(
            hours, ["snow", "snow", "snow", "cloudy", "cloudy", "partly-night", "clear-night", "clear-night", "clear-night", "partly-night", "cloudy", "cloudy"],
            [-3, -3, -4, -4, -5, -5, -6, -6, -6, -5, -5, -4], [70, 60, 40, 20, 10, 0, 0, 0, 0, 0, 10, 20])],
        "daily": [{"label": d, "icon": i, "word": w, "hi": h, "lo": l, "pop": p} for d, i, w, h, l, p in (
            ("Today", "snow", "Light snow", 2, -6, 70), ("Tue", "partly", "Partly cloudy", 1, -8, 10), ("Wed", "clear", "Clear", -1, -10, 0),
            ("Thu", "snow", "Snow", 0, -7, 80), ("Fri", "cloudy", "Cloudy", 3, -2, 20))]}
    canned["facet-weather alerts"] = {"ok": True, "covered": True, "checked": now, "url": "", "alerts": [
        {"title": "Snowfall warning", "kind": "warning", "colour": os.environ.get("VP_STORM", "orange"), "level": 2, "when": "Until Friday 6 AM",
         "text": "Snowfall, with total amounts of 20 to 30 cm expected.\n\nWhat:\nTotal snowfall amounts of 20 to 30 cm. Strong northeast winds gusting to 70 km/h and blowing snow."}]} if os.environ.get("VP_STORM") else {"ok": True, "covered": True, "alerts": []}
    canned["facet-net status"] = {"wifiEnabled": False, "hasWifi": False, "wired": True, "wiredName": "Wired connection 1", "connectivity": "full"}
    canned["facet-security status"] = {"ok": True, "issues": [], "summary": "Protected", "firewall": {"on": True, "hosting": False}, "antivirus": {"installed": True, "ageDays": 0},
                                       "secureBoot": "on", "selinux": "enforcing", "encrypted": True, "lastScan": None}
    canned["/usr/libexec/facet/deck status"] = "bt=on\nnight=off\ngame=off\nbright=none\n"
    canned["/usr/libexec/facet/deck media"] = "Playing\tRoll On (Eighteen Wheeler)\tAlabama\tChrome\n"
    canned["facet-system pc"] = {"cpu": "AMD Ryzen 5 5600X", "threads": 12, "gpu": "NVIDIA GeForce RTX 3060", "memory": 32, "disk": 998000000000, "free": 612000000000}
    canned["facet-display list"] = {"ok": True, "outputs": [{"name": "DP-1", "enabled": True, "scale": 1.0, "recommendedScale": 1.0, "hdrCapable": False,
        "current": {"w": 3440, "h": 1440, "hz": 164.9}, "rates": [164.9, 144.0, 120.0, 100.0, 60.0], "ratesModes": {}}]}
    canned["facet-update notes"] = open(os.path.join(ROOT, "CHANGELOG.md"), encoding="utf-8").read().split("\n## ")[1]
    canned["facet-update status"] = {"staged": os.environ.get("VP_STAGED", ""), "auto": True, "busy": False, "popup": False}
    canned["facet-system mouse"] = {"speed": 20, "scroll": 150, "left": False}
    canned["facet-system startup"] = {
        "apps": [{"id": "discord.desktop", "name": "Discord", "icon": "discord", "on": False}, {"id": "steam.desktop", "name": "Steam", "icon": "applications-games-app", "on": True}],
        "more": [{"id": n.lower() + ".desktop", "name": n, "icon": ""} for n in ("BandBox", "Lutris", "Mission Center", "OBS Studio", "Spotify", "Alloy Mail")]}
    canned["/usr/libexec/facet/backup.py places"] = [{"id": "/home/greg/Documents/Vertex backups", "name": "Documents"}, {"id": "/run/media/greg/GREG USB/Vertex backups", "name": "GREG USB"}]
    canned["/usr/libexec/facet/backup.py list"] = [
        {"path": "/a", "name": "Alloy settings 2026-12-24 01-10", "where": "GREG USB", "made": now, "version": "4.2.0"},
        {"path": "/b", "name": "Alloy settings 2026-12-20 18-30", "where": "Documents", "made": now - 3 * 86400, "version": "4.2.0"}]
    canned["/usr/libexec/facet/backup.py save"] = {"ok": True, "path": "/a", "name": "Alloy settings 2026-12-24 01-15"}
    canned["/usr/libexec/facet/backup.py restore"] = {"ok": True, "skipped": ["Spotify isn't installed, so it won't open at sign-in"], "undo": "Before restoring 2026-12-24 01-16", "now": {}}
    # 6.1: the equalizer
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../system_files/usr/libexec/facet"))
    import eq as _eq
    _c = _eq.clean({"presets": [{"id": "own-1", "name": "Truck cab", "bands": [5, 6, 4, 2, 0, 0, 1, 2, 1, 0]}], "devices": {"headset": {"on": True, "use": "music"}}})
    canned["/usr/libexec/facet/eq.py status"] = canned["/usr/libexec/facet/eq.py edit"] = _eq.status(_c, "headset")
    canned["/usr/libexec/facet/eq.py meter"] = [0.62, 0.78, 0.7, 0.55, 0.6, 0.66, 0.52, 0.45, 0.34, 0.2]
    canned["/usr/libexec/facet/eq.py phones find"] = {"ok": True, "found": [{"id": "a", "name": "Corsair HS80 MAX WIRELESS", "by": "Rtings"}, {"id": "b", "name": "Corsair HS80 RGB WIRELESS", "by": "Rtings"}]}
    canned["/usr/libexec/facet/eq.py phones use"] = dict(_eq.status(_eq.clean({"devices": {"headset": {"on": True, "use": "music", "feed": True, "width": 130, "phones": {"name": "Corsair HS80 RGB WIRELESS", "by": "Rtings", "bands": [8, 1.6, -2.9, -5.5, 1.1, -2.2, 2.8, 4.8, 1.7, 6]}}}}), "headset"))
    # 6.3: VP_TABLET=1: a tablet
    _t = {"touch": True, "keyboard": False, "pen": True, "fold": True, "folded": False, "tablet": True, "keys": True, "swipe": True, "sensor": True, "turned": "normal", "screen": "eDP-1"}
    if os.environ.get("VP_TABLET"):
        os.makedirs(os.path.join(tmp, "run"), exist_ok=True)
        open(os.path.join(tmp, "run", "vertex-tablet.json"), "w").write(json.dumps(_t))
        canned["/usr/libexec/facet/tablet.py status"] = dict(_t, ok=True, set={"mode": "auto", "rotate": "on", "keys": "auto", "swipe": "on"})
        canned["/usr/libexec/facet/tablet.py look"] = _t
    # 6.2: the Corsair mouse and keyboard
    import gear as _g
    _s = _g.status(_g.clean({"use": True, "buttons": {"8": {"do": "keys", "keys": [29, 46]}, "4": {"do": "aim"}}, "keys": {"58": {"do": "keys", "keys": [1]}, "88": {"do": "macro", "macro": "m-1"}},
        "macros": [{"id": "m-1", "name": "Hello", "steps": [{"text": "Hi there!"}, {"wait": 250}, {"keys": [28]}]}]}))
    _s.update(plugged=["keyboard", "mouse"], keyboard={"brightness": 80}, mouse={"awake": True, "wired": False, "battery": 87, "step": 1, "dpi": 800, "last": 0, "presses": 0})
    canned["/usr/libexec/facet/gear.py status"] = canned["/usr/libexec/facet/gear.py edit"] = _s
    # 6.0: Alloy Core
    parts = [("windows", "Windows", "Taskbar windows, snapping, lock screen and clipboard"), ("look", "Look", "Night light, screen off and sleep, and going back"),
             ("drives", "Drives", "USB sticks and other drives"), ("mail", "Mail", "New email"), ("weather", "Weather", "Forecast and storm warnings"),
             ("updates", "Updates", "New versions of Alloy, and the check after one"), ("games", "Games", "Rules, settings per game and save backups"),
             ("guard", "Guard", "Watches the other parts, and looks for problems")]
    canned["facet-core status"] = "on"
    _sc = [("racing", "Trucking", "redrock", "truck", {"wallpaper": "redrock", "dnd": True, "eq": "engines"}, ["steam:270880"], False), ("gaming", "Gaming", "nighthaul", "controller", {"wallpaper": "nighthaul", "dnd": True}, [], True),
           ("music", "Music", "alloycopper", "music", {"wallpaper": "alloycopper", "eq": "music"}, ["facet-bandbox"], False), ("movie", "Movie", "aurora", "video", {"wallpaper": "aurora", "dnd": True, "eq": "movies", "lights": "off", "night": "off"}, [], False),
           ("building", "Building", "dunes", "home", {"wallpaper": "dunes", "dnd": True, "eq": "quiet"}, ["steam:1190970", "steam:362620"], False),
           ("quiet", "Quiet", "dunes", "night", {"wallpaper": "dunes", "dnd": True, "volume": 30, "eq": "quiet"}, [], False)][:int(os.environ.get("VP_SCENES", "6"))]
    canned["alloy-core scene"] = {"ok": True}
    canned["alloy-core watch"] = {"event": "state", "scene": os.environ.get("VP_SCENE") or None, "scenes": [{"id": i, "name": n, "picture": pic, "icon": ic, "do": d, "open": o, "big": b} for i, n, pic, ic, d, o, b in _sc], "version": "6.0.0", "quiet": True, "saves": True, "gaming": False, "game": None,
        "parts": [{"id": i, "name": n, "detail": d, "state": "ok", "restarts": i not in ("drives", "updates", "games")} for i, n, d in parts],
        "log": [{"t": now - k * 1500, "text": t} for k, t in enumerate(("Saved a copy of your American Truck Simulator saves", "Your usual settings are back", "You closed American Truck Simulator",
                "Changed: Accent colour. You can go back in Settings", "Drives saw “GREG USB”", "Alloy 6.0.0 is in, and everything works"))],
        "rules": [{"id": "r1", "on": True, "when": {"type": "game", "value": "any"}, "do": {"dnd": True, "volume": 60}},
                  {"id": "r2", "on": True, "when": {"type": "time", "value": "21:30"}, "do": {"night": "on"}}],
        "games": {"270880": {"volume": 60, "sound": "alsa_output.headset"}},
        "check": {"version": "6.0.0", "when": now, "items": {"sound": True, "internet": True, "taskbar": True, "graphics": True}, "broken": [], "updated": True}}
    canned["alloy-core games"] = {"ok": True, "installed": [{"id": "270880", "name": "American Truck Simulator", "copies": 3}, {"id": "1551360", "name": "Forza Horizon 5", "copies": 0}, {"id": "1190970", "name": "House Flipper 2", "copies": 7}, {"id": "362620", "name": "Software Inc.", "copies": 3}, {"id": "892970", "name": "Valheim", "copies": 0}]}
    canned["alloy-core sounds"] = {"ok": True, "sounds": [{"id": "alsa_output.headset", "name": "Corsair headset"}, {"id": "alsa_output.analog", "name": "Speakers"}]}
    canned["alloy-core saves"] = {"ok": True, "copies": [{"copy": "%012d" % (now - k * 90000), "made": now - k * 90000, "files": 48, "bytes": 6400000 - k * 90000, "why": "After playing"} for k in range(3)]}
    canned["/usr/libexec/facet/backup.py undo-list"] = [{"id": "000000000003", "made": now - 3600, "what": ["Accent colour"], "update": ""}, {"id": "000000000002", "made": now - 40000, "what": [], "update": "6.0.0"},
        {"id": "000000000001", "made": now - 90000, "what": ["Taskbar", "Background"], "update": ""}]
    canned["/usr/libexec/facet/account.py password"] = {"ok": True, "keyring": True}
    canned["/usr/libexec/facet/account.py name"] = {"ok": True, "full": "Greg"}
    def sapp(i, n, s, icon):
        return {"id": i, "name": n, "summary": s, "icon": "file://" + os.path.join(ROOT, "system_files/usr/share/icons/Facet/scalable/apps", icon + ".svg"), "dev": "Its makers", "verified": True}
    sapps = [sapp("com.spotify.Client", "Spotify", "Online music streaming service", "multimedia-player"), sapp("org.videolan.VLC", "VLC", "VLC media player, the open-source multimedia player", "multimedia-video-player"),
             sapp("com.discordapp.Discord", "Discord", "Talk, play and hang out", "internet-mail"), sapp("org.gimp.GIMP", "GNU Image Manipulation Program", "High-end image creation and manipulation", "image-viewer"),
             sapp("com.obsproject.Studio", "OBS Studio", "Live stream and record videos", "accessories-screenshot"), sapp("org.libreoffice.LibreOffice", "LibreOffice", "The LibreOffice productivity suite", "accessories-text-editor")]
    canned["/usr/libexec/facet/store.py home"] = {"pick": dict(sapps[4], shot="file://" + walls + "/VertexNeon/contents/screenshot.jpg"), "popular": sapps * 2, "trending": sapps[::-1], "fresh": sapps}
    canned["/usr/libexec/facet/store.py installed"] = [{"id": a["id"], "name": a["name"], "version": "3.0.21", "size": "143 MB", "scope": "system"} for a in sapps[1:4]]
    canned["/usr/libexec/facet/store.py updates"] = ["org.videolan.VLC"]
    canned["/usr/libexec/facet/store.py category"] = {"apps": sapps, "more": False}
    canned["/usr/libexec/facet/store.py search"] = {"apps": sapps[:2], "more": False}
    canned["/usr/libexec/facet/store.py app"] = dict(sapps[4], text="Free and open source software for video capturing, recording, and live streaming.\n\nFeatures:\n•  High performance real time video capturing and mixing\n•  Set up an unlimited number of scenes",
        shots=[{"small": "file://" + s, "big": "file://" + s, "w": 1920, "h": 1080, "caption": ""} for s in shots[:3]], version="32.1", updated="December 10, 2026", news="Fixed a crash when a camera is unplugged.", download=210e6, size=640e6,
        free=True, license="GPL-2.0", homepage="https://obsproject.com", can=["Can open all your files", "Uses the internet"], ended=False, addon=False)
    canned["/usr/libexec/facet/controllers.py"] = json.dumps([
        {"id": "/dev/input/event9", "name": "Xbox Wireless Controller", "kind": "pad", "down": ["a", "rb", "up"], "axes": {"lx": 0.6, "ly": -0.4, "rx": 0, "ry": 0, "lt": 0, "rt": 0.7, "dx": 0, "dy": 0}, "battery": 80, "rumble": True},
        {"id": "/dev/input/event10", "name": "Logitech G29 Driving Force Racing Wheel", "kind": "wheel", "down": ["3"], "axes": {"Steering": -0.35, "Clutch": 0, "Accelerator": 0.8, "Brake": 0}, "battery": -1, "rumble": False}]) + "\n"
    canned["facet-system printers find"] = [{"name": "Brother HL-L2350DW series", "uri": "ipp://b.local/ipp/print", "model": "Brother HL-L2350DW"}]
    canned["facet-system printers"] = {"available": True, "printers": [{"name": "HP_ENVY_6000", "default": True, "state": "ready"}]}
    canned["facet-system sound"] = {"cards": [{"id": "c1", "name": "Realtek ALC897", "mode": "a", "modes": [{"id": "a", "name": "Stereo with microphone"}, {"id": "b", "name": "Surround 5.1"}, {"id": "off", "name": "Off"}]}]}
    canned["facet-phone status"] = {"home": True, "network": "Home", "phones": [] if not os.environ.get("VP_PHONE") else [
        {"id": "abcd1234", "name": os.environ["VP_PHONE"], "type": "phone", "reachable": os.environ.get("VP_AWAY", "") == "", "battery": 72, "charging": False, "notifications": []},
        {"id": "ios1", "name": "Greg's iPhone", "type": "phone", "reachable": True, "battery": 40, "charging": False, "notifications": []}]}
    _t = [('Amarillo', 'Santa Fe', 'Frozen Food', 41000, 18240, 286, 291, 6.6, 0.0), ('Denver', 'Amarillo', 'Tractors', 32800, 24900, 434, 431, 6.1, 0.0), ('Salt Lake City', 'Denver', 'Steel Coils', 47000, 29300, 521, 512, 5.7, 0.0), ('Boise', 'Salt Lake City', 'Potatoes', 40600, 17750, 340, 330, 6.1, 2.1), ('Reno', 'Boise', 'Lumber', 44300, 22100, 423, 402, 6.4, 0.0), ('Sacramento', 'Reno', 'Furniture', 21400, 9100, 132, 140, 6.3, 0.0)] if os.environ.get("VP_TRUCK", "trips") == "trips" else []
    def _cp(l, mods):
        return [{"copy": "%012d" % (int(now) - h * 3600), "made": int(now) - h * 3600, "files": 12, "bytes": 9e6, "why": w, "played": pl, "forever": fv, "mods": mods} for h, w, pl, fv in l]
    _A, _W = "After playing", "While playing"
    canned["alloy-core points"] = {"ok": True, "on": os.environ.get("VP_SAVES", "on") == "on", "playing": os.environ.get("VP_PLAYING"), "games": [
        {"id": "1190970", "name": "House Flipper 2", "here": True, "found": True, "copies": _cp([(1, _A, 135, False), (2, _W, 60, False), (26, _A, 95, False), (50, _A, 40, True), (99, _A, 180, False), (170, _A, 20, False), (330, _A, 75, False)], 3)},
        {"id": "362620", "name": "Software Inc.", "here": True, "found": True, "copies": _cp([(76, _A, 300, False), (120, "Before going back", None, False), (220, _A, 90, False)], 6)},
        {"id": "270880", "name": "American Truck Simulator", "here": True, "found": True, "copies": _cp([(30, _A, 200, False), (54, _A, 80, False), (100, _A, 60, False), (190, _A, 45, False), (240, _A, 30, False)], 0)},
        {"id": "1551360", "name": "Forza Horizon 5", "here": True, "found": False, "copies": []}]}
    canned["/usr/libexec/facet/truck.py book"] = {"games": [] if os.environ.get("VP_TRUCK") == "none" else [{"appid": "270880", "game": "ats", "name": "American Truck Simulator"}], "on": os.environ.get("VP_TRUCK", "trips") in ("trips", "empty"), "count": len(_t),
        "trips": [{"id": 9 - n, "game": "ats", "when": int(now) - 3600 - n * 70000, "from": a, "to": b, "fromCompany": "", "toCompany": "", "cargo": c, "weight": w, "pay": p, "xp": 900, "damage": dm, "far": far, "minutes": mi, "fuel": fu, "miles": True, "money": "$"} for n, (a, b, c, w, p, far, mi, fu, dm) in enumerate(_t)],
        "week": {"ats": {"far": 1940, "trips": 7, "pay": 121600, "best": [6.6, 9]}} if _t else {}}
    canned["/usr/libexec/facet/tasks.py heat"] = json.dumps({"cpu": {"load": 23, "temp": 61}, "mem": {"total": 32e9, "used": 12.2e9}, "gpu": {"name": "x", "load": 41, "temp": 54, "used": 1, "total": 2, "watts": 90}})
    # 3.3: Home (VP_HOME: off = not linked, away = Harbour doesn't answer; VP_CAR: none, low), the PC doctor (VP_DOCTOR: ok), your company (VP_COMPANY: off, on, none)
    def _li(i, n, on, bri, online=True):
        return {"id": "light." + i, "name": n, "on": on, "online": online, "bri": bri, "color": ""}
    canned["/usr/libexec/facet/home.py live"] = json.dumps({"off": {"t": "home", "ok": False, "linked": False, "error": ""}, "away": {"t": "home", "ok": False, "linked": True, "error": "Harbour can't be reached right now."}}.get(os.environ.get("VP_HOME", ""), {
        "t": "home", "ok": True, "user": "Greg", "scenes": ["Evening", "Movie", "Bright", "All off", "Cozy"],
        "rooms": [{"name": "Living room", "lights": [_li("a", "Sofa", True, 70), _li("b", "Lamp", True, 70), _li("c", "TV strip", True, 70)]}, {"name": "Kitchen", "lights": [_li("d", "Kitchen", False, 80)]}, {"name": "Office", "lights": [_li("e", "Office", True, 100)]},
                  {"name": "Porch", "lights": [_li("f", "Porch", False, 100)]}, {"name": "Bedroom", "lights": [_li("g", "Bed left", True, 35), _li("h", "Bed right", False, 35)]}, {"name": "Garage", "lights": [_li("i", "Garage", False, 100, False)]}],
        "others": [{"id": "lock.f", "name": "Front door", "online": True, "kind": "lock", "locked": True}, {"id": "climate.h", "name": "Heat", "online": True, "kind": "heat", "temp": 20.5, "target": 21, "min": 7, "max": 30, "step": 0.5, "mode": "heat", "unit": "°C"},
                   {"id": "switch.t", "name": "Christmas tree", "online": True, "kind": "plug", "on": True}, {"id": "binary_sensor.b", "name": "Back door", "online": True, "kind": "sensor", "active": False, "label": "Door", "cls": "door"}],
        "cars": [] if os.environ.get("VP_CAR") == "none" else [{"id": "car1", "name": "Maverick", "fuel": 11 if os.environ.get("VP_CAR") == "low" else 68, "charge": None, "range": 62 if os.environ.get("VP_CAR") == "low" else 410, "rangeUnit": "km", "odometer": 8214, "odometerUnit": "km", "locked": os.environ.get("VP_CAR") != "low", "doorsOpen": False, "windowsOpen": False, "running": False,
                  "tires": [{"at": a, "name": n, "pressure": "%d kPa" % p, "low": p < 210} for a, n, p in (("frontLeft", "Front left", 241), ("frontRight", "Front right", 240), ("rearLeft", "Rear left", 198 if os.environ.get("VP_CAR") else 238), ("rearRight", "Rear right", 239))],
                  "oil": 87, "battery": 82, "outside": -3, "outsideUnit": "°C", "at": int(now * 1000)}]})) + "\n"
    def _ch(i, n, s, says, fix="", page=""):
        return {"id": i, "name": n, "state": s, "says": says, "fix": fix, "page": page}
    _bad = os.environ.get("VP_DOCTOR") != "ok"
    canned["/usr/libexec/facet/doctor.py check"] = {"when": int(now), "checks": [_ch("sound", "Sound", "fix", "The sound is muted", "Unmute") if _bad else _ch("sound", "Sound", "ok", "On, at 40%"), _ch("internet", "Internet", "ok", "Connected"), _ch("graphics", "Graphics card", "ok", "Working, at 54°"),
        _ch("storage", "Storage", "look", "Only 9 GB left", "See what's big", "storage") if _bad else _ch("storage", "Storage", "ok", "312 GB free of 931 GB"), _ch("drives", "Drive health", "ok", "All 3 healthy"), _ch("memory", "Memory", "ok", "21 of 32 GB free"), _ch("updates", "Updates", "ok", "On Alloy 3.3.0"), _ch("core", "Alloy Core", "ok", "Running")]}
    canned["/usr/libexec/facet/company.py book"] = {"installed": os.environ.get("VP_COMPANY") != "none", "on": os.environ.get("VP_COMPANY", "on") not in ("off", "none"), "stopped": False, "company": None if os.environ.get("VP_COMPANY") else {
        "name": "Tidewater Software", "money": 4310000, "year": 1994, "month": 3, "people": 42, "teams": 6, "up": 386000, "making": ["Beacon Mail 2", "Lantern OS 2"], "months": [1.3e6, 1.8e6, 1.5e6, 2.1e6, 2e6, 2.6e6, 2.4e6, 1.7e6, 2.8e6, 3.1e6, 3.92e6, 4.31e6],
        "products": [{"name": "Harbour Office 3", "users": 212400, "price": 89.0}, {"name": "Tide Paint", "users": 96100, "price": 49.5}, {"name": "Lantern OS", "users": 41250, "price": 120}]}}
    canned["/usr/libexec/facet/dash.py where"] = {"address": "http://192.168.1.20:8787"}
    canned["/usr/libexec/facet/phone-live.py abcd1234"] = phone_lines(now)
    canned["facet-phone nearby"] = [{"id": "x1", "name": "Greg's Galaxy", "type": "phone", "state": "asked", "code": "4F2A 91C0"}]
    canned["/usr/libexec/facet/emoji.py recent"] = ["😂", "👍", "🚚", "🎄", "❤️", "🔥", "🍁"]
    def task(k, name, icon, kind, cpu, mem, end=True):
        return {"key": k, "name": name, "icon": icon, "kind": kind, "n": 3, "cpu": cpu, "mem": mem * 1048576, "end": ["9:9"] if end else []}
    canned["/usr/libexec/facet/tasks.py watch"] = "".join(json.dumps({
        "cpu": {"name": "AMD Ryzen 5 5600X", "load": 34 + 22 * ((i * 7) % 5) / 5, "cores": [], "temp": 62}, "mem": {"total": 32 << 30, "used": (13 << 30) + i * 30000000, "swapTotal": 8 << 30, "swapUsed": 0},
        "gpu": {"name": "GeForce RTX 3060", "load": 55 + 35 * ((i * 11) % 7) / 7, "temp": 71, "used": 7.4 * 2 ** 30, "total": 12 * 2 ** 30, "watts": 140},
        "net": {"down": 2.4e6 * (1 + (i * 5) % 9), "up": 4e5 * (1 + i % 3)}, "disk": {"read": 6e6 * ((i * 3) % 8), "write": 3e6 * (i % 4)}, "uptime": 19520, "count": 412,
        "items": [task("game:1551360", "Forza Horizon 5", "applications-games-app", "app", 31.2, 9200), task("app:google-chrome", "Google Chrome", "internet-web-browser", "app", 3.4, 2650),
                  task("app:steam", "Steam", "applications-games-app", "app", 1.1, 780), task("app:discord", "Discord", "internet-mail", "app", 0.6, 510), task("app:vertex-files", "Files", "system-file-manager", "app", 0, 140),
                  task("vertex", "Alloy desktop", "facet", "vertex", 1.8, 620, False), task("bg:kdeconnectd", "kdeconnectd", "", "background", 0, 48), task("system:NetworkManager", "NetworkManager", "", "system", 0, 22, False)]}) + "\n" for i in range(40))
    if os.environ.get("VP_CANNED"):            # more answers of your own: {"command": answer}
        canned.update(json.load(open(os.environ["VP_CANNED"])))
    json.dump(canned, open(os.path.join(tmp, "canned.json"), "w"))
    if os.environ.get("VP_PICTURES"):          # a few of Alloy's backgrounds as your photos
        import glob
        for f in glob.glob(os.path.join(ROOT, "system_files/usr/share/wallpapers/*/contents/screenshot.jpg")):
            shutil.copy(f, os.path.join(home, "Pictures", f.split("/")[-3] + ".jpg"))
    json.dump([
        {"description": "Speakers (Realtek ALC897)", "name": "alsa_output.analog", "isSink": True, "isStream": False, "volume": 0.62},
        {"description": "LG ULTRAGEAR (HDMI)", "name": "alsa_output.hdmi", "isSink": True, "isStream": False, "volume": 0.4},
        {"description": "HyperX QuadCast S", "name": "alsa_input.usb", "isSink": False, "isStream": False, "volume": 0.71},
        {"description": "Webcam microphone", "name": "alsa_input.cam", "isSink": False, "isStream": False, "volume": 0.5},
        {"description": "Chrome", "name": "chrome", "isSink": True, "isStream": True, "volume": 0.8,
         "properties": {"media.class": "Stream/Output/Audio", "application.name": "Google Chrome", "application.icon-name": "google-chrome"}},
        {"description": "Spotify", "name": "spotify", "isSink": True, "isStream": True, "volume": 0.45, "muted": True,
         "properties": {"media.class": "Stream/Output/Audio", "application.name": "Spotify", "application.icon-name": "spotify-client"}},
        {"description": "OBS", "name": "obs", "isSink": False, "isStream": True, "volume": 1.0, "properties": {"media.class": "Stream/Input/Audio", "application.name": "OBS"}},
    ], open(os.path.join(tmp, "audio.json"), "w"))
    wp = os.path.join(ROOT, "system_files/usr/share/wallpapers")
    pick = os.environ.get("VP_BG")            # a picture of your own (the brushed background, say)
    for dirpath, _, files in os.walk(wp):
        for f in sorted(files):
            if not os.environ.get("VP_BG") and f.startswith("3440x1440") and os.environ.get("VP_WALL", "AlloyBladesNight/" if os.environ.get("VP_THEME") in ("night", "dark", "black") else "AlloyBlades/") in dirpath + "/":
                pick = os.path.join(dirpath, f)
    if not pick:
        for dirpath, _, files in os.walk(wp):
            for f in sorted(files):
                if f.endswith(".jpg"):
                    pick = pick or os.path.join(dirpath, f)
    shutil.copy(pick, os.path.join(tmp, "screen.png"))
    return pick


def main():
    out, snippet = sys.argv[1], sys.argv[2]
    steps = json.load(open(sys.argv[3])) if len(sys.argv) > 3 else []
    tmp = tempfile.mkdtemp(prefix="qsprev-")
    preprocess(QS, os.path.join(tmp, "qs"))
    fixtures(tmp)
    imports = ['import QtQuick', 'import QtQuick.Window', 'import Quickshell',
               'import "file://%s/qs/facet"' % tmp]
    extra_dir = os.environ.get("VP_DIR")
    if extra_dir:
        imports.append('import "file://%s/qs/%s"' % (tmp, extra_dir))
    main_qml = "\n".join(imports) + """
Window {
    id: w
    width: %d; height: %d; visible: true; color: "#070a16"
    Image { anchors.fill: parent; source: PreviewEnv.screenShot; fillMode: Image.PreserveAspectCrop }
    Item { id: stage; anchors.fill: parent; Component.onCompleted: PreviewEnv.root = stage }
    Item {
        id: holder
        anchors.fill: parent
        %s
    }
    function step(js) { try { return String(eval(js)); } catch (e) { return "ERROR " + e; } }
    // the first item under `obj` (inclusive) for which test(item) is true
    function find(obj, test) {
        if (!obj) return null;
        try { if (test(obj)) return obj; } catch (e) {}
        var kids = obj.children || [];
        for (var i = 0; i < kids.length; i++) { var r = find(kids[i], test); if (r) return r; }
        var rs = obj.resources || [];
        for (var j = 0; j < rs.length; j++) { var q = find(rs[j], test); if (q) return q; }
        return null;
    }
}
""" % (W, H, snippet)
    path = os.path.join(tmp, "main.qml")
    open(path, "w").write(main_qml)
    os.environ["QML_XHR_ALLOW_FILE_READ"] = "1"
    app = QGuiApplication(sys.argv)
    eng = QQmlApplicationEngine()
    eng.addImportPath(os.path.join(HERE, "stubs"))
    env = Env(tmp)
    eng.rootContext().setContextProperty("PreviewEnv", env)
    for k, v in env.vars.items():
        os.environ[k] = v
    eng.warnings.connect(lambda ws: [print("QMLWARN", w.toString(), flush=True) for w in ws])
    eng.load(QUrl.fromLocalFile(path))
    if not eng.rootObjects():
        print("FAILED to load", flush=True)
        sys.exit(1)
    win = eng.rootObjects()[0]
    t0 = time.time()
    last = 1500
    for ms, js in steps:
        def go(js=js):
            from PySide6.QtCore import QMetaObject, Q_RETURN_ARG, Q_ARG
            if js.split(" ")[0] in ("type", "press"):       # "type some words", "press Return": the keyboard, for real
                from PySide6.QtCore import Qt
                from PySide6.QtTest import QTest
                how, what = js.split(" ", 1)
                if how == "type":
                    for c in what:
                        QTest.sendKeyEvent(QTest.KeyAction.Click, win, Qt.Key(ord(c.upper())), c, Qt.NoModifier)
                else:
                    QTest.keyClick(win, getattr(Qt, "Key_" + what))
                return
            if js.split(" ")[0] == "drag":       # "drag X Y X Y X Y": press on the first, over the others, let go on the last
                from PySide6.QtCore import QPoint, Qt
                from PySide6.QtTest import QTest
                v = [int(x) for x in js.split(" ")[1:]]
                pts = list(zip(v[::2], v[1::2]))
                QTest.mouseMove(win, QPoint(*pts[0]))
                QTest.mousePress(win, Qt.LeftButton, Qt.NoModifier, QPoint(*pts[0]))
                for a, b in zip(pts, pts[1:]):
                    for k in range(1, 9):
                        QTest.mouseMove(win, QPoint(round(a[0] + (b[0] - a[0]) * k / 8), round(a[1] + (b[1] - a[1]) * k / 8)), 12)
                if os.environ.get("VP_HOLD") != "1":
                    QTest.mouseRelease(win, Qt.LeftButton, Qt.NoModifier, QPoint(*pts[-1]))
                return
            if js.split(" ")[0] in ("click", "rclick", "move"):       # "click X Y": the pointer, for real
                from PySide6.QtCore import QPoint, Qt
                from PySide6.QtTest import QTest
                how, x, y = js.split(" ")
                QTest.mouseMove(win, QPoint(int(x), int(y)))
                if how != "move":
                    QTest.mouseClick(win, Qt.RightButton if how == "rclick" else Qt.LeftButton, Qt.NoModifier, QPoint(int(x), int(y)))
                return
            res = QMetaObject.invokeMethod(win, "step", Q_RETURN_ARG("QVariant"), Q_ARG("QVariant", js))
            print("STEP", js, "=>", res, flush=True)
        QTimer.singleShot(ms, go)
        last = max(last, ms + 700)

    def shoot():
        img = win.grabWindow()
        img.save(out)
        print("SAVED", out, flush=True)
        app.quit()
    QTimer.singleShot(last, shoot)
    app.exec()


if __name__ == "__main__":
    main()
