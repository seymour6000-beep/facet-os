#!/usr/bin/env python3
"""5.0.0 "Halo": the new look, and the one-time change to it."""
import glob
import os
import re
import stat
import subprocess
import tempfile
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
USR = os.path.join(ROOT, "system_files", "usr")
QS = os.path.join(USR, "share/vertex/quickshell/facet")


def read(*p):
    return open(os.path.join(*p), encoding="utf-8").read()


THEME = read(QS, "Theme.qml")


class Upgrade(unittest.TestCase):
    """facet-look upgrade, with the real facet-wallpaper, in a made-up home."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.st = os.path.join(self.tmp.name, "state", "facet")
        self.bin = os.path.join(self.tmp.name, "bin")
        os.makedirs(self.st)
        os.makedirs(self.bin)
        for n in ("facet-look", "facet-wallpaper"):
            t = read(USR, "bin", n).replace("source /usr/libexec/facet/common.sh", 'FACET_STATE="$XDG_STATE_HOME/facet"; mkdir -p "$FACET_STATE"')
            t = t.replace("/usr/libexec/facet/niri-config", "true")
            p = os.path.join(self.bin, n)
            with open(p, "w") as f:
                f.write(t)
            os.chmod(p, os.stat(p).st_mode | stat.S_IXUSR)

    def run_(self, *a):
        env = dict(os.environ, XDG_STATE_HOME=os.path.join(self.tmp.name, "state"), HOME=self.tmp.name, VERTEX_COMPOSITOR="niri",
                   VERTEX_ACCENT_SHARE="/nonexistent", PATH=self.bin + ":/usr/bin:/bin")
        r = subprocess.run(["facet-look", *a], capture_output=True, text=True, env=env, timeout=60, executable=os.path.join(self.bin, "facet-look"))
        self.assertEqual(r.returncode, 0, r.stderr)
        return r.stdout.strip()

    def have(self, **kw):
        for k, v in kw.items():
            with open(os.path.join(self.st, k.replace("_", "-")), "w") as f:
                f.write(v + "\n")

    def now(self):
        w = os.path.join(self.st, "wallpaper")
        return [self.run_(k, "status") for k in ("theme", "corners", "taskbar", "icons")] + [read(w).strip() if os.path.exists(w) else ""]

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_changes_to_halo_and_back(self):
        self.have(theme="plum", corner_style="gem", taskbar_style="glow", wallpaper="rockies", accent="ember", taskbar_options="size=large")
        self.run_("upgrade")
        self.assertEqual(self.now(), ["halo", "halo", "halo", "lines", "halo"])
        self.assertEqual(read(self.st, "accent").strip(), "ember")
        self.assertEqual(read(self.st, "taskbar-options").strip(), "size=large")
        self.run_("whole", "classic")
        self.assertEqual(self.now(), ["plum", "gem", "glow", "crystal", "rockies"])
        self.run_("whole", "halo")
        self.assertEqual(self.now(), ["halo", "halo", "halo", "lines", "halo"])

    def test_only_once(self):
        self.run_("upgrade")
        self.run_("theme", "slate")
        self.run_("corners", "soft")
        self.run_("upgrade")
        self.assertEqual(self.now()[:2], ["slate", "soft"])

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_nothing_picked_before_means_the_old_defaults(self):
        self.run_("upgrade")
        self.assertEqual(self.now(), ["halo", "halo", "halo", "lines", "halo"])
        self.run_("whole", "classic")
        self.assertEqual(self.now(), ["dark", "cut", "vertex", "crystal", "on"])

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_rounded_marker_from_old_versions(self):
        self.have(round_corners="")
        self.run_("upgrade")
        self.assertEqual(self.now()[1], "halo")
        self.assertFalse(os.path.exists(os.path.join(self.st, "round-corners")))      # app frames follow it
        self.run_("whole", "classic")
        self.assertEqual(self.now()[1], "round")

    def test_your_own_photo_stays(self):
        pic = os.path.join(self.tmp.name, "me.jpg")
        open(pic, "w").close()
        self.have(wallpaper="own", own_picture=pic)
        self.run_("upgrade")
        self.assertEqual(self.now()[4], "own")

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_switching_keeps_your_photo_too(self):
        pic = os.path.join(self.tmp.name, "me.jpg")
        open(pic, "w").close()
        self.have(wallpaper="own", own_picture=pic)
        self.run_("whole", "halo")
        self.assertEqual(self.now()[4], "own")

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_two_at_once(self):
        self.have(theme="plum", corner_style="gem", taskbar_style="glow", wallpaper="rockies")
        import threading
        ts = [threading.Thread(target=self.run_, args=("upgrade",)) for _ in range(4)]
        [t.start() for t in ts]
        [t.join() for t in ts]
        self.assertEqual(read(self.st, "look-4"), "theme=plum\ncorners=gem\ntaskbar=glow\nwallpaper=rockies\n")
        self.assertEqual(self.now(), ["halo", "halo", "halo", "lines", "halo"])

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_damaged_notes_do_no_harm(self):
        self.have(theme="$(touch x)", look_4="theme=../../x\ncorners=$(rm)\ntaskbar=--help\nwallpaper=;ls")
        self.run_("whole", "classic")
        self.assertEqual(self.now(), ["dark", "cut", "vertex", "crystal", "on"])

    def test_who_runs_it(self):
        self.assertIn('Component.onCompleted: Quickshell.execDetached(["facet-look", "upgrade"])', read(QS, "shell.qml"))      # arrives while signed in
        n = read(USR, "bin/vertex-niri-session")
        self.assertLess(n.index("facet-look upgrade"), n.index("export VERTEX_CORNER_STYLE"))
        self.assertLess(n.index('> "$STATE/wallpaper"'), n.index("facet-look upgrade"))
        self.assertIn("facet-look upgrade 9>&- || true", read(USR, "bin/facet-session"))


class Look(unittest.TestCase):
    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_every_part_starts_from_halo(self):
        for f in ("facet-files", "facet-photos", "vertex-browser", "facet-mail", "facet-player", "facet-bandbox", "facet-write"):
            self.assertIn("|| style=halo; }", read(USR, "bin", f), f)
        for t in ('themeName: "halo"', 'taskbarStyle: "halo"', 'iconStyle: "lines"'):
            self.assertIn("property string " + t, THEME)
        self.assertIn('=== "1" ? "round" : "halo"', read(USR, "share/vertex/browser/Theme.qml"))
        d = read(ROOT, "build_files/vertex-qtdeco/vertexdeco.cpp")
        self.assertIn('QLatin1String("halo")', d)
        self.assertEqual(d.count("{"), d.count("}"))

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_the_line_goes_wherever_the_panels_go(self):
        b = read(ROOT, "build_files/build.sh")
        for l in b.splitlines():
            if re.match(r"for f in Theme .*\b(Glass|Prism)\b", l):
                self.assertIn(" HaloLine ", l)
        self.assertIn("facet/HaloLine.qml /usr/share/vertex/browser/HaloLine.qml", b)
        g = [l for l in b.splitlines() if "SignInView Seasonal" in l][0]
        self.assertIn("HaloStroke", g)

    def test_panels_lift_out_of_it(self):
        for f in ("Launcher", "ControlDeck", "PowerMenu", "CalendarFlyout", "WeatherFlyout", "TaskbarMenu", "ClipboardPanel", "EmojiPanel", "ReportQuick"):
            t = read(QS, f + ".qml")
            self.assertEqual(t.count("LiftCard {"), 1, f)
            self.assertRegex(t.split("LiftCard {")[1][:1400], r"\bgap\b", f)
        self.assertIn("liftable: !atPointer", read(QS, "TaskbarMenu.qml"))

    def test_browser_has_what_its_panels_use(self):
        bt = read(USR, "share/vertex/browser/Theme.qml")
        for n in set(re.findall(r"Theme\.(\w+)", read(QS, "HaloLine.qml") + read(QS, "Prism.qml"))):
            self.assertRegex(bt, r"(property \w+|function) %s\b" % n, n)

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_taskbar_leaves_windows_and_clicks_alone(self):
        b = read(QS, "Taskbar.qml")
        self.assertIn("exclusiveZone: Ui.taskbarAutoHide ? 0 : barH", b)       # not the room for the peak
        self.assertIn("mask: Region { item: bar.shown ? panel : edge }", b)
        self.assertIn("bar.implicitHeight + 2 + (bar.halo ? 16 : 0)", b)       # auto-hide: nothing left showing

    def test_desktop_icons_stay_white_on_a_light_theme(self):
        self.assertIn("root.plateInk", read(QS, "Wallpaper.qml"))      # Alloy: on plates of their own, readable over any picture
        self.assertIn("Theme.light && !overWall", read(QS, "Icon.qml"))

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_christmas_snow_leaves_the_light_showing(self):
        self.assertIn("halo ? -6 : 0", read(QS, "Taskbar.qml"))
        self.assertIn("bump: peak", read(QS, "SnowPile.qml"))

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_settings_can_go_back(self):
        s = read(QS, "SettingsWindow.qml")
        self.assertIn('Ui.run(["facet-look", "whole", Theme.lifts ? "classic" : "halo"])', s)
        self.assertIn('Ui.run(["facet-look", "icons", on ? "lines" : "crystal"])', s)
        self.assertIn('"icons"', re.search(r"LOOK = \((.*?)\)", read(USR, "libexec/facet/backup.py")).group(1))


class Icons(unittest.TestCase):
    HALO = os.path.join(USR, "share/icons/Halo")

    def test_list_matches_the_files(self):
        names = read(self.HALO, "names").split()
        files = [os.path.relpath(p, os.path.join(self.HALO, "scalable"))[:-4] for p in glob.glob(self.HALO + "/scalable/*/*.svg")]
        self.assertEqual(sorted(names), sorted(files))
        self.assertGreater(len(names), 250)

    def test_same_names_as_the_crystal_ones(self):
        for c in ("apps", "places", "mimetypes", "categories"):
            have = set(os.listdir(os.path.join(self.HALO, "scalable", c)))
            want = set(os.listdir(os.path.join(USR, "share/icons/Facet/scalable", c)))
            self.assertEqual(want - have, set(), c)

    def test_they_are_whole_drawings(self):
        import xml.dom.minidom
        for p in glob.glob(self.HALO + "/scalable/*/*.svg"):
            xml.dom.minidom.parse(p)


if __name__ == "__main__":
    unittest.main(verbosity=1)
