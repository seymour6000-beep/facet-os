#!/usr/bin/python3 -I
"""Vertex's own Open and Save windows (5.1).

  pick.py serve        the desktop's file window service (org.freedesktop.impl.portal.FileChooser).
                       Apps such as Chrome ask for a file window, and Vertex's opens.
  pick.py [--title T] --getopenfilename [START] [FILTER]
  pick.py [--title T] --getsavefilename [START] [FILTER]
                       the same window for Vertex's own apps (kdialog's options): prints the
                       file you picked. Ends with 1 if you cancelled.

The window itself is Picker.qml, a program of its own: what's asked goes in a small
private file, what you picked comes back in another. If it can't open or stops
halfway, KDE's file window is used instead, so an app is never left without one.
"""
import fnmatch
import json
import mimetypes
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
from urllib.parse import quote

QML = os.environ.get("VERTEX_PICKER_QML", "/usr/share/vertex/quickshell/facet-files/PickerShell.qml")
GLOBS2 = "/usr/share/mime/globs2"
NAME = "org.freedesktop.impl.portal.desktop.vertex"
KDE = "org.freedesktop.impl.portal.desktop.kde"
PATH = "/org/freedesktop/portal/desktop"
IFACE = "org.freedesktop.impl.portal.FileChooser"
MAX_GLOBS = 400


def state_dir():
    return os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "facet")


def state(name):
    try:
        with open(os.path.join(state_dir(), name), encoding="utf-8") as f:
            return f.read(64).strip()
    except (OSError, UnicodeDecodeError):
        return ""


def note(t):
    """Why KDE's window opened instead, for a bug report (no file names in it)."""
    try:
        os.makedirs(state_dir(), exist_ok=True)
        with open(os.path.join(state_dir(), "picker-problem"), "w", encoding="utf-8") as f:
            f.write(re.sub(re.escape(os.path.expanduser("~")) + r"\S*", "~", t))
    except OSError:
        pass


# ---- what kinds of file ----
def globs_for(mime, table=[]):
    """image/png -> ["*.png"]; image/* -> every picture."""
    if not table:
        try:
            with open(GLOBS2, encoding="utf-8") as f:
                for line in f:
                    p = line.rstrip("\n").split(":")
                    if len(p) >= 3 and not line.startswith("#"):
                        table.append((p[1], p[2]))
        except (OSError, UnicodeDecodeError):
            pass
    if mime in ("*/*", "application/octet-stream", "all/all"):
        return ["*"]
    out = []
    for m, g in table:
        if fnmatch.fnmatchcase(m, mime) and g not in out:
            out.append(g)
    return out


def clean_filter(name, rules):
    """(name, [(0, glob) | (1, mime)]) -> {name, globs}. Nothing that can be shown as a
    pattern means every file, never an empty window."""
    globs = []
    for kind, what in rules:
        for g in ([str(what)] if int(kind) == 0 else globs_for(str(what))):
            if g and g not in globs:
                globs.append(g)
    if not globs or "*" in globs or "*.*" in globs:
        globs = ["*"]
    ext = ""                                    # what a name without an ending gets
    if len(rules) >= 1 and int(rules[0][0]) == 0:
        m = re.match(r"^\*(\.[A-Za-z0-9][A-Za-z0-9.]*)$", str(rules[0][1]))
        ext = m.group(1) if m else ""
    elif len(rules) == 1 and "*" not in str(rules[0][1]):
        ext = mimetypes.guess_extension(str(rules[0][1])) or ""
    if globs == ["*"] or "*" + ext not in globs:
        ext = ""
    return {"name": str(name) or ", ".join(globs[:4]), "globs": globs[:MAX_GLOBS], "ext": ext}


def plain_label(s):
    """GTK and Qt mark a shortcut letter in a button's name ("_Open", "&Open")."""
    s = re.sub(r"(^|\s)_(\w)", r"\1\2", str(s))
    return re.sub(r"&(.)", r"\1", s).strip()


