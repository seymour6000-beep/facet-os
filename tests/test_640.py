#!/usr/bin/env python3
"""6.4.0: the new mark is the same everywhere, and the boot screen has all it needs."""
import os
import re
import unittest
import xml.etree.ElementTree as ET

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
SF = os.path.join(ROOT, "system_files")
PLY = os.path.join(SF, "usr/share/plymouth/themes/facet")


def read(*p):
    with open(os.path.join(ROOT, *p), encoding="utf-8") as f:
        return f.read()


def shapes_tool():
    src = read("tools/make_assets.py").split("MARK = [", 1)[1].split("\n]", 1)[0]
    return [[float(x) for x in re.findall(r"[\d.]+", m)] for m in re.findall(r"\(\[(.*?)\]", src)]


class Mark(unittest.TestCase):
    def test_same_shape_in_the_shell_the_icon_and_the_browser(self):
        want = shapes_tool()
        self.assertEqual(len(want), 8)
        qml = read("system_files/usr/share/vertex/quickshell/facet/FacetLogo.qml")
        self.assertEqual([[float(x) for x in p.split(",")] for p in re.findall(r"\{ p: \[([^\]]+)\]", qml)], want)
        for f in ("usr/share/icons/hicolor/scalable/apps/facet.svg", "usr/share/vertex/browser/logo.svg"):
            root = ET.parse(os.path.join(SF, f)).getroot()
            got = [[float(x) for x in re.split(r"[ ,]", p.get("points"))] for p in root if p.tag.endswith("polygon")]
            self.assertEqual(got, want, f)

    def test_it_follows_the_accent(self):
        qml = read("system_files/usr/share/vertex/quickshell/facet/FacetLogo.qml")
        self.assertIn("Theme.accent2", qml)
        self.assertNotIn('"#', qml)


class Boot(unittest.TestCase):
    def test_every_picture_is_there(self):
        s = read("system_files/usr/share/plymouth/themes/facet/facet.script")
        names = set(re.findall(r'"([\w-]+\.png)"', s)) | {"shine-%d.png" % i for i in range(int(re.search(r"FRAMES = (\d+);", s).group(1)))}
        self.assertGreater(len(names), 30)
        for n in names:
            self.assertTrue(os.path.getsize(os.path.join(PLY, n)) > 100, n)
        self.assertEqual({f for f in os.listdir(PLY) if f.endswith(".png")}, names)      # and nothing left over
        self.assertLess(sum(os.path.getsize(os.path.join(PLY, f)) for f in os.listdir(PLY)), 600_000)     # (it's in the boot image)

    def test_its_line_is_where_the_sign_in_line_is(self):
        s = read("system_files/usr/share/plymouth/themes/facet/facet.script")
        v = read("system_files/usr/share/vertex/quickshell/facet/SignInView.qml")
        self.assertIn("Math.round(1000 * view.s)", v)
        self.assertIn("Y + Math.Int(1000 * S)", s)
        self.assertIn("S = H / 1440", s)

    def test_brackets(self):
        s = re.sub(r"//.*|\"[^\"]*\"", "", read("system_files/usr/share/plymouth/themes/facet/facet.script"))
        for a, b in ("{}", "()", "[]"):
            self.assertEqual(s.count(a), s.count(b))


if __name__ == "__main__":
    unittest.main()
