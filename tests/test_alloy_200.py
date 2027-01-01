#!/usr/bin/env python3
"""Alloy 2.0, the refresh: the parts that have to stay in step with each other."""
import os
import re
import sys
import unittest

sys.dont_write_bytecode = True
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
QML = "system_files/usr/share/vertex/quickshell/facet/"


def read(p):
    with open(os.path.join(ROOT, p), encoding="utf-8") as f:
        return f.read()


class Refresh(unittest.TestCase):
    def test_background_goes_with_the_theme(self):
        t = read(QML + "Theme.qml")
        self.assertIn('.wall || (light ? "blades" : "bladesnight")', t)
        for n, d in (("blades", "AlloyBlades"), ("bladesnight", "AlloyBladesNight")):
            self.assertIn('id: "%s"' % n, t)
            self.assertIn("%s) echo %s ;;" % (n, d), read("system_files/usr/bin/facet-wallpaper"))
            self.assertIn("wallpaper:" + n, read("system_files/usr/bin/facet-settings"))
            self.assertIn(d + " ", read("build_files/build.sh"))
            for s in re.findall(r"\[(\d+), (\d+)\]", re.search(r"wallpaperSizes: \[(.*?)\n    \]", t, re.S).group(1)):
                self.assertTrue(os.path.getsize(os.path.join(ROOT, "system_files/usr/share/wallpapers", d, "contents/images/%sx%s.jpg" % s)) > 50000)

    def test_petrol_is_the_same_everywhere(self):
        for f in (QML + "Theme.qml", "system_files/usr/share/vertex/browser/Theme.qml"):
            self.assertRegex(read(f), r'petrol: +\{.*a: "#0b6878"')
        self.assertIn("petrol) echo 11,104,120", read("system_files/usr/bin/facet-look"))

    def test_words_on_the_accent(self):
        c = [x / 12.92 if x <= .03928 else ((x + .055) / 1.055) ** 2.4 for x in (0x0b / 255, 0x68 / 255, 0x78 / 255)]
        self.assertGreater(1.05 / (.2126 * c[0] + .7152 * c[1] + .0722 * c[2] + .05), 4.5)

    def test_games_show_once(self):
        """2.3: one row of pictures, and only while nothing is typed"""
        s = read(QML + "StartSheet.qml")
        self.assertIn("readonly property bool gamed: !searching && start.games.length > 0", s)
        self.assertEqual(s.count("sheet.start.play("), 1)
        self.assertIn("onClicked: sheet.start.play(game.modelData)", s)

    def test_every_key_in_quick_controls_can_be_hidden(self):
        """a key that isn't wanted leaves no gap: `wanted`, not `visible`"""
        s = read(QML + "Levers.qml")
        self.assertNotRegex(s[s.index("id: lines"):s.index("// what's playing")], r"Line \{\s+visible:")
        self.assertIn("children[i].wanted", s)

    def test_mail_folders_read_on_the_dark_sheet(self):
        s = read("system_files/usr/share/vertex/quickshell/facet-mail/Mail.qml")
        rail, _ = s[s.index("// ---- folders"):].split("// ---- message list ----")
        self.assertNotRegex(rail, r"color: Theme\.(text|dim|faint)\b")

    def test_the_power_menu_says_one_thing_at_a_time(self):
        s = read(QML + "PowerMenu.qml")
        self.assertEqual(s.count('pm.uptime + '), 1)
        self.assertIn('(pm.uptime !== "" ? pm.uptime', s)


if __name__ == "__main__":
    unittest.main()
