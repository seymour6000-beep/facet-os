#!/usr/bin/env python3
"""5.5.0: "Lift", the new Settings window (Greg's pick of four mock-ups)."""
import os
import re
import unittest

QS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                  "system_files/usr/share/vertex/quickshell/facet")


def read(f):
    return open(os.path.join(QS, f), encoding="utf-8").read()


S = read("SettingsWindow.qml")
PAGES = re.findall(r'\{ id: "(\w+)", +label: "([^"]+)", +facet: "([^"]+)", +group: "(\w+)", +blurb: "[^"]+" \}', S)
GROUPS = re.findall(r'\{ key: "(\w+)", +title: "([^"]+)", +facet: "([^"]+)" \}', S)


class Pages(unittest.TestCase):
    ALL = ("display sound equalizer power bluetooth internet look appearance taskbar snapping weather gaming controllers keyboard mouse phone apps "
           "startup eachgame rules core notify printers storage files security time access account backup updates about corsair tablet scenes live").split()

    def test_nothing_was_lost(self):
        self.assertEqual(sorted(p[0] for p in PAGES), sorted(self.ALL))

    def test_every_page_has_its_contents(self):
        for p in self.ALL:
            self.assertRegex(S, r'(?:visible|shown): (?:win\.visible && )?Ui\.settingsPage === "%s"' % p, p)

    def test_every_page_is_in_a_group(self):
        keys = [g[0] for g in GROUPS]
        self.assertEqual(len(keys), 6)
        self.assertEqual(sorted(set(p[3] for p in PAGES)), sorted(keys))

    def test_icons_exist(self):
        icons = os.path.join(QS, "../../../facet/icons")
        for f in [p[2] for p in PAGES] + [g[2] for g in GROUPS]:
            self.assertTrue(os.path.isfile(os.path.join(icons, f + ".svg")), f)

    def test_pages_opened_from_elsewhere_exist(self):
        ids = {p[0] for p in PAGES}
        for f in os.listdir(QS):
            if f.endswith(".qml"):
                t = read(f)
                for m in re.findall(r'openSettings\("(\w+)"\)', t) + re.findall(r'Ui\.settingsPage = "(\w+)"', t):
                    self.assertIn(m, ids, f)

    def test_kdes_settings_are_gone(self):                          # 6.0.1 (was a row called Advanced)
        self.assertNotIn("openAdvanced", S)
        self.assertNotIn("advanced-settings", S)


class Lift(unittest.TestCase):
    def test_rises_from_the_line(self):
        self.assertIn("    LinePanel { id: panel; y: win.ground;", S)          # Aphelion: the line goes around it
        self.assertIn("Ui.settingsOpen ||", re.search(r"away: (.*)", read("Taskbar.qml")).group(1))       # (so the taskbar lets go of it)
        self.assertIn("exclusionMode: ExclusionMode.Ignore", S)
        self.assertIn("win.height - Math.max(Ui.oskHeight, Theme.barHeight + Theme.gap)", S)

    def test_the_taskbar_still_takes_clicks(self):
        self.assertIn("mask: Region { item: catcher }", S)
        self.assertIn("height: parent.height - Theme.barHeight - Theme.gap\n        onClicked: Ui.settingsOpen = false", S)

    def test_one_panel_at_a_time(self):
        u = read("Ui.qml")
        self.assertIn("onTakesOverChanged: if (takesOver > 0) settingsOpen = false", u)
        line = re.search(r"property int takesOver: (.*)", u).group(1)
        for w in ("launcherOpen", "deckOpen", "powerOpen", "weatherOpen", "calendarOpen", "menuOpen"):
            self.assertIn(w, line)
        for w in ("clipboardOpen", "emojiOpen"):                    # these type into Settings
            self.assertNotIn(w, line)

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_no_peak_behind_it(self):
        self.assertIn("!(Theme.lifts && (Ui.liftOpen || Ui.settingsLift))", read("Taskbar.qml"))

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_notifications_beside_or_on_top(self):
        self.assertIn("liftable: !root.full && !(Ui.settingsLift && win.width < 2700)", read("Notifications.qml"))


if __name__ == "__main__":
    unittest.main()
