#!/usr/bin/env python3
"""Alloy OS 4.3.0: themes, more colours and taskbar choices, Christmas backgrounds,
and snow that settles on the taskbar and on windows."""
import importlib.util
import json
import os
import re
import shutil
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
USR = os.path.join(HERE, "..", "system_files", "usr")
QS = os.path.join(USR, "share/vertex/quickshell")


def read(*p):
    with open(os.path.join(*p), encoding="utf-8") as f:
        return f.read()


THEME = read(QS, "facet/Theme.qml")


def themes():
    rows = re.findall(r'^        (\w+): +\{ label: "(\w+)".*?light: (true|false), panel: (\[.*?\]), strong: (\[.*?\]), win: "(#\w+)", win2: "(#\w+)", solid: "(#\w+)", text: "(#\w+)", dim: "(#\w+)", faint: "(#\w+)" \}', THEME, re.M)
    return {r[0]: r[1:] for r in rows}


def lum(h):
    v = []
    for i in (1, 3, 5):
        x = int(h[i:i + 2], 16) / 255
        v.append(x / 12.92 if x <= 0.03928 else ((x + 0.055) / 1.055) ** 2.4)
    return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2]


def contrast(a, b):
    a, b = sorted((lum(a), lum(b)), reverse=True)
    return (a + 0.05) / (b + 0.05)