def app_name(app_id):
    """com.google.Chrome -> Google Chrome, from its launcher."""
    if not app_id or "/" in app_id:
        return ""
    dirs = [os.path.expanduser("~/.local/share")] + (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share:/var/lib/flatpak/exports/share").split(":")
    for d in dirs:
        try:
            with open(os.path.join(d, "applications", app_id + ".desktop"), encoding="utf-8") as f:
                for line in f:
                    if line.startswith("Name="):
                        return line[5:].strip()[:60]
        except (OSError, UnicodeDecodeError):
            continue
    return ""


# ---- the window ----
class Ask:
    """One question to you: opens the window and waits (in run) for the answer."""

    def __init__(self, req):
        self.req = req
        self.proc = None
        self.closed = False
        self.lock = threading.Lock()

    def close(self):
        with self.lock:
            self.closed = True
            if self.proc and self.proc.poll() is None:
                self.proc.terminate()

    def run(self):
        """The answer: {"ok": True, paths, filter, choices}, {"ok": False} if you cancelled,
        or None if the window didn't work."""
        if not shutil.which("qs") or not os.path.isfile(QML):
            return None
        run = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "/run/user/%d" % os.getuid(), "facet")
        try:
            os.makedirs(run, mode=0o700, exist_ok=True)
            box = tempfile.mkdtemp(prefix="pick-", dir=run)
        except OSError:
            return None
        try:
            with open(os.path.join(box, "ask.json"), "w", encoding="utf-8") as f:
                json.dump(self.req, f)
            answer = os.path.join(box, "answer.json")
            open(answer, "w").close()
            env = dict(os.environ, VERTEX_PICK=box, QS_APP_ID="vertex-picker", QT_QPA_PLATFORM="wayland", QT_QPA_PLATFORMTHEME="kde",
                       QT_WAYLAND_DECORATION="vertex", VERTEX_COMPOSITOR="niri",
                       VERTEX_CORNER_STYLE=re.sub(r"[^a-z]", "", state("corner-style")) or ("round" if os.path.exists(os.path.join(state_dir(), "round-corners")) else "halo"),
                       FACET_REDUCE_MOTION="1" if os.path.exists(os.path.join(state_dir(), "reduce-motion")) else "0")
            log = open(os.path.join(box, "log"), "w+", encoding="utf-8", errors="replace")
            with self.lock:
                if self.closed:
                    return {"ok": False}
                self.proc = subprocess.Popen(["qs", "-p", QML], env=env, stdin=subprocess.DEVNULL, stdout=log, stderr=log)
            self.proc.wait()
            if self.closed:
                return {"ok": False}
            try:
                with open(answer, encoding="utf-8") as f:
                    a = json.load(f)
            except (OSError, ValueError):
                log.seek(0)
                note("the window stopped without an answer (code %s): %s" % (self.proc.returncode, log.read()[-1500:]))
                return None
            return self.check(a)
        except OSError:
            return None
        finally:
            shutil.rmtree(box, ignore_errors=True)

    def check(self, a):
        if not isinstance(a, dict):
            return None
        if a.get("ok") is not True:
            return {"ok": False}
        paths = [os.path.normpath(p) for p in a.get("paths") or [] if isinstance(p, str) and p.startswith("/") and "\0" not in p]
        if not paths:
            return {"ok": False}
        try:        # start there next time
            os.makedirs(state_dir(), exist_ok=True)
            d = paths[0] if self.req["mode"] in ("folder", "files") else os.path.dirname(paths[0])
            with open(os.path.join(state_dir(), "picker-folder"), "w", encoding="utf-8") as f:
                f.write(d)
        except (OSError, UnicodeEncodeError):
            pass
        n = a.get("filter")
        choices = a.get("choices")
        return {"ok": True, "paths": paths if self.req.get("multiple") else paths[:1],
                "filter": n if isinstance(n, int) and 0 <= n < len(self.req["filters"]) else -1,
                "choices": {str(k): str(v) for k, v in choices.items()} if isinstance(choices, dict) else {}}


def start_folder(folder):
    if folder and os.path.isdir(folder):
        return os.path.abspath(folder)
    try:
        with open(os.path.join(state_dir(), "picker-folder"), encoding="utf-8") as f:
            last = f.read(4096)
        if last.startswith("/") and os.path.isdir(last):
            return last
    except (OSError, UnicodeDecodeError, ValueError):
        pass
    return os.path.expanduser("~")


