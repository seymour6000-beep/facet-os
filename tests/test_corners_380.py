#!/usr/bin/env python3
"""3.8.0: six corner styles (Settings > Look & feel > Corner style)."""
import os
import re
import subprocess
import tempfile
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
QS = os.path.join(ROOT, "system_files/usr/share/vertex/quickshell/facet")
STYLES = ["halo", "cut", "gem", "sharp", "round", "soft", "leaf", "notch", "mirror", "bubble"]   # 3.9.0: +3


def read(*p):
    return open(os.path.join(ROOT, *p), encoding="utf-8").read()


class T(unittest.TestCase):
    def test_theme_lists_six(self):
        t = read("system_files/usr/share/vertex/quickshell/facet/Theme.qml")
        ids = re.findall(r'\{ id: "(\w+)",\s+label: "[^"]+",\s+blurb:', t.split("cornerStyles: [")[1].split("]")[0])
        self.assertEqual(ids, STYLES)
        self.assertIn("readonly property bool roundCorners: isRounded(cornerStyle)", t)
        self.assertIn('Quickshell.env("VERTEX_CORNER_STYLE")', t)
        self.assertIn('Quickshell.env("VERTEX_ROUND_CORNERS") === "1" ? "round" : "halo"', t)   # old sign-ins

    def test_nothing_assigns_the_old_switch(self):
        for f in os.listdir(QS):
            if f.endswith(".qml"):
                self.assertNotRegex(open(os.path.join(QS, f)).read(), r"Theme\.roundCorners\s*=[^=]", f)

    def test_helper_and_settings_agree(self):
        look = read("system_files/usr/bin/facet-look")
        for s in STYLES:
            self.assertIn("corners:" + s, look)
        settings = read("system_files/usr/share/vertex/quickshell/facet/SettingsWindow.qml")
        self.assertIn("model: Theme.cornerStyles", settings)
        self.assertIn("TapHandler { onTapped: win.setCorners(cs.sid) }", settings)
        self.assertIn('Ui.run(["facet-look", "corners", style]);', settings)
        ui = read("system_files/usr/share/vertex/quickshell/facet/Ui.qml")
        self.assertIn('Quickshell.execDetached(["facet-look", "corners", style]);', ui)

    def test_shapes_follow_the_style(self):
        for f in ("Glass.qml", "Prism.qml", "DeckSwitch.qml", "PowerMenu.qml", "UpdatesWindow.qml"):
            self.assertIn("Theme.cutOutline(Theme.cornerStyle", open(os.path.join(QS, f)).read(), f)
        g = open(os.path.join(QS, "Glass.qml")).read()
        for c in ("tl", "tr", "br", "bl"):
            self.assertIn('Theme.radiusFor(Theme.cornerStyle, Theme.radius, "%s")' % c, g)

    def test_outline_math(self):
        """Same rule as Theme.cutOutline, checked for each style."""
        def cuts(s, c):
            return {"gem": [c] * 4, "cut": [c, 0, c, 0]}.get(s, [0] * 4)
        self.assertEqual(cuts("cut", 22), [22, 0, 22, 0])
        self.assertEqual(cuts("gem", 15), [15, 15, 15, 15])
        self.assertEqual(cuts("sharp", 0), [0, 0, 0, 0])
        t = read("system_files/usr/share/vertex/quickshell/facet/Theme.qml")
        self.assertIn('if (s === "gem") return [c, c, c, c];', t)
        self.assertIn('if (s === "cut") return [c, 0, c, 0];', t)

    def test_window_corners_on_niri(self):
        cfg = read("system_files/usr/libexec/facet/niri-config")
        self.assertIn("round) echo 'window-rule { geometry-corner-radius 12;", cfg)
        self.assertIn("soft)  echo 'window-rule { geometry-corner-radius 6;", cfg)
        self.assertIn("leaf)  echo 'window-rule { geometry-corner-radius 14 2 14 2;", cfg)
        self.assertIn('export VERTEX_CORNER_STYLE="$cs_"', read("system_files/usr/bin/vertex-niri-session"))
        self.assertIn("VERTEX_CORNER_STYLE=$cs_", read("system_files/usr/bin/facet-session"))


if __name__ == "__main__":
    unittest.main(verbosity=1)
