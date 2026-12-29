#!/usr/bin/env python3
"""Test stand-in for build_files/vertex-browser/main.cpp (vertex-browser-host),
using PySide6, so Alloy Browser's QML can be run and screenshotted without
building the C++ host. Same `Host` object and properties.

Extra, for tests only:
  VERTEX_TEST_STEPS  JSON list of [ms_after_start, "javascript"], run with the
                     first window as `this` (so `tab`, `newTab(...)`, `menu` work).
                     A step "shot:PATH" saves a screenshot of the window instead.
  VERTEX_TEST_QUIT   ms after start to quit.
"""
import json
import os
import random
import string
import sys

from PySide6.QtWebEngineQuick import QtWebEngineQuick

flags = os.environ.get("QTWEBENGINE_CHROMIUM_FLAGS", "")
os.environ["QTWEBENGINE_CHROMIUM_FLAGS"] = (flags + " --enable-blink-features=MiddleClickAutoscroll").strip()
QtWebEngineQuick.initialize()

from PySide6.QtCore import QObject, Property, QDateTime, QProcess, QStandardPaths, QTimer, QUrl, Signal, Slot  # noqa: E402
from PySide6.QtGui import QGuiApplication  # noqa: E402
from PySide6.QtNetwork import QNetworkCookie  # noqa: E402
from PySide6.QtQml import QQmlApplicationEngine, QQmlExpression  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def data_home():
    return os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"), "facet", "browser")


class Host(QObject):
    adBlocked = Signal(str, int)
    finished = Signal(int, str)
    openRequested = Signal(list, bool)

    def __init__(self, urls, priv):
        super().__init__()
        self._urls = urls
        self._priv = priv
        self._n = 0
        self._procs = {}

    @Property(str, constant=True)
    def dataDir(self):
        return data_home()

    @Property(str, constant=True)
    def cacheDir(self):
        return os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "facet", "browser")

    @Property(str, constant=True)
    def downloadsDir(self):
        return os.environ.get("VERTEX_DOWNLOADS") or QStandardPaths.writableLocation(QStandardPaths.DownloadLocation)

    @Property(list, constant=True)
    def startUrls(self):
        return self._urls

    @Property(bool, constant=True)
    def startPrivate(self):
        return self._priv

    @Slot(str, result=str)
    def env(self, name):
        return os.environ.get(name, "")

    @Slot(list, str, result=int)
    def call(self, args, inp):
        self._n += 1
        i = self._n
        p = QProcess(self)
        helper = os.environ.get("VERTEX_BROWSER_HELPER", os.path.join(ROOT, "system_files/usr/libexec/facet/browser.py"))
        self._procs[i] = p

        def done(*_):
            out = bytes(p.readAllStandardOutput()).decode("utf-8", "replace")
            err = bytes(p.readAllStandardError()).decode("utf-8", "replace")
            if err:
                sys.stderr.write("helper: " + err)
            self.finished.emit(i, out)
            self._procs.pop(i, None)
        p.finished.connect(done)
        p.start(sys.executable, ["-I", helper] + list(args))
        if inp:
            p.write(inp.encode())
        p.closeWriteChannel()
        return i

    # the ad blocker itself is C++; these are enough for the shield and Settings
    _ads_on = True

    @Slot(QObject)
    def adblockAttach(self, profile):
        pass

    @Slot(bool)
    def adblockSetEnabled(self, on):
        self._ads_on = on

    @Slot(result=bool)
    def adblockEnabled(self):
        return self._ads_on

    @Slot(list)
    def adblockSetAllowed(self, sites):
        pass

    @Slot(str, result=int)
    def adblockCount(self, url):
        return 3

    @Slot(str, result=str)
    def adblockSite(self, url):
        h = QUrl(url).host().lower()
        return h[4:] if h.startswith("www.") else h

    @Slot(result=int)
    def adblockListSize(self):
        return 100

    @Slot(str, str, result=str)
    def freePath(self, folder, name):
        stem, ext = os.path.splitext(name)
        path, n = os.path.join(folder, name), 2
        while os.path.lexists(path):
            path = os.path.join(folder, "%s (%d)%s" % (stem, n, ext))
            n += 1
        return path

    @Slot(QObject, str, result=int)
    def importCookies(self, profile, data):
        store = profile.cookieStore()
        n = 0
        for c in json.loads(data):
            k = QNetworkCookie(c["name"].encode(), c["value"].encode())
            dom = c["domain"]
            if dom.startswith("."):
                k.setDomain(dom)
            k.setPath(c.get("path") or "/")
            k.setSecure(bool(c.get("secure")))
            k.setHttpOnly(bool(c.get("httpOnly")))
            if c.get("expires"):
                k.setExpirationDate(QDateTime.fromMSecsSinceEpoch(int(c["expires"])))
            origin = QUrl(("https://" if k.isSecure() else "http://") + dom.lstrip(".") + k.path())
            store.setCookie(k, origin)
            n += 1
        return n

    @Slot(QObject)
    def clearCookies(self, profile):
        profile.cookieStore().deleteAllCookies()

    @Slot(str)
    def copy(self, text):
        QGuiApplication.clipboard().setText(text)

    @Slot(str)
    def copySecret(self, text):
        self.copy(text)

    @Slot(result=str)
    def paste(self):
        return QGuiApplication.clipboard().text()

    @Slot(result=str)
    def randomToken(self):
        return "".join(random.SystemRandom().choice(string.ascii_letters + string.digits) for _ in range(28))


