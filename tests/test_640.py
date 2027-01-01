#!/usr/bin/env python3
"""The mark is the same everywhere, and the boot screen has all it needs."""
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
    def test_same_mark_in_the_icon_and_the_browser(self):
        """Sunholm's orbit, star and planet."""
        qml = read("system_files/usr/share/vertex/quickshell/facet/FacetLogo.qml")
        self.assertIn("ctx.arc(93, 50, 8, 0, 2 * Math.PI)", qml)
        pics = [read("system_files", f) for f in ("usr/share/icons/hicolor/scalable/apps/facet.svg", "usr/share/vertex/browser/logo.svg")]
        self.assertEqual(pics[0], pics[1])
        tags = [e.tag.split("}")[1] for e in ET.fromstring(pics[0]).iter()]
        self.assertEqual((tags.count("path"), tags.count("circle"), tags.count("polygon")), (2, 1, 0))


class Boot(unittest.TestCase):
    def test_every_picture_is_there(self):
        s = read("system_files/usr/share/plymouth/themes/facet/facet.script")
        names = set(re.findall(r'"([\w-]+\.png)"', s))
        self.assertIn("Window.GetWidth() != W", s)          # placed again when the screen's size changes
        self.assertIn('pic("mark-" + i + ".png")', s)
        self.assertIn('Image("line-" + i + ".png")', s)
        names |= {"mark-%d.png" % i for i in range(int(re.search(r"FRAMES = (\d+)", s).group(1)))}
        names |= {"line-%d.png" % i for i in range(int(re.search(r"SLICES = (\d+)", s).group(1)))}
        names -= {"mark-.png", "line-.png"}
        self.assertGreater(len(names), 40)
        for n in names:
            self.assertTrue(os.path.getsize(os.path.join(PLY, n)) > 100, n)
        self.assertEqual({f for f in os.listdir(PLY) if f.endswith(".png")}, names)      # and nothing left over
        self.assertLess(sum(os.path.getsize(os.path.join(PLY, f)) for f in os.listdir(PLY)), 5_000_000)     # (it's in the boot image)

    def test_brackets(self):
        s = re.sub(r"//.*|\"[^\"]*\"", "", read("system_files/usr/share/plymouth/themes/facet/facet.script"))
        for a, b in ("{}", "()", "[]"):
            self.assertEqual(s.count(a), s.count(b))


if __name__ == "__main__":
    unittest.main()
