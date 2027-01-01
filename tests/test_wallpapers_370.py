#!/usr/bin/env python3
"""The wallpaper set (1.3: 3D renders) is complete, everywhere refers to it, and nothing
points at one that is gone."""
import json
import os
import re
import struct
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
SF = os.path.join(ROOT, "system_files")
QS = os.path.join(SF, "usr/share/vertex/quickshell/facet")
WALLS = os.path.join(SF, "usr/share/wallpapers")


def read(*p):
    return open(os.path.join(ROOT, *p), encoding="utf-8").read()


def jpeg_size(path):
    with open(path, "rb") as f:
        data = f.read()
    assert data[:2] == b"\xff\xd8", path
    i = 2
    while i < len(data):
        if data[i] != 0xFF:
            i += 1
            continue
        marker = data[i + 1]
        if marker in (0xC0, 0xC1, 0xC2):
            h, w = struct.unpack(">HH", data[i + 5:i + 9])
            return w, h
        ln = struct.unpack(">H", data[i + 2:i + 4])[0]
        i += 2 + ln
    raise AssertionError("no size in " + path)


def theme_wallpapers():
    t = read("system_files/usr/share/vertex/quickshell/facet/Theme.qml")
    walls = re.findall(r'\{ id: "(\w+)",\s+label: "([^"]+)",\s+dir: "(\w+)" \}', t)
    block = t[t.index("wallpaperSizes:"):]
    block = block[:block.index("]\n    ]") + 1]
    sizes = [(int(a), int(b)) for a, b in re.findall(r"\[(\d+), (\d+)\]", block)]
    return walls, sizes, t


