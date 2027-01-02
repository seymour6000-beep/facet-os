"""What came back from Vertex in Sunholm: cut corners and the other taskbars (the moving accent is in test_accents_390)."""
import os
import re
import subprocess
import tempfile
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
QML = "system_files/usr/share/vertex/quickshell/facet/"


def read(*p):
    with open(os.path.join(ROOT, *p), encoding="utf-8") as f:
        return f.read()


class T(unittest.TestCase):
    def look(self, d, *a):
        env = dict(os.environ, XDG_STATE_HOME=d, HOME=d, VERTEX_COMPOSITOR="", VERTEX_ACCENT_SHARE="/nonexistent")
        src = read("system_files/usr/bin/facet-look").replace("/usr/libexec/facet/common.sh", os.path.join(ROOT, "system_files/usr/libexec/facet/common.sh"))
        return subprocess.run(["bash", "-c", src, "facet-look", *a], env=env, capture_output=True, text=True)

    def test_corners(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(self.look(d, "corners", "status").stdout.strip(), "round")
            self.assertEqual(self.look(d, "corners", "cut").returncode, 0)
            self.assertEqual(self.look(d, "corners", "status").stdout.strip(), "cut")
            self.assertTrue(os.path.exists(d + "/facet/corners-cut"))
            self.look(d, "corners", "round")
            self.assertEqual(os.listdir(d + "/facet"), [])
            self.assertNotEqual(self.look(d, "corners", "--help").returncode, 0)
        self.assertIn('stateDir + "/corners-cut"', read(QML, "Theme.qml"))
        self.assertIn('/facet/corners-cut', read("build_files/vertex-qtdeco/vertexdeco.cpp"))

    def test_window_corners(self):
        """Niri's own rounding at the bottom of windows goes with it."""
        line = next(l for l in read("system_files/usr/libexec/facet/niri-config").split("\n") if "geometry-corner-radius" in l)
        for cut in (False, True):
            with tempfile.TemporaryDirectory() as d:
                if cut:
                    open(d + "/corners-cut", "w").close()
                out = subprocess.run(["bash", "-c", "STATE=%s; sed %s %s" % (d, line.strip().rstrip("\\"), os.path.join(ROOT, "system_files/usr/share/vertex/niri/config.kdl"))],
                                     capture_output=True, text=True).stdout
                self.assertEqual(re.findall(r"^    geometry-corner-radius (.*)$", out, re.M), ["14 14 3 3" if cut else "14"])

    def test_taskbars(self):
        t = read(QML, "Theme.qml")
        ids = re.findall(r'\{ id: "(\w+)"', t[t.index("barStyles: ["):t.index("readonly property string barStyle")])
        self.assertEqual(len(ids), 9)
        self.assertEqual(re.findall(r'"(\w+)"', re.search(r"style: \[(.*?)\]", t)[1]), ids)
        self.assertEqual(ids[0], "line")          # the usual one
        with tempfile.TemporaryDirectory() as d:
            for s in ids:
                self.assertEqual(self.look(d, "bar", "style", s).returncode, 0, s)
                self.assertIn("style=" + s, self.look(d, "bar", "status").stdout.split())
            self.assertNotEqual(self.look(d, "bar", "style", "halo").returncode, 0)

    def test_backup(self):
        b = read("system_files/usr/libexec/facet/backup.py")
        self.assertIn('"accent-animate", "corners"', b)


if __name__ == "__main__":
    unittest.main()
