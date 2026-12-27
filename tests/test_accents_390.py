#!/usr/bin/env python3
"""3.9.0: 37 accent colours, animated accents, accent on every cut edge."""
import os
import subprocess
import sys
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
QS = os.path.join(ROOT, "system_files/usr/share/vertex/quickshell/facet")


def read(*p):
    return open(os.path.join(ROOT, *p), encoding="utf-8").read()


class T(unittest.TestCase):
    def test_generated_lists_up_to_date(self):
        r = subprocess.run([sys.executable, os.path.join(ROOT, "tools/make_accents.py"), "--check"],
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertIn("58 accents", r.stdout)

    def test_order_has_37_and_old_seven_first(self):
        t = read("system_files/usr/share/vertex/quickshell/facet/Theme.qml")
        line = [l for l in t.splitlines() if "readonly property var accentOrder:" in l][0]
        names = [x.strip(' "') for x in line.split("[")[1].split("]")[0].split(",")]
        self.assertEqual(len(names), 58)
        self.assertEqual(len(set(names)), 58)
        self.assertEqual(names[:8], ["petrol", "vertex", "ocean", "aurora", "ember", "rose", "gold", "graphite"])

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_animated(self):
        t = read("system_files/usr/share/vertex/quickshell/facet/Theme.qml")
        self.assertIn('readonly property bool accentMoving: accentAnimate && !accentHold && !reduceMotion && accentOverride === ""', t)
        self.assertIn("interval: 66", t)                          # ~15 updates a second, not every frame
        self.assertIn('"/facet/accent-animated"', t)
        self.assertIn('Binding { target: Theme; property: "accentHold"; value: root.hold }', read("system_files/usr/share/vertex/quickshell/facet/Wallpaper.qml"))
        s = read("system_files/usr/share/vertex/quickshell/facet/SettingsWindow.qml")
        self.assertIn('Ui.run(["facet-look", "accent-animate", on ? "on" : "off"]);', s)
        self.assertIn("accent-animate:on)", read("system_files/usr/bin/facet-look"))

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_accent_on_every_cut_edge(self):
        for f in os.listdir(QS):
            if f.endswith(".qml"):
                self.assertNotIn("0.64, 0.55, 0.98", open(os.path.join(QS, f)).read(), f)
        for f in ("Glass.qml", "Prism.qml"):
            self.assertIn("strokeColor: Theme.lit2(Theme.halo ? 0.2 : 0.6)", open(os.path.join(QS, f)).read())

    def test_new_corner_styles(self):
        t = read("system_files/usr/share/vertex/quickshell/facet/Theme.qml")
        self.assertIn('if (s === "notch") return [c, 0, 0, 0];', t)
        self.assertIn('if (s === "mirror") return [0, c, 0, c];', t)
        self.assertIn('s === "leaf" || s === "bubble"', t)
        self.assertIn("bubble) echo 'window-rule { geometry-corner-radius 20;", read("system_files/usr/libexec/facet/niri-config"))


if __name__ == "__main__":
    unittest.main(verbosity=1)