def question(mode, title="", accept="", folder="", name="", multiple=False, filters=(), current=-1, choices=(), app="", files=()):
    fs = list(filters)
    return {"mode": mode, "title": title[:200], "accept": accept[:40], "folder": start_folder(folder), "name": os.path.basename(name), "multiple": bool(multiple),
            "filters": fs, "filter": current if 0 <= current < len(fs) else (0 if fs else -1), "choices": list(choices), "app": app, "files": list(files)}


# ---- the service ----
def text(ay):
    """A path as the desktop sends it: bytes with a 0 at the end."""
    return os.fsdecode(bytes(bytearray(int(b) for b in ay)).split(b"\0")[0])


def from_portal(method, app_id, title, o):
    """What the app asked, as the window wants it."""
    raw = [(str(n), [(int(k), str(v)) for k, v in rules]) for n, rules in (o.get("filters") or [])]
    now = o.get("current_filter")
    current = -1
    if now is not None:
        now = (str(now[0]), [(int(k), str(v)) for k, v in now[1]])
        if now not in raw:
            raw = raw + [now] if raw else [now]
        current = raw.index(now)
    folder = text(o["current_folder"]) if o.get("current_folder") else ""
    name = str(o.get("current_name") or "")
    if o.get("current_file"):
        f = text(o["current_file"])
        folder, name = os.path.dirname(f) or folder, os.path.basename(f) or name
    mode = "save" if method == "SaveFile" else "files" if method == "SaveFiles" else "folder" if o.get("directory") else "open"
    choices = [{"id": str(i), "label": plain_label(l), "options": [[str(a), plain_label(b)] for a, b in opts], "value": str(v)} for i, l, opts, v in (o.get("choices") or [])]
    q = question(mode, str(title), plain_label(o.get("accept_label") or ""), folder, name,
                 bool(o.get("multiple")) and mode in ("open", "folder"), [clean_filter(n, r) for n, r in raw], current, choices, app_name(str(app_id)),
                 [os.path.basename(text(f)) for f in (o.get("files") or [])])
    return q, raw


def free_name(folder, name, taken):
    """name, or "name (2)"… when it's there already."""
    stem, ext = os.path.splitext(name)
    n, i = name, 2
    while os.path.lexists(os.path.join(folder, n)) or n in taken:
        n = "%s (%d)%s" % (stem, i, ext)
        i += 1
    return n


def uri(p):
    return "file://" + quote(p.encode("utf-8", "surrogateescape"))


