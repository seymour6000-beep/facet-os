#!/usr/bin/env python3
"""3.9.2: the lit corner edges follow the corner style (no dark wedge in a
corner that isn't cut, e.g. Mirror's top left and bottom right)."""
import json
import os
import re
import subprocess
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
QS = os.path.join(ROOT, "system_files/usr/share/vertex/quickshell/facet")


def theme_fn(src, name):
    m = re.search(r"    function %s\(.*?\n    \}\n" % name, src, re.S)
    return m.group(0)


def run_js(expr):
    t = open(os.path.join(QS, "Theme.qml"), encoding="utf-8").read()
    js = "var Qt = {point: (x, y) => [x, y]};\n" + "".join(
        theme_fn(t, n).replace("    function", "function", 1) for n in ("cutsFor", "litTL", "litBR", "cutOutline"))
    js += "\nconsole.log(JSON.stringify(%s));" % expr
    return json.loads(subprocess.run(["node", "-e", js], capture_output=True, text=True, check=True).stdout)


class T(unittest.TestCase):
    def test_glass_and_prism_use_the_helpers(self):
        for f in ("Glass.qml", "Prism.qml"):
            s = open(os.path.join(QS, f), encoding="utf-8").read()
            self.assertIn("Theme.litTL(Theme.cornerStyle", s, f)
            self.assertIn("Theme.litBR(Theme.cornerStyle", s, f)
            self.assertNotIn("height * 0.25), Qt.point(0,", s, f)   # the old fixed diagonal
        g = open(os.path.join(QS, "Glass.qml"), encoding="utf-8").read()
        self.assertIn("Theme.cutOutline(Theme.cornerStyle, glass.cutSize, glass.width, glass.height * 0.45)", g)

    def test_uncut_corner_gets_a_square_lit_corner(self):
        # Mirror: top left and bottom right are not cut
        self.assertEqual(run_js('litTL("mirror", 22, 1000, 800)')[1], [0, 0])
        self.assertEqual(run_js('litTL("mirror", 22, 1000, 800)')[2], [0, 0])
        self.assertEqual(run_js('litBR("mirror", 22, 1000, 800)')[1], [1000, 800])
        # Notch: only the top left is cut
        self.assertEqual(run_js('litTL("notch", 22, 1000, 800)')[2], [22, 0])
        self.assertEqual(run_js('litBR("notch", 22, 1000, 800)')[2], [1000, 800])

    def test_cut_style_unchanged(self):
        self.assertEqual(run_js('litTL("cut", 22, 1000, 800)'), [[0, 222], [0, 22], [22, 0], [222, 0]])
        self.assertEqual(run_js('litBR("cut", 22, 1000, 800)'), [[1000, 578], [1000, 778], [978, 800], [778, 800]])

    def test_lit_corners_sit_on_the_outline(self):
        for s in ("cut", "gem", "sharp", "notch", "mirror"):
            o = run_js('cutOutline("%s", 22, 1000, 800)' % s)
            self.assertIn(run_js('litTL("%s", 22, 1000, 800)' % s)[2], o, s)
            self.assertIn(run_js('litBR("%s", 22, 1000, 800)' % s)[2], o, s)


if __name__ == "__main__":
    unittest.main(verbosity=1)
