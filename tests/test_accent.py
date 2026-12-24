#!/usr/bin/env python3
"""3.1.0: accent colours. The shell, the browser and facet-look agree on the
names and colours, and the old fixed blue isn't left anywhere it would clash."""
import os
import subprocess
import sys
import re
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SF = os.path.join(HERE, "..", "system_files")
QS = os.path.join(SF, "usr/share/vertex/quickshell/facet")


def read(p):
    return open(os.path.join(SF, p)).read()


def palettes(qml):
    out = {}
    for m in re.finditer(r'(\w+):\s*\{[^}]*?a: "(#[0-9a-f]{6})", b: "(#[0-9a-f]{6})"', qml):
        out[m.group(1)] = (m.group(2), m.group(3))
    return out


class T(unittest.TestCase):
    def test_same_palettes_everywhere(self):
        shell = palettes(read("usr/share/vertex/quickshell/facet/Theme.qml"))
        browser = palettes(read("usr/share/vertex/browser/Theme.qml"))
        self.assertTrue({"vertex", "ocean", "aurora", "ember", "rose", "gold", "graphite",
                         "christmas", "newyear"} <= set(shell))      # last two: holiday themes (3.2.0)
        self.assertEqual(len(shell), 59)                             # 3.9.0: 37 + 2 holiday
        self.assertEqual(shell, browser)
        self.assertEqual(shell["vertex"], ("#5b8cff", "#8b5cf6"))     # default unchanged

    def test_facet_look_rgb_matches(self):
        look = read("usr/bin/facet-look")
        shell = palettes(read("usr/share/vertex/quickshell/facet/Theme.qml"))
        for name, (a, _) in shell.items():
            if name in ("christmas", "newyear"):
                continue
            rgb = ",".join(str(int(a[i:i + 2], 16)) for i in (1, 3, 5))
            self.assertIn("%s) echo %s" % (name, rgb), look)

    def test_every_place_is_in_step(self):
        # 4.0: also the window frames, which only knew 7 of the 37 colours
        r = subprocess.run([sys.executable, os.path.join(SF, "..", "tools", "make_accents.py"), "--check"], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_no_fixed_blue_left_in_shell(self):
        for f in os.listdir(QS):
            if not f.endswith(".qml") or f in ("Theme.qml", "Welcome.qml"):
                continue
            q = open(os.path.join(QS, f)).read()
            self.assertNotIn("0.56, 0.69, 1", q, f[:40])
            for c in ("#5b8cff", "#8b5cf6", "#8fb0ff", "#a48dfb"):
                self.assertNotIn(c, q, f[:40])

    def test_settings_has_picker(self):
        s = read("usr/share/vertex/quickshell/facet/SettingsWindow.qml")
        self.assertIn('"Accent colour"', s)
        self.assertIn('Ui.run(["facet-look", "accent", sw.modelData])', s)
        self.assertTrue(os.path.exists(os.path.join(SF, "usr/share/facet/icons/check.svg")))


if __name__ == "__main__":
    unittest.main(verbosity=1)