def serve():
    import dbus
    import dbus.mainloop.glib
    import dbus.service
    from gi.repository import GLib

    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    bus = dbus.SessionBus()
    loop = GLib.MainLoop()
    busy = {"n": 0}

    class Handle(dbus.service.Object):
        """The app can take its question back (its window closed)."""

        def __init__(self, path, ask):
            super().__init__(bus, path)
            self.ask = ask
            self.kde = False

        @dbus.service.method("org.freedesktop.impl.portal.Request", in_signature="", out_signature="")
        def Close(self):
            self.ask.close()
            if self.kde:
                bus.call_async(KDE, self.__dbus_object_path__, "org.freedesktop.impl.portal.Request", "Close", "", (), lambda *a: None, lambda *a: None)

    class Service(dbus.service.Object):
        def go(self, method, args, done, failed):
            handle, app_id, _parent, title, options = args
            try:
                q, raw = from_portal(method, app_id, title, options)
            except (TypeError, ValueError, KeyError, IndexError) as e:
                failed(dbus.DBusException(str(e), name="org.freedesktop.DBus.Error.InvalidArgs"))
                return
            ask = Ask(q)
            h = Handle(handle, ask)
            busy["n"] += 1

            def end(code, results):
                busy["n"] -= 1
                try:
                    h.remove_from_connection()
                except LookupError:
                    pass
                done(dbus.UInt32(code), dbus.Dictionary(results, signature="sv"))

            def answered(a):
                try:
                    reply(a)
                except Exception as e:          # an app must always get an answer
                    print("pick: %r" % e, file=sys.stderr)
                    end(2, {})
                return False

            def work():
                try:
                    a = ask.run()
                except Exception as e:
                    print("pick: %r" % e, file=sys.stderr)
                    a = None
                GLib.idle_add(answered, a)

            def reply(a):
                if a is None:           # the window didn't work: KDE's, with the very same question
                    h.kde = True
                    bus.call_async(KDE, PATH, IFACE, method, "osssa{sv}", args, end, lambda e: end(2, {}), timeout=3600 * 24)
                    return
                if not a["ok"]:
                    end(1, {})
                    return
                paths = a["paths"]
                if q["mode"] == "files":
                    taken = []
                    for n in q["files"]:
                        taken.append(free_name(paths[0], n, taken))
                    paths = [os.path.join(paths[0], n) for n in taken]
                r = {"uris": dbus.Array([uri(p) for p in paths], signature="s"),
                     "choices": dbus.Array([(c["id"], a["choices"].get(c["id"], c["value"])) for c in q["choices"]], signature="(ss)")}
                if a["filter"] >= 0:
                    n, rules = raw[a["filter"]]
                    r["current_filter"] = dbus.Struct((n, dbus.Array([dbus.Struct((dbus.UInt32(k), v)) for k, v in rules], signature="(us)")), signature="sa(us)")
                if method == "OpenFile":
                    r["writable"] = dbus.Boolean(True)
                end(0, r)

            threading.Thread(target=work, daemon=True).start()

        @dbus.service.method(IFACE, in_signature="osssa{sv}", out_signature="ua{sv}", async_callbacks=("done", "failed"))
        def OpenFile(self, handle, app_id, parent_window, title, options, done, failed):
            self.go("OpenFile", (handle, app_id, parent_window, title, options), done, failed)

        @dbus.service.method(IFACE, in_signature="osssa{sv}", out_signature="ua{sv}", async_callbacks=("done", "failed"))
        def SaveFile(self, handle, app_id, parent_window, title, options, done, failed):
            self.go("SaveFile", (handle, app_id, parent_window, title, options), done, failed)

        @dbus.service.method(IFACE, in_signature="osssa{sv}", out_signature="ua{sv}", async_callbacks=("done", "failed"))
        def SaveFiles(self, handle, app_id, parent_window, title, options, done, failed):
            self.go("SaveFiles", (handle, app_id, parent_window, title, options), done, failed)

    Service(bus, PATH)
    keep = dbus.service.BusName(NAME, bus, do_not_queue=True)       # noqa: F841 (held while we run)
    loop.run()


# ---- Vertex's own apps ----
def cli(argv):
    title, mode, rest = "", "", []
    args = list(argv)
    while args:
        a = args.pop(0)
        if a == "--title" and args:
            title = args.pop(0)
        elif a in ("--getopenfilename", "--getsavefilename", "--getexistingdirectory"):
            mode = {"--getopenfilename": "open", "--getsavefilename": "save", "--getexistingdirectory": "folder"}[a]
        else:
            rest.append(a)
    if not mode or len(rest) > 2:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    start = os.path.expanduser(rest[0]) if rest else ""
    folder, name = (start, "") if os.path.isdir(start) else (os.path.dirname(start), os.path.basename(start))
    filters = []
    for line in (rest[1].split("\n") if len(rest) > 1 else []):
        globs, _, label = line.partition("|")
        filters.append(clean_filter(label, [(0, g) for g in globs.split()]))
    a = Ask(question(mode, title, "", folder, name, False, filters)).run()
    if a is None:
        k = shutil.which("kdialog")
        return subprocess.run([k] + list(argv), env=dict(os.environ, PLASMA_INTEGRATION_USE_PORTAL="0")).returncode if k else 1     # (or it would ask us again)
    if not a["ok"]:
        return 1
    print(a["paths"][0])
    return 0


if __name__ == "__main__":
    sys.exit(serve() if sys.argv[1:] == ["serve"] else cli(sys.argv[1:]))
