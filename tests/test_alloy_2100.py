"""2.10.0: the Plates phone window (phone-live.py's own tests are in test_phone_live.py)."""
import importlib.util
import os
import re
import shutil
import sys
import tempfile
import unittest
from importlib.machinery import SourceFileLoader

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
SF = os.path.join(ROOT, "system_files")
QML = os.path.join(SF, "usr/share/vertex/quickshell/facet")
sys.dont_write_bytecode = True


def read(*p):
    with open(os.path.join(ROOT, *p), encoding="utf-8") as f:
        return f.read()


class Window(unittest.TestCase):
    q = read(QML, "PhoneWindow.qml")

    def test_the_helper_only_runs_while_the_window_is_open(self):
        self.assertIn("running: win.visible && win.there && !win.iphone && !again.running", self.q)
        self.assertIn('command: ["/usr/libexec/facet/phone-live.py", win.modelData]', self.q)
        self.assertTrue(os.access(os.path.join(SF, "usr/libexec/facet/phone-live.py"), os.X_OK))

    def test_a_message_never_changes_who_its_for(self):
        self.assertIn('onToKeyChanged: box.text = ""', self.q)
        self.assertIn("writer.locked = writer.to", self.q)
        self.assertIn('"To " + writer.to.name', self.q)

    def test_what_it_asks_for_the_helper_knows(self):
        helper = read(SF, "usr/libexec/facet/phone-live.py")
        asked = set(re.findall(r'\bc: "([a-z]+)"', self.q)) | {"say", "answer"}
        self.assertTrue({"talk", "older", "clear", "song"} <= asked, asked)
        for c in asked:
            self.assertIn('"%s"' % c, helper, c)

    def test_the_test_phone_stays_while_its_shown(self):
        self.assertIn("if (!held && !proc.running)", read(QML, "Phone.qml"))
        self.assertIn("if (phone.held) return;", read(QML, "Phone.qml"))
        self.assertIn("Phone.held = false; Phone.refresh();", read(QML, "Ui.qml"))

    def test_the_phones_files_can_be_opened(self):
        self.assertIn("\nfuse-sshfs\n", read("base/packages.txt"))


class Helper(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp)
        old = dict(os.environ)
        self.addCleanup(lambda: (os.environ.clear(), os.environ.update(old)))
        os.environ.update(HOME=self.tmp, XDG_CACHE_HOME=self.tmp + "/cache", PATH=self.tmp + "/bin:" + old["PATH"])
        os.makedirs(self.tmp + "/bin")
        with open(self.tmp + "/bin/xdg-user-dir", "w") as f:
            f.write("#!/bin/sh\necho %s/Pictures\n" % self.tmp)
        os.chmod(self.tmp + "/bin/xdg-user-dir", 0o755)
        loader = SourceFileLoader("fphone2100", os.path.join(SF, "usr/bin/facet-phone"))
        self.m = importlib.util.module_from_spec(importlib.util.spec_from_loader("fphone2100", loader))
        loader.exec_module(self.m)

    def put(self, path, data=b"x"):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as f:
            f.write(data)
        return path

    def test_keeping_a_photo(self):
        a = self.put(self.tmp + "/cache/facet/phone/abc/100-PXL_1.jpg", b"one")
        b = self.put(self.tmp + "/cache/facet/phone/abc/200-PXL_1.jpg", b"another")
        for p in (a, a, b):         # the same one twice is kept once
            self.assertEqual(self.m.keep(p), 0)
        self.assertEqual(sorted(os.listdir(self.tmp + "/Pictures/From phone")), ["PXL_1 (2).jpg", "PXL_1.jpg"])

    def test_only_the_windows_own_copies(self):
        self.assertEqual(self.m.keep(self.put(self.tmp + "/secret.jpg")), 2)
        os.makedirs(self.tmp + "/cache/facet/phone")
        os.symlink(self.tmp + "/secret.jpg", self.tmp + "/cache/facet/phone/1-a.jpg")
        self.assertEqual(self.m.keep(self.tmp + "/cache/facet/phone/1-a.jpg"), 2)

    def test_files_opens_at_the_camera(self):
        at = self.tmp + "/run/phone"
        self.put(at + "/storage/emulated/0/DCIM/Camera/a.jpg")
        self.m.storage = lambda pid: (at, [at + "/storage/emulated/0"])
        opened = []
        self.m.subprocess = type("S", (), {"Popen": staticmethod(lambda c, **k: opened.append(c))})
        self.assertEqual((self.m.look("abc", True), self.m.look("abc", False)), (0, 0))
        self.assertEqual(opened, [["facet-files", at + "/storage/emulated/0/DCIM/Camera"], ["facet-files", at + "/storage/emulated/0"]])


if __name__ == "__main__":
    unittest.main()
