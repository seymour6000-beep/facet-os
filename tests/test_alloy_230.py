"""Alloy 2.3: glass, the Deck Start, and Vertex's button gone."""
import glob
import os
import re
import subprocess
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
QS = os.path.join(ROOT, "system_files/usr/share/vertex/quickshell/")


def read(p):
    with open(os.path.join(ROOT, p) if not p.startswith("/") else p, encoding="utf-8") as f:
        return f.read()


class Glass(unittest.TestCase):
    def test_every_window_that_is_see_through_asks_for_blur(self):
        """glass with nothing blurred behind it can't be read"""
        for f in sorted(glob.glob(QS + "facet*/*.qml")):
            t, n = read(f), os.path.basename(f)
            window = re.search(r"^(PanelWindow|FloatingWindow|BarPopup) \{", t, re.M)
            if window and re.search(r"Theme\.glass(Deep|Sheet|Page|Room|Paper)|^    (LiftCard|WinFrame|StartSheet|Levers) \{", t, re.M):
                self.assertIn("BackgroundEffect.blurRegion: ", t, n)
                self.assertIn("import Quickshell.Wayland", t, n)
                self.assertRegex(t, r"BackgroundEffect\.blurRegion: .*Theme\.glass", n)

    def test_off_means_solid(self):
        t = read(QS + "facet/Theme.qml")
        self.assertIn("function thin(c, a) { return Qt.rgba(c.r, c.g, c.b, glass ? a : 1); }", t)
        for k, v in re.findall(r"property color (glass\w+): (.*)", t):
            self.assertTrue("thin(" in v or "glass ?" in v, k)

    def test_mostly_solid(self):
        """Greg: not as translucent"""
        t = read(QS + "facet/Theme.qml")
        for a in re.findall(r"property color glass(?!Key)\w+: thin\(.*, (?:light \? )?(0\.\d+)", t):
            self.assertGreaterEqual(float(a), 0.78)

    def test_the_switch(self):
        with tempfile.TemporaryDirectory() as d:
            env = dict(os.environ, HOME=d, XDG_STATE_HOME=d)
            s = read("system_files/usr/bin/facet-settings").replace("/usr/libexec/facet/common.sh", os.path.join(ROOT, "system_files/usr/libexec/facet/common.sh"))
            p = os.path.join(d, "fs")
            open(p, "w").write(s)
            f = os.path.join(d, "facet/glass")
            subprocess.run(["bash", p, "set", "glass", "off"], env=env, check=True)
            self.assertEqual(open(f).read().strip(), "off")
            subprocess.run(["bash", p, "set", "glass", "on"], env=env, check=True)
            self.assertFalse(os.path.exists(f))
            self.assertNotEqual(subprocess.run(["bash", p, "set", "glass", "maybe"], env=env, capture_output=True).returncode, 0)
        self.assertIn('win.set("glass", on ? "on" : "off")', read(QS + "facet/SettingsWindow.qml"))

    def test_blur_is_plain(self):
        """more colour in the blur makes sheets flash on Nvidia cards (niri #4873)"""
        b = re.search(r"^blur \{(.*?)^\}", read("system_files/usr/share/vertex/niri/config.kdl"), re.S | re.M).group(1)
        self.assertIn("saturation 1.0", b)
        self.assertNotIn("xray false", read("system_files/usr/share/vertex/niri/config.kdl"))


class Deck(unittest.TestCase):
    def setUp(self):
        self.s = read(QS + "facet/StartSheet.qml")

    def test_every_way_out_is_there(self):
        for p in ("lock", "sleep", "logout", "restart", "windows", "shutdown"):
            self.assertRegex(self.s, r'\["[A-Z][\w ]+", "%s", "\w+"\]' % p)

    def test_clicking_on_it_does_not_close_it(self):
        self.assertIn("onClicked: Ui.launcherOpen = false }      // above it closes it", self.s)
        self.assertLess(self.s.index("// above it closes it"), self.s.index("id: body"))
        self.assertIn("onClicked: sheet.input.forceActiveFocus() }", self.s)

    def test_what_launcher_needs(self):
        used = set(re.findall(r"\bview\.(\w+)", read(QS + "facet/Launcher.qml")))
        for u in used - {"visible"}:
            self.assertRegex(self.s, r"(function %s\(|property (alias|bool|var|int|real) %s\b)" % (u, u), u)


class NoVertex(unittest.TestCase):
    def test_nothing_offers_vertex(self):
        for f in glob.glob(QS + "facet/*.qml"):
            self.assertNotRegex(read(f), r'"[^"\n]*[Bb]ack to Vertex', os.path.basename(f))
        self.assertNotIn("cameFromVertex", read(QS + "facet/Ui.qml") + read(QS + "facet/UpdatesWindow.qml"))


if __name__ == "__main__":
    unittest.main(verbosity=1)
