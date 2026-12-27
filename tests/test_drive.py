#!/usr/bin/env python3
"""Night Drive: when it comes on, when it must not, and that its parts agree."""
import hashlib
import os
import re
import subprocess
import tempfile
import unittest

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
SF = os.path.join(ROOT, "system_files")
QML = os.path.join(SF, "usr/share/vertex/quickshell/facet")
# road.frag.qsb is made from road.frag with pyside6-qsb (the first lines of road.frag say how).
# After making it again, put road.frag's new sha256 here.
MADE_FROM = "c58d3cd2d3109227be1d590a906591d71abf9d8652952e665dc5c1f585ff3d22"


def read(*p):
    with open(os.path.join(*p), encoding="utf-8") as f:
        return f.read()


class Drive(unittest.TestCase):
    def args(self, **files):
        tmp = tempfile.mkdtemp()
        os.makedirs(tmp + "/facet")
        for k, v in files.items():
            with open(tmp + "/facet/idle-" + k, "w") as f:
                f.write(v)
        return subprocess.run(["bash", os.path.join(SF, "usr/libexec/facet/idle"), "args"], capture_output=True, text=True,
                              env=dict(os.environ, XDG_STATE_HOME=tmp)).stdout.splitlines()

    def test_after_five_minutes_before_the_screen_goes_off(self):
        a = self.args()
        i = a.index("300")
        self.assertEqual(a[i - 1], "timeout")
        self.assertIn("ipc call drive idle", a[i + 1])
        self.assertIn("facet/locked", a[i + 1])
        self.assertIn("drive close", a[a.index("900") + 1])

    def test_never_too_late_or_off(self):
        for f in ({"drive": "0"}, {"screen": "5", "drive": "5"}, {"screen": "5", "drive": "20"}):
            self.assertNotIn("drive idle", "\n".join(self.args(**f)))
        self.assertIn("drive idle", "\n".join(self.args(screen="0", drive="20")))

    def test_not_while_locked(self):
        cmd = [x for x in self.args() if "drive idle" in x][0].replace("qs -p", "echo STARTED")
        tmp = tempfile.mkdtemp()
        env = dict(os.environ, XDG_RUNTIME_DIR=tmp)
        self.assertIn("STARTED", subprocess.run(["sh", "-c", cmd], capture_output=True, text=True, env=env).stdout)
        os.makedirs(tmp + "/facet")
        open(tmp + "/facet/locked", "w").close()
        self.assertEqual(subprocess.run(["sh", "-c", cmd], capture_output=True, text=True, env=env).stdout, "")

    def test_the_picture_is_made_from_this_source(self):
        with open(os.path.join(QML, "drive/road.frag"), "rb") as f:
            self.assertEqual(hashlib.sha256(f.read()).hexdigest(), MADE_FROM)
        self.assertGreater(os.path.getsize(os.path.join(QML, "drive/road.frag.qsb")), 5000)

    def test_both_know_the_same_road(self):
        nums = lambda s: re.findall(r"[0-9.]+", s.replace(".0 ", " "))
        glsl = re.search(r"float road\(float d\) \{ return (.*?); \}", read(QML, "drive/road.frag")).group(1)
        js = re.search(r"function road\(d\) \{ return (.*?); \}", read(QML, "NightDrive.qml")).group(1).replace("Math.sin", "sin")
        self.assertEqual([float(x) for x in nums(glsl)], [float(x) for x in nums(js)])

    def test_it_can_be_found_and_switched_off(self):
        self.assertIn("drive:0|", read(SF, "usr/bin/facet-settings"))
        self.assertIn('nextIdle("drive"', read(QML, "SettingsWindow.qml"))
        self.assertIn("ipc call drive open", read(SF, "usr/share/applications/vertex-drive.desktop"))
        self.assertTrue(os.path.exists(os.path.join(SF, "usr/share/icons/Halo/scalable/apps/vertex-drive.svg")))
        self.assertIn('Core.st.gaming === true', read(QML, "Ui.qml"))


if __name__ == "__main__":
    unittest.main()