class T(unittest.TestCase):
    def test_old_wallpapers_removed(self):
        walls, _, _ = theme_wallpapers()
        self.assertEqual(sorted(os.listdir(WALLS)), sorted({w[2] for w in walls}))
        self.assertTrue(all(d.startswith(("Alloy", "Aphelion")) for d in os.listdir(WALLS)))

    def test_no_two_choices_look_the_same(self):
        """1.3.1: "Match my theme" follows the theme, everything else is always its own picture."""
        t = read("system_files/usr/share/vertex/quickshell/facet/Theme.qml")
        self.assertIn('{ id: "alloy", label: "Match my theme"', t)
        self.assertIn('id === "alloy" ? metalWall : id', t)
        self.assertIn('shown === "alloy" ? Theme.metalWall', read("system_files/usr/share/vertex/quickshell/facet/Wallpaper.qml"))
        dirs = [w[2] for w in theme_wallpapers()[0] if w[0] != "alloy"]
        self.assertEqual(len(dirs), len(set(dirs)))

    def test_old_choices_agree(self):
        """1.3: the shell and the helper give someone with an old picture the same new one."""
        t, h = read("system_files/usr/share/vertex/quickshell/facet/Theme.qml"), read("system_files/usr/bin/facet-wallpaper")
        shell = dict(re.findall(r'(\w+): "(\w+)"', re.search(r"oldWallpapers: \(\{(.*?)\}\)", t).group(1)))
        block = h[h.index("old_name() {"):]
        helper = {o: n for olds, n in re.findall(r"^        ([\w|]+)\) echo (\w+) ;;", block[:block.index("esac")], re.M) for o in olds.split("|")}
        self.assertEqual(shell, helper)
        self.assertTrue(set(shell.values()) <= {w[0] for w in theme_wallpapers()[0]})

    def test_every_picture_every_size(self):
        walls, sizes, _ = theme_wallpapers()
        self.assertEqual(len(walls), 17)
        self.assertGreaterEqual(len(sizes), 8)
        for wid, label, d in walls:
            meta = json.load(open(os.path.join(WALLS, d, "metadata.json")))
            self.assertEqual(meta["KPlugin"]["Id"], d)
            if wid != "alloy":
                self.assertEqual(meta["KPlugin"]["Name"], label)
            self.assertTrue(os.path.isfile(os.path.join(WALLS, d, "contents", "screenshot.jpg")))
            for w, h in sizes:
                p = os.path.join(WALLS, d, "contents", "images", "%dx%d.jpg" % (w, h))
                self.assertTrue(os.path.isfile(p), p)
                self.assertEqual(jpeg_size(p), (w, h), p)
                self.assertGreater(os.path.getsize(p), 20000, p)   # not blank

    def test_helper_names_match_theme(self):
        walls, _, t = theme_wallpapers()
        helper = read("system_files/usr/bin/facet-wallpaper")
        names = re.search(r'NAMES="([^"]+)"', helper).group(1).split()
        self.assertEqual(sorted(names), sorted(w[0] for w in walls))
        for wid, _, d in walls:
            self.assertIn("%s) echo %s ;;" % (wid, d), helper)
        settings = read("system_files/usr/bin/facet-settings")
        for wid, _, _ in walls:
            self.assertIn("wallpaper:" + wid, settings)
        build = read("build_files/build.sh")
        for _, _, d in walls:
            self.assertIn(d, build)
        self.assertIn('signInWallpaper: metalWall', t)

    def test_nothing_points_at_old_pictures(self):
        bad = re.compile(r"wallpapers/(FacetAurora|FacetSignIn|Vertex[A-Z])")
        for top in ("system_files", "build_files", "installer"):   # tests feed old paths in on purpose
            for dp, _, files in os.walk(os.path.join(ROOT, top)):
                for f in files:
                    p = os.path.join(dp, f)
                    if f.endswith((".jpg", ".png", ".svg", ".so")):
                        continue
                    try:
                        s = open(p, encoding="utf-8").read()
                    except UnicodeDecodeError:
                        continue
                    if os.path.basename(p) == "test_wallpapers_370.py":
                        continue
                    self.assertIsNone(bad.search(s), p)

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_shell_uses_the_set(self):
        w = open(os.path.join(QS, "Wallpaper.qml")).read()
        self.assertIn('Theme.wallpaperFile(shown === "on" ? "glow" : shown, width, height)', w)
        self.assertIn("Theme.wallpaperDir(m)", w)
        s = open(os.path.join(QS, "SignInView.qml")).read()
        self.assertIn("Theme.wallpaperFile(Theme.signInWallpaper", s)
        st = open(os.path.join(QS, "SettingsWindow.qml")).read()
        self.assertRegex(st, r'model: \[\{ id: "on", label: "Animated" \}\].*\.concat\(Theme\.wallpapers\)')
        self.assertIn('Ui.run(["facet-wallpaper", wp.modelData.id])', st)
        deck = open(os.path.join(QS, "ControlDeck.qml")).read()
        self.assertNotIn('"ridgeline"', deck)
        self.assertIn('Ui.openSettings("appearance")', deck)

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_holiday_themes_kept(self):
        w = open(os.path.join(QS, "Wallpaper.qml")).read()
        self.assertIn("Seasonal {", w)
        self.assertIn("season: Theme.season", w)
        self.assertTrue(os.path.isfile(os.path.join(QS, "Seasonal.qml")))
        t = open(os.path.join(QS, "Theme.qml")).read()
        self.assertIn("christmas:", t)
        self.assertIn("newyear:", t)

    def test_closest_shape_pick(self):
        """Same rule as Theme.wallpaperFile: closest aspect ratio wins."""
        import math
        _, sizes, _ = theme_wallpapers()

        def pick(w, h):
            r = w / h
            return min(sizes, key=lambda s: abs(math.log((s[0] / s[1]) / r)))
        self.assertEqual(pick(3440, 1440), (3440, 1440))
        self.assertEqual(pick(1920, 1080), (3840, 2160))
        self.assertIn(pick(1080, 1920), [(1440, 2560), (2160, 3840)])
        self.assertEqual(pick(1920, 1200), (2560, 1600))


if __name__ == "__main__":
    unittest.main(verbosity=1)
