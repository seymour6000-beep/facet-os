#!/usr/bin/env python3
"""Alloy OS 4.5.0: Settings tidied up, your own name and password page, Undo in Files."""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SF = os.path.join(ROOT, "system_files")
QS = os.path.join(SF, "usr/share/vertex/quickshell")
FILES = os.path.join(SF, "usr/libexec/facet/files.py")
ACCOUNT = os.path.join(SF, "usr/libexec/facet/account.py")


def read(*p):
    with open(os.path.join(*p), encoding="utf-8") as f:
        return f.read()


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = os.path.realpath(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.bin = os.path.join(self.tmp, "bin")
        self.log = os.path.join(self.tmp, "log")
        os.makedirs(self.bin)
        self.env = dict(os.environ, HOME=self.tmp, XDG_DATA_HOME=os.path.join(self.tmp, "data"), PATH=self.bin + ":" + os.environ["PATH"])

    def fake(self, name, text):
        p = os.path.join(self.bin, name)
        with open(p, "w") as f:
            f.write(text)
        os.chmod(p, 0o755)
        return p

    def run_py(self, tool, *args, stdin=None):
        r = subprocess.run([sys.executable, "-I", tool, *args], input=stdin, capture_output=True, text=True, env=self.env, timeout=90)
        self.all = r.stdout + r.stderr
        return json.loads(r.stdout)


# asks the way the real one does, with the same words
PASSWD = '''#!%s
import getpass, sys
MODE = open("%s").read()
cur = getpass.getpass("Current password: ")
if cur != "old one 1":
    print("passwd: Authentication token manipulation error"); sys.exit(10)
for _ in range(3):
    new = getpass.getpass("New password: ")
    if len(new) < 8:
        print("BAD PASSWORD: The password is shorter than 8 characters"); continue
    if new == "password1":
        print("BAD PASSWORD: The password fails the dictionary check - it is based on a dictionary word"); continue
    if getpass.getpass("Retype new password: ") != new:
        print("Sorry, passwords do not match."); sys.exit(1)
    if MODE == "used":
        print("Password has been already used. Choose another."); sys.exit(1)
    open("%s", "w").write(new)
    print("passwd: all authentication tokens updated successfully."); sys.exit(0)
sys.exit(1)
'''


class Password(Base):
    def setUp(self):
        super().setUp()
        self.mode, self.saved = os.path.join(self.tmp, "mode"), os.path.join(self.tmp, "saved")
        with open(self.mode, "w") as f:
            f.write("ok")
        self.env["FACET_PASSWD"] = self.fake("passwd", PASSWD % (sys.executable, self.mode, self.saved))

    def change(self, old, new):
        r = self.run_py(ACCOUNT, "password", stdin=json.dumps({"old": old, "new": new}) + "\n")
        for secret in (old, new):
            if len(secret) > 3:
                self.assertNotIn(secret, self.all)          # never printed, whatever happens
        return r

    def test_works(self):
        r = self.change("old one 1", "møøse & Trucks 42")
        self.assertEqual(r, {"ok": True, "keyring": False})
        self.assertEqual(read(self.saved), "møøse & Trucks 42")
        os.makedirs(os.path.join(self.tmp, "data/kwalletd"))
        open(os.path.join(self.tmp, "data/kwalletd/kdewallet.kwl"), "w").close()
        self.assertTrue(self.change("old one 1", "another good one 9")["keyring"])

    def test_says_why_not(self):
        for old, new, why in (("wrong", "good enough 1", "current password isn't right"), ("old one 1", "tiny", "too short"),
                              ("old one 1", "password1", "too easy to guess"), ("old one 1", "old one 1", "the password you have now"),
                              ("", "good enough 1", "current password first"), ("old one 1", "a\nb", "ordinary letters")):
            r = self.change(old, new)
            self.assertFalse(r["ok"])
            self.assertIn(why, r["error"], (old, new))
        self.assertFalse(os.path.exists(self.saved))
        with open(self.mode, "w") as f:
            f.write("used")
        self.assertIn("had that password before", self.change("old one 1", "good enough 1")["error"])

    def test_nonsense_in(self):
        for x in ("", "{}\n", "[1]\n", '{"old": 1, "new": 2}\n'):
            self.assertFalse(self.run_py(ACCOUNT, "password", stdin=x)["ok"])

    def test_page_sends_it_safely(self):
        q = read(QS, "facet/AccountSection.qml")
        self.assertIn('start("password", ["password"])', q)             # no password among the arguments
        self.assertEqual(q.count("oldField.text,"), 1)
        self.assertNotIn("console.", q)


class Name(Base):
    def test_name(self):
        self.fake("busctl", '#!/bin/bash\nprintf "%%s|" "$@" > "%s"\n' % self.log)
        self.assertEqual(self.run_py(ACCOUNT, "name", "  Greg   S "), {"ok": True, "full": "Greg S"})
        self.assertIn("SetRealName|s|--|Greg S|", read(self.log))
        os.remove(self.log)
        for bad in ("", "  ", "a:b", "a,b", "x" * 41, "a\nb\x07", "a=b"):
            self.assertFalse(self.run_py(ACCOUNT, "name", bad)["ok"], bad)
        self.assertFalse(os.path.exists(self.log))

    def test_one_name_everywhere(self):
        for f in ("LockScreen", "Launcher", "ControlDeck"):
            t = read(QS, "facet", f + ".qml")
            self.assertIn("Ui.accountName", t)
            self.assertNotIn('Quickshell.env("USER")', t)


class Undo(Base):
    def setUp(self):
        super().setUp()
        self.a, self.b = os.path.join(self.tmp, "a"), os.path.join(self.tmp, "b")
        os.makedirs(self.a)
        os.makedirs(self.b)
        # what "gio trash" does, in a home of its own
        self.fake("gio", '''#!%s
import os, sys
from urllib.parse import quote
p = sys.argv[-1]
t = os.path.join(os.environ["XDG_DATA_HOME"], "Trash")
for d in ("info", "files"): os.makedirs(os.path.join(t, d), exist_ok=True)
n, i = os.path.basename(p), 2
while os.path.lexists(os.path.join(t, "files", n)): n = "%%d-%%s" %% (i, os.path.basename(p)); i += 1
os.rename(p, os.path.join(t, "files", n))
open(os.path.join(t, "info", n + ".trashinfo"), "w").write("[Trash Info]\\nPath=" + quote(p) + "\\nDeletionDate=2026-12-24T10:00:00\\n")
''' % sys.executable)

    def put(self, name, text="x"):
        p = os.path.join(self.a, name)
        with open(p, "w") as f:
            f.write(text)
        return p

    def f(self, *a):
        return self.run_py(FILES, *a)

    def undo(self, r):
        return self.f("undo", r["undo"]["kind"], *[x for p in r["undo"]["pairs"] for x in p])

    def test_move(self):
        self.put("one.txt", "1"), self.put("two é.txt", "2")
        r = self.f("move", self.b, os.path.join(self.a, "one.txt"), os.path.join(self.a, "two é.txt"))
        self.assertEqual(os.listdir(self.a), [])
        self.assertTrue(self.undo(r)["ok"])
        self.assertEqual((sorted(os.listdir(self.a)), os.listdir(self.b)), (["one.txt", "two é.txt"], []))

    def test_never_replaces(self):
        r = self.f("move", self.b, self.put("one.txt", "first"))
        self.put("one.txt", "a new one")
        u = self.undo(r)
        self.assertEqual((u["ok"], u["failed"]), (False, ["one.txt"]))
        self.assertEqual((read(self.a, "one.txt"), read(self.b, "one.txt")), ("a new one", "first"))

    def test_rename_and_folder(self):
        r = self.f("rename", self.put("one.txt"), "uno.txt")
        self.assertTrue(self.undo(r)["ok"])
        self.assertEqual(os.listdir(self.a), ["one.txt"])
        r = self.f("mkdir", self.b, "New folder")
        self.assertTrue(self.undo(r)["ok"])
        self.assertEqual(os.listdir(self.b), [])
        r = self.f("mkdir", self.b, "New folder")
        open(os.path.join(self.b, "New folder", "kept.txt"), "w").close()
        self.assertFalse(self.undo(r)["ok"])
        self.assertTrue(os.path.exists(os.path.join(self.b, "New folder", "kept.txt")))

    def test_copies_go_to_the_trash(self):
        r = self.f("copy", self.b, self.put("one.txt", "1"))
        with open(os.path.join(self.b, "one.txt"), "a") as f:
            f.write(" and work done since")
        self.assertTrue(self.undo(r)["ok"])
        self.assertEqual(os.listdir(self.b), [])
        self.assertEqual(read(self.tmp, "data/Trash/files/one.txt"), "1 and work done since")
        self.assertEqual(read(self.a, "one.txt"), "1")

    def test_trash(self):
        self.f("trash", self.put("same.txt", "older"))
        r = self.f("trash", self.put("same.txt", "newer"))
        self.assertEqual(len(r["undo"]["pairs"]), 1)
        self.assertTrue(self.undo(r)["ok"])
        self.assertEqual(read(self.a, "same.txt"), "newer")                      # the right one of the two
        self.assertEqual(os.listdir(os.path.join(self.tmp, "data/Trash/info")), ["same.txt.trashinfo"])
        self.assertFalse(self.undo(r)["ok"])                                    # once only

    def test_trash_undo_only_takes_from_the_trash(self):
        p = self.put("one.txt")
        u = self.f("undo", "trash", os.path.join(self.b, "stolen.txt"), p)
        self.assertFalse(u["ok"])
        self.assertTrue(os.path.exists(p))

    def test_window(self):
        w = read(QS, "facet-files/Files.qml")
        self.assertIn("event.key === Qt.Key_Z && !(event.modifiers & Qt.ShiftModifier)) win.undoLast();", w)
        self.assertEqual(w.count("win.noteUndo(r)"), 4)


class Tidy(unittest.TestCase):
    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_each_setting_is_in_one_place(self):
        s = read(QS, "facet/SettingsWindow.qml") + read(QS, "facet/MouseSection.qml")
        titles = re.findall(r'^\s+title: "([^"]+)"', s, re.M)
        self.assertEqual(sorted({t for t in titles if titles.count(t) > 1}), [])
        for t in ("Mouse acceleration", "Faster first start", "Christmas background", "Auto-hide taskbar", "Reduce motion", "Holiday themes",
                  "Snow piles up", "Animate accent colour", "Taskbar size", "Desktop switcher", "Classic Plasma desktop", "Save clips (Alt+F10)"):
            self.assertIn(t, titles)                                # nothing was lost

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_pages(self):
        s = read(QS, "facet/SettingsWindow.qml")
        def page(a, b):
            return s[s.index(a):s.index(b, s.index(a))]
        bar = page('visible: Ui.settingsPage === "taskbar"', "DisplaySection {")
        look = page('visible: Ui.settingsPage === "look"', 'visible: Ui.settingsPage === "taskbar"')
        self.assertIn("model: Theme.taskbarStyles", bar)
        self.assertNotIn("model: Theme.taskbarStyles", look)
        for t in ("Accent colour", "Corner style", "Reduce motion", "Holiday themes"):
            self.assertIn(t, look)
        self.assertIn('Ui.openSettings("taskbar")', read(QS, "facet/Menus.qml"))

    def test_gone(self):
        for f in ("Splash", "DeckTile"):
            self.assertFalse(os.path.exists(os.path.join(QS, "facet", f + ".qml")))
        for d, _, names in os.walk(QS):
            for n in names:
                if n.endswith(".qml"):
                    self.assertNotIn("splashDone", read(d, n), n)

    def test_app_list(self):
        a = read(QS, "facet/Apps.qml")
        self.assertIn('if (e.id === "facet-shell") continue;', a)
        self.assertIn('shownList.filter(a => a.id !== "facet-power")', a)
        self.assertIn("OnlyShowIn=KDE;", read(SF, "usr/share/applications/facet-shell.desktop"))


if __name__ == "__main__":
    unittest.main()
