"""Alloy 3.5: your profile picture (account.py face, and the places that show it)."""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ACC = os.path.join(ROOT, "system_files/usr/libexec/facet/account.py")
QML = "system_files/usr/share/vertex/quickshell/facet/"
FACE = os.path.join(ROOT, "tests/fixtures/face.jpg")


def text(p):
    with open(os.path.join(ROOT, p), encoding="utf-8") as f:
        return f.read()


class Face(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)
        for d in ("bin", "share", "home"):
            os.mkdir(os.path.join(self.t, d))
        with open(self.t + "/bin/busctl", "w") as f:
            f.write('#!/bin/sh\necho "$@" >> "$HOME/bus"\n')
        os.chmod(self.t + "/bin/busctl", 0o755)
        self.env = {k: v for k, v in os.environ.items() if not k.startswith("XDG_")}
        self.env.update(HOME=self.t + "/home", PATH=self.t + "/bin:" + os.environ["PATH"], VERTEX_ACCENT_SHARE=self.t + "/share")
        self.mine = self.t + "/home/.local/share/alloy/face.jpg"

    def run_it(self, *a):
        r = subprocess.run([sys.executable, "-I", "-B", ACC, "face", *a], env=self.env, capture_output=True, text=True, timeout=30)
        return json.loads(r.stdout)

    def shared(self):
        return [f for f in os.listdir(self.t + "/share")]

    def test_set_and_off(self):
        self.assertEqual(self.run_it(FACE), {"ok": True, "signin": True})
        with open(FACE, "rb") as f:
            want = f.read()
        import pwd
        name = pwd.getpwuid(os.getuid()).pw_name + ".face.jpg"
        self.assertEqual(self.shared(), [name])                       # and nothing half-written left
        for p in (self.mine, self.t + "/share/" + name):
            with open(p, "rb") as f:
                self.assertEqual(f.read(), want)
            self.assertEqual(os.stat(p).st_mode & 0o777, 0o644)       # the sign-in screen is another account
        self.assertIn("SetIconFile s " + self.mine, open(self.t + "/home/bus").read())
        self.assertTrue(self.run_it(FACE)["ok"])                      # again, over the old one
        self.assertTrue(self.run_it("--off")["ok"])
        self.assertEqual(self.shared(), [])
        self.assertFalse(os.path.exists(self.mine))
        self.assertTrue(self.run_it("--off")["ok"])                   # nothing to take off

    def test_only_pictures(self):
        bad = self.t + "/home/x.jpg"
        for data in (b"", b"hello", b"\xff\xd8\xff" + b"0" * 1000001):
            with open(bad, "wb") as f:
                f.write(data)
            self.assertFalse(self.run_it(bad)["ok"])
        os.remove(bad)
        os.mkfifo(bad)                                                # it would wait for ever
        self.assertFalse(self.run_it(bad)["ok"])
        self.assertFalse(self.run_it(self.t + "/none.jpg")["ok"])
        self.assertEqual(self.shared(), [])
        self.assertFalse(os.path.exists(self.mine))

    def test_no_shared_folder(self):
        os.rmdir(self.t + "/share")
        self.assertEqual(self.run_it(FACE), {"ok": True, "signin": False})
        self.assertTrue(os.path.exists(self.mine))

    def test_everywhere(self):
        line = next(l for l in text("build_files/build.sh").splitlines() if "SignInView Osk" in l)
        self.assertIn("FacePic", line)
        self.assertIn("face: Ui.face", text(QML + "LockScreen.qml"))
        self.assertIn(".face.jpg", text("system_files/usr/share/vertex/greeter/greeter.qml"))
        self.assertIn("Ui.face", text(QML + "StartSheet.qml"))
        self.assertIn("autoTransform: true", text(QML + "FaceCutter.qml"))
        # without a picture everything stays as it was: the plate with your initial
        self.assertIn("visible: !view.hasFace", text(QML + "SignInView.qml"))


if __name__ == "__main__":
    unittest.main()