class Look(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.t = t.name
        os.makedirs(self.t + "/bin")
        os.makedirs(self.t + "/state/facet")
        for n in ("gsettings", "plasma-apply-colorscheme", "kwriteconfig6"):
            with open(self.t + "/bin/" + n, "w") as f:
                f.write('#!/bin/sh\necho "%s $*" >> %s/log\n' % (n, self.t))
            os.chmod(self.t + "/bin/" + n, 0o755)
        src = read(USR, "bin/facet-look").replace("/usr/libexec/facet/common.sh", USR + "/libexec/facet/common.sh")
        with open(self.t + "/bin/facet-look", "w") as f:
            f.write(src)
        os.chmod(self.t + "/bin/facet-look", 0o755)
        self.env = dict(os.environ, HOME=self.t, XDG_STATE_HOME=self.t + "/state", PATH=self.t + "/bin:" + os.environ["PATH"], FACET_ROOT=self.t + "/none",
                        VERTEX_ACCENT_SHARE=self.t + "/none")
        self.env.pop("VERTEX_COMPOSITOR", None)

    def look(self, *a):
        r = subprocess.run(["bash", self.t + "/bin/facet-look", *a], env=self.env, capture_output=True, text=True)
        return r.returncode, r.stdout.strip()

    def log(self):
        p = self.t + "/log"
        return read(p) if os.path.exists(p) else ""

    def test_names_match_the_shell(self):
        order = re.findall(r'"(\w+)"', re.search(r"themeOrder: \[(.*?)\]", THEME).group(1))
        self.assertEqual(sorted(order), sorted(themes()))
        self.assertEqual(len(order), 10)       # 5.0: + halo
        for n in order:
            self.assertEqual(self.look("theme", n)[0], 0, n)
            self.assertEqual(self.look("theme", "status"), (0, n))
        self.assertEqual(self.look("theme", "nope")[0], 2)
        self.assertEqual(self.look("theme", "status"), (0, order[-1]))

    def test_halo_unless_you_pick(self):
        self.assertEqual(self.look("theme", "status"), (0, "alloy"))
        with open(self.t + "/state/facet/theme", "w") as f:
            f.write("$(rm -rf)\n")
        self.assertEqual(self.look("theme", "status"), (0, "alloy"))

    def test_other_apps_follow_light_and_dark(self):
        self.look("accent", "ember")
        self.look("theme", "night")
        open(self.t + "/log", "w").close()
        self.look("theme", "pine")                     # still a dark one: nothing else to change
        self.assertEqual(self.log(), "")
        self.look("theme", "light")
        self.assertIn("color-scheme prefer-light", self.log())
        self.assertIn("plasma-apply-colorscheme BreezeLight", self.log())
        self.assertIn("AccentColor 251,140,60", self.log())          # your accent survives the change
        self.look("theme", "black")
        self.assertIn("color-scheme prefer-dark", self.log())
        self.assertEqual(self.look("accent", "status")[1], "ember")

    def test_taskbar_choices(self):
        for k, v in (("size", "large"), ("apps", "center"), ("size", "small")):
            self.assertEqual(self.look("bar", k, v)[0], 0)
        self.assertEqual(sorted(self.look("bar", "status")[1].splitlines()), ["apps=center", "size=small"])
        for bad in (("size", "huge"), ("size", "small\nx=y"), ("nope", "on"), ("size",)):
            self.assertEqual(self.look("bar", *bad)[0], 2, bad)
        # every choice the shell knows is one facet-look takes
        block = re.search(r"barChoices: \(\{(.*?)\}\)", THEME, re.S).group(1)
        for k, vs in re.findall(r"(\w+): \[(.*?)\]", block):
            for v in re.findall(r'"(\w+)"', vs):
                self.assertEqual(self.look("bar", k, v)[0], 0, (k, v))

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_christmas_switches(self):
        self.assertEqual((self.look("snow", "status")[1], self.look("holiday-background", "status")[1]), ("on", "on"))
        self.look("snow", "off")
        self.look("holiday-background", "skip")
        self.assertEqual(self.look("snow", "status")[1], "off")
        self.assertRegex(read(self.t, "state/facet/holiday-background"), r"^20\d\d$")     # this year only
        self.assertEqual(self.look("holiday-background", "status")[1], "on")
        self.look("holiday-background", "off")
        self.look("holiday-background", "skip")
        self.assertEqual(self.look("holiday-background", "status")[1], "off")             # off stays off


class Shell(unittest.TestCase):
    def test_every_theme_can_be_read(self):
        for n, (label, light, panel, strong, win, win2, solid, text, dim, faint) in themes().items():
            s = "#%02x%02x%02x" % tuple(round(x * 255) for x in json.loads(strong)[:3])
            for back in (win, win2, s, solid):
                self.assertGreater(contrast(text, back), 10, (n, back))
                self.assertGreater(contrast(dim, back), 5, (n, back))
                self.assertGreater(contrast(faint, back), 3, (n, back))
            self.assertEqual(light == "true", lum(win) > 0.5, n)

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_dark_is_what_it_always_was(self):
        self.assertEqual(themes()["dark"][2:], ("[0.07, 0.09, 0.16, 0.80]", "[0.05, 0.07, 0.12, 0.94]", "#0d1222", "#080a14", "#06080d", "#eef2ff", "#9aa6c4", "#64708f"))
        self.assertIn('property string themeName: "halo"', THEME)

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_no_fixed_white_layers_left_on_panels(self):
        fine = {"Theme", "Seasonal", "BigScreen", "SignInView", "LockScreen", "DesktopLayer", "Welcome", "Snip", "SnipEditor", "Wallpaper"}
        for d in ("facet", "facet-files", "facet-write", "facet-mail", "facet-bandbox"):
            for f in sorted(os.listdir(os.path.join(QS, d))):
                if f.endswith(".qml") and f[:-4] not in fine:
                    for l in read(QS, d, f).splitlines():
                        if "Qt.rgba(1, 1, 1," in l and "Theme.light" not in l:
                            self.assertRegex(l, r"windowsOnly|0\.28\)|0\.55\)", (f, l.strip()))

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_pictures_keep_white_writing(self):
        self.assertIn("Theme.onPicture = true", read(QS, "facet/LockScreen.qml"))
        self.assertIn("onWelcomeOpenChanged: Theme.onPicture", read(QS, "facet/Ui.qml"))
        self.assertIn("Theme.onPicture = true", read(QS, "facet-media/shell.qml"))

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_christmas_background(self):
        walls = re.findall(r'"(\w+)"', re.search(r"christmasWalls: \[(.*?)\]", THEME).group(1))
        self.assertEqual(len(walls), 6)
        for w in walls:
            self.assertIn('{ id: "%s",' % w, THEME)
        self.assertIn('picked !== "own"', THEME)                                  # never over your own photo
        self.assertIn("Theme.shownWall(mode)", read(QS, "facet/Wallpaper.qml"))

    @unittest.skipUnless(shutil.which("node"), "needs node")
    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_where_the_snow_lies(self):
        q = read(QS, "facet/SnowPile.qml")
        fn = q[q.index("    function work("):q.index("    // one slow tick")]
        js = "var barTop = 1378;\n" + fn + """
        var w = (id, g, more) => Object.assign({ id: id, g: g, min: false, here: true, active: false, z: 0 }, more);
        var r = l => work(l, 3440, 1440);
        console.log(JSON.stringify([
            r([w("a", [100, 200, 800, 600])]),
            r([w("max", [0, 0, 3440, 1378]), w("wide", [0, 300, 3440, 500]), w("min", [1, 300, 500, 500], { min: true }), w("else", [1, 300, 500, 500], { here: false }), { id: "none", here: true }]),
            r([w("back", [100, 200, 1000, 600], { z: 1 }), w("front", [400, 100, 300, 600], { z: 2 })]),
            r([w("back", [100, 200, 1000, 600], { z: 1 }), w("max", [0, 0, 3440, 1378], { active: true })]),
            r([w("off", [-200, 200, 800, 600])]),
            r([w("under", [100, 200, 1000, 600], { active: true }), w("newer", [400, 100, 300, 600], { z: 2 })])
        ]))"""
        a, b, c, d, e, f = json.loads(subprocess.run(["node", "-e", js], capture_output=True, text=True, check=True).stdout)
        self.assertEqual(a["a"]["segs"], [[100, 900, False, False]])
        self.assertEqual(b, {})                                                    # maximised, full width, minimised, elsewhere
        self.assertEqual(c["back"]["segs"], [[100, 400, False, True], [700, 1100, True, False]])      # not on the window in front
        self.assertEqual(d, {})                                                    # nothing shows over a maximised window
        self.assertEqual(e["off"]["segs"], [[0, 600, True, False]])
        self.assertEqual(f["under"]["segs"], [[100, 1100, False, False]])          # the one you use is in front

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_snow_never_gets_in_the_way(self):
        q = read(QS, "facet/SnowPile.qml")
        self.assertIn("mask: Region { }", q)                                        # clicks go through
        self.assertIn("showing: Theme.snowPile && !full", q)                                          # not over games
        self.assertIn("WlrKeyboardFocus.None", q)
        self.assertRegex(read(QS, "facet/shell.qml"), r'Theme\.season === "christmas"\n\s+SnowPile')


class Bridge(unittest.TestCase):
    def test_front_to_back_and_overview(self):
        spec = importlib.util.spec_from_file_location("nw", os.path.join(USR, "libexec/facet/niri-windows.py"))
        m = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(m)
        s = m.State()
        s.apply({"WorkspacesChanged": {"workspaces": [{"id": 1, "idx": 1, "name": None, "output": "DP-1", "is_active": True, "is_focused": True}]}})
        win = lambda i, t: {"id": i, "app_id": "a", "title": "t", "workspace_id": 1, "is_focused": False, "focus_timestamp": t,
                            "layout": {"tile_pos_in_workspace_view": [10, 20], "window_size": [300, 200], "window_offset_in_tile": [0, 0]}}
        s.apply({"WindowsChanged": {"windows": [win(1, {"secs": 50, "nanos": 1}), win(2, {"secs": 40, "nanos": 9}), win(3, None)]}})
        z = lambda: {w["id"][-2]: w.get("z") for w in s.taskbar_list()}
        self.assertEqual(z(), {"1": 3, "2": 2, "3": 1})
        self.assertTrue(s.apply({"WindowFocusTimestampChanged": {"id": 2, "focus_timestamp": {"secs": 60, "nanos": 0}}}))
        self.assertEqual(z(), {"1": 2, "2": 3, "3": 1})
        s.apply({"OverviewOpenedOrClosed": {"is_open": True}})
        self.assertFalse(any("g" in w for w in s.taskbar_list()))
        s.apply({"OverviewOpenedOrClosed": {"is_open": False}})
        self.assertTrue(all("g" in w for w in s.taskbar_list()))


if __name__ == "__main__":
    unittest.main(verbosity=1)
