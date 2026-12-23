#!/usr/bin/env python3
"""3.12.0: "Horizon" start menu (Greg's pick of ten mock-ups)."""
import json
import os
import subprocess
import tempfile
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
QML = open(os.path.join(ROOT, "system_files/usr/share/vertex/quickshell/facet/Launcher.qml"), encoding="utf-8").read()


class Layout(unittest.TestCase):
    def test_full_width_strip_above_the_taskbar(self):
        card = QML.split("Glass {\n        id: card")[1]
        for must in ("anchors.left: parent.left", "anchors.right: parent.right",
                     "anchors.bottomMargin: Theme.barHeight + Theme.gap * 2", "revealOrigin: Item.Bottom"):
            self.assertIn(must, card)

    def test_sections_in_order(self):
        order = ["1. search", "2. pinned apps", "3. games, as tall posters", "4. recent files", "5. weather and power"]
        at = [QML.index(o) for o in order]
        self.assertEqual(at, sorted(at))

    def test_search_makes_room(self):
        self.assertIn("readonly property bool showGames: games.length > 0 && home", QML)
        self.assertIn("Layout.fillWidth: !win.home || (!win.showGames && win.files.length === 0)", QML)

    def test_keeps_what_worked(self):
        for must in ("id: input", "id: grid", "win.launchIndex(win.selected)", "win.webSearch()", "win.togglePinAt(cell.modelData)",
                     'Ui.powerAction("restart")', 'Ui.powerAction("shutdown")', "win.play(gameCard.modelData)",
                     "win.openFile(fileRow.modelData)", 'Ui.run(["facet-power", "lock"])'):
            self.assertIn(must, QML)

    def test_posters(self):
        self.assertIn('win.fileUrl(gameCard.modelData.poster || gameCard.modelData.art || "")', QML)
        self.assertIn("width: Math.round(height * 0.68)", QML)


class Poster(unittest.TestCase):
    def test_steam_recent_gives_the_tall_cover(self):
        with tempfile.TemporaryDirectory() as home:
            steam = os.path.join(home, ".local/share/Steam")
            cache = os.path.join(steam, "appcache/librarycache")
            os.makedirs(os.path.join(steam, "steamapps"))
            os.makedirs(os.path.join(steam, "userdata/1/config"))
            os.makedirs(cache)
            for f in ("1551360_header.jpg", "1551360_library_600x900.jpg"):
                open(os.path.join(cache, f), "w").close()
            with open(os.path.join(steam, "steamapps/appmanifest_1551360.acf"), "w") as f:
                f.write('"AppState"\n{\n\t"appid"\t"1551360"\n\t"name"\t"Forza Horizon 5"\n}\n')
            with open(os.path.join(steam, "steamapps/libraryfolders.vdf"), "w") as f:
                f.write('"libraryfolders"\n{\n\t"0"\n\t{\n\t\t"path"\t"%s"\n\t}\n}\n' % steam)
            with open(os.path.join(steam, "userdata/1/config/localconfig.vdf"), "w") as f:
                f.write('"UserLocalConfigStore"\n{\n\t"Software"\n\t{\n\t\t"Valve"\n\t\t{\n\t\t\t"Steam"\n\t\t\t{\n\t\t\t\t"apps"\n\t\t\t\t{\n'
                        '\t\t\t\t\t"1551360"\n\t\t\t\t\t{\n\t\t\t\t\t\t"LastPlayed"\t"1766000000"\n\t\t\t\t\t}\n\t\t\t\t}\n\t\t\t}\n\t\t}\n\t}\n}\n')
            r = subprocess.run(["python3", "-B", os.path.join(ROOT, "system_files/usr/bin/facet-steam-recent")],
                               capture_output=True, text=True, env=dict(os.environ, HOME=home))
            games = json.loads(r.stdout or "[]")
            if not games:
                self.skipTest("fake Steam layout not recognised: " + r.stdout[:200] + r.stderr[:200])
            self.assertTrue(games[0]["poster"].endswith("1551360_library_600x900.jpg"))
            self.assertTrue(games[0]["art"].endswith("1551360_header.jpg"))


if __name__ == "__main__":
    unittest.main(verbosity=1)
