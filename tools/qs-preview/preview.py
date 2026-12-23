#!/usr/bin/env python3
"""Vertex QML preview (4.0, for development; not part of the image).

Loads pieces of the Vertex shell in PySide6 with small stand-ins for the
Quickshell types (tools/qs-preview/stubs), on a 3440x1440 "screen" with a
Vertex wallpaper, runs a few steps, prints every QML warning and saves a PNG.
Quickshell itself isn't needed, so this runs anywhere PySide6 does.

  xvfb-run -a python3 tools/qs-preview/preview.py OUT.png "Taskbar {}" [steps.json]

The QML after OUT.png is put inside the preview screen (any shell component,
with properties). steps.json: [[ms, "js expression"], ...] run against the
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


SHARED = {"facet-files": ["Theme", "Prism", "VCard", "Icon", "IconButton", "FButton"],
          "facet-write": ["Theme", "Glass", "Icon", "IconButton", "FButton"]}


def preprocess(src_dir, dst_dir):
    os.makedirs(dst_dir, exist_ok=True)
    # the apps get some of the shell's files at build time (build.sh); do the same
    for n in SHARED.get(os.path.basename(src_dir), []):
        shutil.copy(os.path.join(os.path.dirname(src_dir), "facet", n + ".qml"), os.path.join(dst_dir, n + ".qml"))
    for f in os.listdir(src_dir):
        s = os.path.join(src_dir, f)
        if os.path.isdir(s):
            preprocess(s, os.path.join(dst_dir, f))
            continue
        if not f.endswith(".qml"):
            shutil.copy(s, os.path.join(dst_dir, f))
            continue
        t = open(s, encoding="utf-8").read()
        if os.path.exists(os.path.join(dst_dir, f)) and f[:-4] in SHARED.get(os.path.basename(src_dir), []):
            t = open(os.path.join(dst_dir, f), encoding="utf-8").read()
        t = re.sub(r"^\s*WlrLayershell\.\w+:.*$", "", t, flags=re.M)
        t = re.sub(r"^\s*(exclusionMode|exclusiveZone):.*$", "", t, flags=re.M)
        t = re.sub(r"^\s*mask: Region \{.*\}\s*$", "", t, flags=re.M)
        t = t.replace("ExclusionMode.Ignore", "0").replace("ExclusionMode.Normal", "1")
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
            "VERTEX_CORNER_STYLE": os.environ.get("VP_CORNERS", "cut"), "FACET_SPLASH": "0", "FACET_WELCOME": "0",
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
        for base in ("/usr/share/icons/Facet/scalable", "/usr/share/icons/breeze-dark", "/usr/share/icons/breeze",
                     "/usr/share/icons/hicolor", os.path.join(ROOT, "system_files/usr/share/icons/hicolor")):
            for dirpath, _, files in os.walk(base):
                for ext in (".svg", ".png"):
                    if name + ext in files:
                        return "file://" + os.path.join(dirpath, name + ext)
        return ""

    @Slot(str, result="QVariant")
    def readFile(self, p):
        try:
            return open(p, encoding="utf-8").read()
        except (OSError, UnicodeDecodeError):
            return None

    @Slot(str, result=str)
    def run(self, cmdjson):
        cmd = json.loads(cmdjson)
        canned = json.load(open(os.path.join(self.tmp, "canned.json")))
        key = " ".join(cmd[:2]) if cmd else ""
        for k, v in canned.items():
            if key.startswith(k) or " ".join(cmd).startswith(k):
                return v if isinstance(v, str) else json.dumps(v)
        return ""

    @Slot(result="QVariant")
    def apps(self):
        return []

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
    open(os.path.join(state, "facet", "accent"), "w").write(os.environ.get("VP_ACCENT", "vertex"))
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
    json.dump(canned, open(os.path.join(tmp, "canned.json"), "w"))
    json.dump([
        {"description": "Speakers (Realtek ALC897)", "name": "alsa_output.analog", "isSink": True, "isStream": False, "volume": 0.62},
        {"description": "LG ULTRAGEAR (HDMI)", "name": "alsa_output.hdmi", "isSink": True, "isStream": False, "volume": 0.4},
        {"description": "HyperX QuadCast S", "name": "alsa_input.usb", "isSink": False, "isStream": False, "volume": 0.71},
        {"description": "Webcam microphone", "name": "alsa_input.cam", "isSink": False, "isStream": False, "volume": 0.5},
        {"description": "Chrome", "name": "chrome", "isSink": False, "isStream": True, "volume": 0.8,
         "properties": {"application.name": "Google Chrome", "application.icon-name": "google-chrome"}},
        {"description": "Spotify", "name": "spotify", "isSink": False, "isStream": True, "volume": 0.45, "muted": True,
         "properties": {"application.name": "Spotify", "application.icon-name": "spotify-client"}},
    ], open(os.path.join(tmp, "audio.json"), "w"))
    wp = os.path.join(ROOT, "system_files/usr/share/wallpapers")
    pick = None
    for dirpath, _, files in os.walk(wp):
        for f in sorted(files):
            if f.startswith("3440x1440") and "Shore" in dirpath:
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
