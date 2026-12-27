#!/usr/bin/env python3
"""Alloy's mark is the same everywhere, and the boot screen has all it needs."""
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


class Mark(unittest.TestCase):
    def test_same_shape_in_the_shell_the_icon_and_the_boot_screen(self):
        want = [[0, 18, 10, 0, 16, 0, 6, 18], [11, 18, 18, 5, 26, 18]]
        qml = read("system_files/usr/share/vertex/quickshell/facet/FacetLogo.qml")
        self.assertIn("[[[0, 18], [10, 0], [16, 0], [6, 18]], [[11, 18], [18, 5], [26, 18]]]", qml)
        self.assertIn('BAR, PEAK = "0,18 10,0 16,0 6,18", "11,18 18,5 26,18"', read("tools/make_alloy_boot.py"))
        for f in ("usr/share/icons/hicolor/scalable/apps/facet.svg", "usr/share/vertex/browser/logo.svg"):
            root = ET.parse(os.path.join(SF, f)).getroot()
            got = [[float(x) for x in re.split(r"[ ,]", p.get("points"))] for p in root.iter() if p.tag.endswith("polygon")]
            self.assertEqual(got, want, f)


class Boot(unittest.TestCase):
    def test_every_picture_is_there(self):
        s = read("system_files/usr/share/plymouth/themes/facet/facet.script")
        names = set(re.findall(r'"([\w-]+\.png)"', s)) 
        self.assertGreater(len(names), 6)
        for n in names:
            self.assertTrue(os.path.getsize(os.path.join(PLY, n)) > 100, n)
        self.assertEqual({f for f in os.listdir(PLY) if f.endswith(".png")}, names)      # and nothing left over
        self.assertLess(sum(os.path.getsize(os.path.join(PLY, f)) for f in os.listdir(PLY)), 600_000)     # (it's in the boot image)

    def test_brackets(self):
        s = re.sub(r"//.*|\"[^\"]*\"", "", read("system_files/usr/share/plymouth/themes/facet/facet.script"))
        for a, b in ("{}", "()", "[]"):
            self.assertEqual(s.count(a), s.count(b))


if __name__ == "__main__":
    unittest.main()
