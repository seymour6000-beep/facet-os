"""5.1.0: Vertex's Open and Save windows (pick.py, through a real desktop portal when there
is one), the password window and the mouse pointer."""
import importlib.util
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import textwrap
import unittest

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
SYS = os.path.join(ROOT, "system_files")
PICK = os.path.join(SYS, "usr/libexec/facet/pick.py")
QS = os.path.join(SYS, "usr/share/vertex/quickshell")


def read(*p):
    with open(os.path.join(SYS, *p), encoding="utf-8") as f:
        return f.read()


def load(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


pick = load(PICK, "pick")


def gi_python():
    for p in ("python3", "python3.12", "python3.11", "python3.13", "python3.14"):
        w = shutil.which(p)
        if w and subprocess.run([w, "-c", "import dbus, dbus.service; from gi.repository import GLib"], capture_output=True).returncode == 0:
            return w
    return None


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.home, self.bin, self.run_ = (os.path.join(self.tmp, d) for d in ("home", "bin", "run"))
        for d in (self.home, self.bin, self.run_, self.home + "/Documents"):
            os.makedirs(d)
        os.chmod(self.run_, 0o700)
        self.qml = os.path.join(self.tmp, "PickerShell.qml")
        open(self.qml, "w").close()
        self.env = {"PATH": self.bin + ":" + os.environ["PATH"], "HOME": self.home, "XDG_RUNTIME_DIR": self.run_, "XDG_STATE_HOME": self.home + "/state",
                    "VERTEX_PICKER_QML": self.qml, "LANG": "C.UTF-8"}

    def qs(self, body):
        """A stand-in for the window: python with `ask` and `answer(…)`."""
        p = os.path.join(self.bin, "qs")
        with open(p, "w") as f:
            f.write("#!%s\nimport json, os, sys, time\nbox = os.environ['VERTEX_PICK']\nask = json.load(open(box + '/ask.json'))\nopen(%r, 'a').write(json.dumps(ask) + '\\n')\n"
                    "def answer(a): open(box + '/answer.json', 'w').write(json.dumps(a))\n%s\n" % (sys.executable, self.tmp + "/asked", textwrap.dedent(body)))
        os.chmod(p, 0o755)

    def asked(self):
        with open(self.tmp + "/asked") as f:
            return [json.loads(line) for line in f]


class Filters(Base):
    def test_globs_and_mime(self):
        self.assertEqual(pick.clean_filter("Text", [(0, "*.txt"), (0, "*.md")]), {"name": "Text", "globs": ["*.txt", "*.md"], "ext": ".txt"})
        self.assertEqual(pick.clean_filter("All", [(0, "*.txt"), (0, "*")])["globs"], ["*"])
        if os.path.exists(pick.GLOBS2):
            self.assertIn("*.png", pick.clean_filter("Pictures", [(1, "image/*")])["globs"])
            self.assertIn("*.pdf", pick.clean_filter("PDF", [(1, "application/pdf")])["globs"])
        # a kind nobody knows shows every file, not an empty window
        self.assertEqual(pick.clean_filter("?", [(1, "application/x-nobody-knows")])["globs"], ["*"])

    def test_the_ending_a_name_gets(self):
        ext = lambda *rules: pick.clean_filter("x", list(rules))["ext"]
        if os.path.exists(pick.GLOBS2):
            self.assertEqual(ext((1, "image/jpeg")), ".jpg")
            self.assertEqual(ext((1, "video/mp4")), ".mp4")
        self.assertEqual(ext((1, "image/*")), "", "any picture: no guessing")
        self.assertEqual(ext((1, "image/png"), (1, "image/jpeg")), "")
        self.assertEqual(ext((0, "*")), "")
        self.assertEqual(ext((0, "*.[jJ][pP][gG]")), "")

    def test_labels(self):
        self.assertEqual(pick.plain_label("_Open"), "Open")
        self.assertEqual(pick.plain_label("&Save"), "Save")
        self.assertEqual(pick.plain_label("my_file"), "my_file")
        self.assertEqual(pick.plain_label("Save && close"), "Save & close")


class Cli(Base):
    def cli(self, *args):
        return subprocess.run([sys.executable, PICK, *args], env=self.env, capture_output=True, text=True, timeout=30)

    def test_open(self):
        f = self.home + "/Documents/a b.txt"
        self.qs("answer({'ok': True, 'paths': [%r], 'filter': 0, 'choices': {}})" % f)
        r = self.cli("--title", "Vertex Write", "--getopenfilename", self.home + "/Documents", "*.txt *.odt|Documents\n*.txt|Plain text")
        self.assertEqual((r.returncode, r.stdout), (0, f + "\n"))
        a = self.asked()[0]
        self.assertEqual((a["mode"], a["title"], a["folder"], a["filters"][0]), ("open", "Vertex Write", self.home + "/Documents", {"name": "Documents", "globs": ["*.txt", "*.odt"], "ext": ".txt"}))
        self.assertEqual(os.listdir(self.run_ + "/facet"), [], "the private folder is gone afterwards")

    def test_save_and_cancel(self):
        self.qs("answer({'ok': False})")
        r = self.cli("--getsavefilename", self.home + "/Documents/song.bbox", "*.bbox|BandBox song (*.bbox)")
        self.assertEqual((r.returncode, r.stdout), (1, ""))
        self.assertEqual((self.asked()[0]["mode"], self.asked()[0]["name"]), ("save", "song.bbox"))

    def test_remembers_the_folder(self):
        f = self.home + "/Documents/x"
        self.qs("answer({'ok': True, 'paths': [%r]})" % f)
        self.cli("--getopenfilename")
        self.cli("--getopenfilename")
        self.assertEqual([a["folder"] for a in self.asked()], [self.home, self.home + "/Documents"])

    def test_falls_back_to_kdialog(self):
        for body in ("sys.exit(1)", "answer('nonsense')"):          # crashed, or an answer that makes no sense
            self.qs(body)
            with open(self.bin + "/kdialog", "w") as f:
                f.write('#!/bin/sh\necho "kde $PLASMA_INTEGRATION_USE_PORTAL $*"\n')
            os.chmod(self.bin + "/kdialog", 0o755)
            r = self.cli("--title", "T", "--getopenfilename", "/tmp")
            self.assertEqual((r.returncode, r.stdout.strip()), (0, "kde 0 --title T --getopenfilename /tmp"))

    def test_only_full_paths_come_back(self):
        self.qs("answer({'ok': True, 'paths': ['relative', 7]})")
        self.assertEqual(self.cli("--getopenfilename").returncode, 1)


GI = gi_python()
XDP = next((p for p in ("/usr/libexec/xdg-desktop-portal", "/usr/lib/xdg-desktop-portal") if os.path.exists(p)), None)
CLIENT = r'''
import dbus, dbus.mainloop.glib, json, os, sys
from gi.repository import GLib
dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
loop = GLib.MainLoop()
method, title, opts, close = sys.argv[1], sys.argv[2], eval(sys.argv[3]), len(sys.argv) > 4
got = {}
def response(code, results):
    got.update(code=int(code), uris=[str(u) for u in results.get("uris", [])], choices=[[str(a), str(b)] for a, b in results.get("choices", [])],
               filter=str(results["current_filter"][0]) if "current_filter" in results else None)
    loop.quit()
opts["handle_token"] = "t1"
path = "/org/freedesktop/portal/desktop/request/%s/t1" % bus.get_unique_name()[1:].replace(".", "_")
bus.add_signal_receiver(response, "Response", "org.freedesktop.portal.Request", None, path)
obj = dbus.Interface(bus.get_object("org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop"), "org.freedesktop.portal.FileChooser")
getattr(obj, method)("", title, dbus.Dictionary(opts, signature="sv"))
if close:
    def shut():
        dbus.Interface(bus.get_object("org.freedesktop.portal.Desktop", path), "org.freedesktop.portal.Request").Close()
        GLib.timeout_add(1500, loop.quit)
    GLib.timeout_add(1500, shut)
GLib.timeout_add(20000, loop.quit)
loop.run()
print(json.dumps(got))
'''
KDE = r'''
import dbus, dbus.mainloop.glib, dbus.service, sys
from gi.repository import GLib
dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
class S(dbus.service.Object):
    @dbus.service.method("org.freedesktop.impl.portal.FileChooser", in_signature="osssa{sv}", out_signature="ua{sv}")
    def OpenFile(self, h, a, p, t, o):
        return dbus.UInt32(0), dbus.Dictionary({"uris": dbus.Array(["file:///kde/" + str(t) + "/" + str(o["filters"][0][0])], signature="s")}, signature="sv")
S(bus, "/org/freedesktop/portal/desktop")
n = dbus.service.BusName("org.freedesktop.impl.portal.desktop.kde", bus)
GLib.MainLoop().run()
'''


@unittest.skipUnless(GI and XDP and shutil.which("dbus-run-session"), "needs dbus-python, a portal and dbus-run-session")
class Portal(Base):
    """An app asks the real xdg-desktop-portal, which asks pick.py."""

    def ask(self, method, title, opts, close=False):
        share = self.tmp + "/share"
        os.makedirs(share + "/xdg-desktop-portal/portals", exist_ok=True)
        os.makedirs(share + "/dbus-1/services", exist_ok=True)
        shutil.copy(SYS + "/usr/share/xdg-desktop-portal/portals/vertex.portal", share + "/xdg-desktop-portal/portals/")
        with open(share + "/xdg-desktop-portal/portals/kde.portal", "w") as f:
            f.write("[portal]\nDBusName=org.freedesktop.impl.portal.desktop.kde\nInterfaces=org.freedesktop.impl.portal.FileChooser;\nUseIn=KDE\n")
        conf = self.home + "/.config/xdg-desktop-portal"
        os.makedirs(conf, exist_ok=True)
        shutil.copy(SYS + "/etc/xdg-desktop-portal/niri-portals.conf", conf)
        for n, c in (("client.py", CLIENT), ("kde.py", KDE)):
            with open(os.path.join(self.tmp, n), "w") as f:
                f.write(c)
        with open(self.tmp + "/go.sh", "w") as f:
            f.write('cd "%s"\n"$GI" kde.py & k=$!\n"$GI" "%s" serve 2>pick.log & p=$!\nsleep 1\n"$XDP" >xdp.log 2>&1 & x=$!\nsleep 1.5\n"$GI" client.py "$@"\nkill $k $p $x\n' % (self.tmp, PICK))
        env = dict(self.env, GI=GI, XDP=XDP, XDG_CURRENT_DESKTOP="niri:Vertex", XDG_DATA_DIRS=share + ":/usr/share", XDG_CONFIG_HOME=self.home + "/.config",
                   XDG_DESKTOP_PORTAL_DIR=share + "/xdg-desktop-portal/portals")
        r = subprocess.run(["dbus-run-session", "--", "bash", self.tmp + "/go.sh", method, title, repr(opts)] + (["close"] if close else []), env=env, capture_output=True, text=True, timeout=60)
        with open(self.tmp + "/pick.log") as f:
            log = f.read()
        self.assertNotIn("Traceback", log)
        lines = [line for line in r.stdout.splitlines() if line.startswith("{")]
        self.assertTrue(lines, r.stdout + r.stderr + log + open(self.tmp + "/xdp.log").read())
        return json.loads(lines[-1])

    F = "{'filters': dbus.Array([('Pictures', [(dbus.UInt32(0), '*.png'), (dbus.UInt32(1), 'image/jpeg')]), ('All files', [(dbus.UInt32(0), '*')])], signature='(sa(us))'), %s}"

    def ask_(self, method, title, extra="", close=False):
        # (dbus types have to be made in the client, so the options travel as source)
        class Src(str):
            def __repr__(self):
                return str(self)
        return self.ask(method, title, Src(self.F % extra), close)

    def test_open_several(self):
        for n in ("é 1.png", "b#2.png"):
            open(self.home + "/Documents/" + n, "w").close()
        self.qs("answer({'ok': True, 'paths': [ask['folder'] + '/é 1.png', ask['folder'] + '/b#2.png'], 'filter': 1, 'choices': {'enc': 'w'}})")
        a = self.ask_("OpenFile", "Attach", "'multiple': True, 'current_folder': dbus.ByteArray(%r), 'choices': dbus.Array([('enc', 'Encoding', [('u', 'UTF-8'), ('w', 'Windows')], 'u')], signature='(ssa(ss)s)')"
                      % (self.home.encode() + b"/Documents\0"))
        self.assertEqual(a["code"], 0)
        self.assertEqual(a["uris"], ["file://" + self.home + "/Documents/%C3%A9%201.png", "file://" + self.home + "/Documents/b%232.png"])
        self.assertEqual(a["filter"], "All files")
        self.assertEqual(a["choices"], [["enc", "w"]])
        q = self.asked()[0]
        self.assertEqual((q["mode"], q["title"], q["multiple"], q["folder"]), ("open", "Attach", True, self.home + "/Documents"))
        self.assertEqual(q["choices"], [{"id": "enc", "label": "Encoding", "options": [["u", "UTF-8"], ["w", "Windows"]], "value": "u"}])
        self.assertIn("*.jpg", q["filters"][0]["globs"])

    def test_save_with_a_name(self):
        self.qs("answer({'ok': True, 'paths': [ask['folder'] + '/' + ask['name']], 'filter': 0})")
        a = self.ask_("SaveFile", "Save", "'current_name': 'plans.png', 'current_folder': dbus.ByteArray(%r)" % (self.home.encode() + b"\0"))
        self.assertEqual((a["code"], a["uris"]), (0, ["file://" + self.home + "/plans.png"]))

    def test_cancel(self):
        self.qs("answer({'ok': False})")
        self.assertEqual(self.ask_("OpenFile", "x")["code"], 1)

    def test_a_broken_window_means_kdes(self):
        self.qs("sys.exit(255)")
        a = self.ask_("OpenFile", "Attach")
        self.assertEqual((a["code"], a["uris"]), (0, ["file:///kde/Attach/Pictures"]))

    def test_the_app_takes_it_back(self):
        self.qs("open(%r, 'w').write(str(os.getpid()))\ntime.sleep(60)" % (self.tmp + "/pid"))
        self.ask_("OpenFile", "x", close=True)
        with open(self.tmp + "/pid") as f:
            pid = int(f.read())
        self.assertFalse(os.path.exists("/proc/%d/cmdline" % pid) and b"qs" in open("/proc/%d/cmdline" % pid, "rb").read(), "the window closes")


class What(Base):
    def what(self, p):
        r = subprocess.run([sys.executable, os.path.join(SYS, "usr/libexec/facet/files.py"), "what", p], capture_output=True, text=True, env=self.env)
        return json.loads(r.stdout)

    def test_what(self):
        d = self.home + "/Documents"
        open(d + "/a", "w").close()
        self.assertEqual({k: self.what(d + "/a")[k] for k in ("exists", "dir", "parent", "writable")}, {"exists": True, "dir": False, "parent": True, "writable": True})
        self.assertEqual({k: self.what(d)[k] for k in ("exists", "dir")}, {"exists": True, "dir": True})
        self.assertEqual({k: self.what(d + "/new")[k] for k in ("exists", "parent", "writable")}, {"exists": False, "parent": True, "writable": True})
        self.assertEqual({k: self.what(d + "/no/new")[k] for k in ("exists", "parent", "writable")}, {"exists": False, "parent": False, "writable": False})
        self.assertFalse(self.what(d + "/" + "x" * 300)["ok"])


class Wiring(unittest.TestCase):
    def test_portal_choice(self):
        c = read("etc/xdg-desktop-portal/niri-portals.conf")
        self.assertIn("org.freedesktop.impl.portal.FileChooser=vertex;kde;", c)
        self.assertIn("org.freedesktop.impl.portal.ScreenCast=gnome;", c)
        names = [read("usr/share/xdg-desktop-portal/portals/vertex.portal"), read("usr/share/dbus-1/services/org.freedesktop.impl.portal.desktop.vertex.service"), read("usr/lib/systemd/user/vertex-picker.service")]
        for n in names:
            self.assertIn(pick.NAME, n)

    def test_kde_apps_ask_the_portal(self):
        self.assertIn('PLASMA_INTEGRATION_USE_PORTAL "1"', read("usr/share/vertex/niri/config.kdl"))

    def test_nothing_calls_kdialog_first(self):
        for f in ("facet-write/Write.qml", "facet-bandbox/BandBox.qml"):
            with open(os.path.join(QS, f)) as h:
                self.assertNotIn('"kdialog"', h.read())

    def test_picker_never_quits_with_a_question_open(self):
        s = read("usr/share/vertex/quickshell/facet-files/Picker.qml")
        self.assertIn("onVisibleChanged: if (!visible && ready) cancel()", s)
        self.assertIn("textFormat: Text.PlainText", s)

    def test_picker_saves_where_you_picked(self):
        s = read("usr/share/vertex/quickshell/facet-files/Picker.qml")
        a = s[s.index("function accept()"):s.index("function look(")]
        self.assertLess(a.index("if (isDirAt(i)) { go(sel[0]); return; }"), a.index('typed === ""'), "a picked folder is opened, whatever the name says")
        self.assertIn("look(sel[0], (p3, w3) => win.saveAt(p3, w3))", a)
        self.assertIn("!event.isAutoRepeat && Date.now() - win.askedAt > 700", s, "holding Enter never replaces a file")

    def test_one_password_question_at_a_time(self):
        s = read("usr/share/vertex/quickshell/facet/PasswordPrompt.qml")
        self.assertIn("if (root.current && !root.current.isCompleted) agent.flow.cancelAuthenticationRequest();", s)

    def test_password_window(self):
        s = read("usr/share/vertex/quickshell/facet/PasswordPrompt.qml")
        for bad in ("console.log", "setText", "writeFile"):
            self.assertNotIn(bad, s)
        self.assertGreaterEqual(s.count('pw.text = ""'), 4, "the password is cleared after use")
        shell = read("usr/share/vertex/quickshell/facet/shell.qml")
        self.assertIn('source: Qt.resolvedUrl("PasswordPrompt.qml")', shell, "by file name: the shell starts without it")
        self.assertIn("polkit-fallback", shell)
        self.assertNotIn("polkit-kde", read("usr/libexec/facet/niri-startup"), "two helpers would fight over the job")
        self.assertIn("polkit-kde-authentication-agent-1", read("usr/libexec/facet/polkit-fallback"))

    def test_pointers(self):
        d = os.path.join(SYS, "usr/share/icons/Vertex")
        for f in ("usr/share/vertex/niri/config.kdl", "usr/share/vertex/greeter/niri.kdl"):
            self.assertIn('xcursor-theme "Vertex"', read(f))
        self.assertIn("Inherits=breeze_cursors", read("usr/share/icons/Vertex/index.theme"))
        for n in "default left_ptr pointer hand2 text xterm wait watch progress left_ptr_watch grab grabbing move not-allowed crosshair help copy alias nwse-resize nesw-resize ns-resize ew-resize n-resize se-resize col-resize row-resize all-scroll zoom-in zoom-out".split():
            with open(os.path.join(d, "cursors", n), "rb") as f:
                b = f.read()
            magic, head, _, n_toc = struct.unpack("<4sIII", b[:16])
            self.assertEqual((magic, head), (b"Xcur", 16), n)
            sizes = set()
            for i in range(n_toc):
                t, size, at = struct.unpack("<III", b[16 + 12 * i:28 + 12 * i])
                h, t2, s2, _, w, hh, x, y, delay = struct.unpack("<9I", b[at:at + 36])
                self.assertEqual((h, t, t2, size, w, hh), (36, 0xFFFD0002, 0xFFFD0002, s2, size, size))
                self.assertTrue(x < w and y < hh and len(b) >= at + 36 + w * hh * 4)
                sizes.add(size)
            self.assertEqual(sizes, {24, 32, 48, 64}, n)


if __name__ == "__main__":
    unittest.main()