def main():
    args = [a for a in sys.argv[1:]]
    priv = "--private" in args
    urls = [a for a in args if not a.startswith("--")]
    app = QGuiApplication(sys.argv[:1])
    app.setApplicationName("Alloy Browser")
    app.setOrganizationName("Alloy")
    os.makedirs(data_home(), exist_ok=True)
    host = Host(urls, priv)
    host.setParent(app)
    engine = QQmlApplicationEngine()
    engine.setOfflineStoragePath(data_home())
    engine.rootContext().setContextProperty("Host", host)
    # Prism.qml is copied in from the shell at image build time (build.sh); do the same here.
    prism = os.path.join(ROOT, "system_files/usr/share/vertex/browser/Prism.qml")
    if not os.path.exists(prism):
        import shutil
        shutil.copyfile(os.path.join(ROOT, "system_files/usr/share/vertex/quickshell/facet/Prism.qml"), prism)
    line = os.path.join(ROOT, "system_files/usr/share/vertex/browser/HaloLine.qml")         # 5.0: the same
    if not os.path.exists(line):
        import shutil
        shutil.copyfile(os.path.join(ROOT, "system_files/usr/share/vertex/quickshell/facet/HaloLine.qml"), line)
    for f in ("Shapes.js", "SlantBox.qml", "Grain.qml", "grain.frag.qsb"):          # Alloy: its icons and plates
        import shutil
        shutil.copyfile(os.path.join(ROOT, "system_files/usr/share/vertex/quickshell/facet", f), os.path.join(ROOT, "system_files/usr/share/vertex/browser", f))
    qml = os.environ.get("VERTEX_BROWSER_QML", os.path.join(ROOT, "system_files/usr/share/vertex/browser/Browser.qml"))
    engine.load(QUrl.fromLocalFile(qml))
    if not engine.rootObjects():
        sys.exit(1)
    root = engine.rootObjects()[0]

    def first_window():
        ws = root.property("windows")
        if hasattr(ws, "property"):
            w = ws.property(0)
            return w.toQObject() if w is not None and w.isQObject() else None
        return ws[0] if ws else None

    steps = json.loads(os.environ.get("VERTEX_TEST_STEPS", "[]"))
    keep = []
    for ms, code in steps:
        def run(code=code):
            w = first_window()
            if code.startswith("shot:"):
                path = code[5:]
                code = "contentItem.grabToImage(function (r) { r.saveToFile(%s); console.log('shot " % json.dumps(path) + path + "'); })"
            ctx = engine.contextForObject(w)
            e = QQmlExpression(ctx, w, code)
            v = e.evaluate()
            if e.hasError():
                print("STEP ERROR", code[:80], e.error().toString(), flush=True)
            elif v[0] is not None and os.environ.get("VERTEX_TEST_ECHO"):
                print("STEP", code[:60], "=>", v[0], flush=True)
        t = QTimer()
        t.setSingleShot(True)
        t.timeout.connect(run)
        t.start(int(ms))
        keep.append(t)
    q = os.environ.get("VERTEX_TEST_QUIT")
    if q:
        QTimer.singleShot(int(q), app.quit)
    code = app.exec()
    del engine
    sys.exit(code)


if __name__ == "__main__":
    main()
