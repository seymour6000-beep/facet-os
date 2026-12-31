"""3.0.0: scenes (Alloy Core puts everything on and takes it off again), the shifter and the
Live desktop."""
import json
import os
import re
import sys
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
sys.dont_write_bytecode = True
sys.path.insert(0, HERE)
import test_600  # noqa: E402

QML = os.path.join(ROOT, "system_files/usr/share/vertex/quickshell/facet")


def read(p):
    with open(os.path.join(ROOT, p), encoding="utf-8") as f:
        return f.read()


class Scenes(test_600.Engine):
    """With Core itself, in a made-up home."""

    def setUp(self):
        super().setUp()
        self.tool("bin/facet-wallpaper", 'case "$1" in current) cat $T/wall 2>/dev/null || echo own;; *) echo "$1" > $T/wall; echo "wall $1" >> $T/did;; esac')

    def left(self):
        return os.path.exists(self.t + "/home/.local/state/alloy-core/scene.json")

    def test_five_to_start_with(self):
        self.start()
        s = self.ask("status")
        self.assertEqual([x["id"] for x in s["scenes"]], ["racing", "gaming", "music", "movie", "quiet", "building"])
        self.assertIsNone(s["scene"])

    def test_on_and_back_to_neutral(self):
        self.start()
        self.assertEqual(self.ask("scene", scene="quiet")["scene"]["name"], "Quiet")
        self.until(lambda: {"dnd on", "volume 30%", "eq quiet", "wall dunes"} <= set(self.did()))
        self.assertEqual(self.ask("status")["scene"], "quiet")
        self.ask("scene-off")
        self.until(lambda: {"dnd off", "volume 85%", "eq off", "wall own"} <= set(self.did()))
        self.until(lambda: not self.left())
        self.assertIsNone(self.ask("status")["scene"])

    def test_from_one_to_another_and_back_to_how_it_was_first(self):
        self.start()
        self.ask("scene", scene="racing")
        self.until(lambda: "wall redrock" in self.did() and "dnd on" in self.did() and "eq engines" in self.did())
        self.ask("scene", scene="music")            # no Do not disturb: that goes back
        self.until(lambda: "wall alloycopper" in self.did() and "eq music" in self.did() and "dnd off" in self.did())
        self.ask("scene-off")
        self.until(lambda: self.did()[-1:] and "wall own" in self.did() and "eq off" in self.did() and not self.left())
        self.assertNotIn("eq engines", self.did()[self.did().index("eq music"):], "neutral isn't the scene before")

    def test_over_a_power_cut(self):
        self.start()
        self.ask("scene", scene="quiet")
        self.until(lambda: "wall dunes" in self.did())
        self.p.kill()
        self.p.wait()
        self.start()
        self.assertEqual(self.ask("status")["scene"], "quiet")
        self.ask("scene-off")
        self.until(lambda: "volume 85%" in self.did() and "wall own" in self.did())

    def test_a_games_own_volume_inside_a_scene(self):
        self.steam()
        self.start()
        self.ask("game", game="270880", settings={"volume": 60})
        self.ask("scene", scene="quiet")
        self.until(lambda: "wall dunes" in self.did())
        self.play()
        self.until(lambda: "volume 60%" in self.did())
        self.ask("scene-off")                       # while playing: the game's volume stays
        self.until(lambda: "wall own" in self.did() and not self.left())
        self.assertEqual([x for x in self.did() if x.startswith("volume")], ["volume 30%", "volume 60%"])
        self.quit()
        self.until(lambda: "volume 85%" in self.did())

    def test_changing_the_one_thats_on(self):
        self.start()
        self.ask("scene", scene="quiet")
        self.until(lambda: "wall dunes" in self.did())
        q = [x for x in self.ask("status")["scenes"] if x["id"] == "quiet"][0]
        q["do"] = {"volume": 10}
        self.assertTrue(self.ask("scene-save", scene=q)["ok"])
        self.until(lambda: "volume 10%" in self.did() and "wall own" in self.did() and "dnd off" in self.did())
        self.ask("scene-remove", scene="quiet")
        self.until(lambda: "volume 85%" in self.did())
        self.assertEqual(len(self.ask("status")["scenes"]), 5)

    def test_six_fit_and_nothing_odd_gets_in(self):
        self.start()
        self.ask("scene-remove", scene="building")
        self.assertTrue(self.ask("scene-save", scene={"id": "s1", "name": "Homework", "do": {}})["ok"])
        self.assertFalse(self.ask("scene-save", scene={"id": "s2", "name": "One more", "do": {}})["ok"])
        for q in ({"id": "s1"}, {"id": "../x", "name": "x"}, "x", None):
            self.assertFalse(self.ask("scene-save", scene=q)["ok"], q)
        self.assertFalse(self.ask("scene", scene="nope")["ok"])
        self.assertFalse(self.ask("scene")["ok"])


class Shell(unittest.TestCase):
    def q(self, n):
        return read("system_files/usr/share/vertex/quickshell/facet/" + n)

    def test_apps_open_only_when_you_shift(self):
        s = self.q("Scenes.qml")
        self.assertEqual(s.count("starter.go("), 1)
        self.assertIn("if (!again) starter.go(s);", s)
        self.assertIn("if (!scene || scenes.on !== scene.id) return;", s)

    def test_the_gears_match_core(self):
        n = re.search(r"GEARS: usize = (\d+)", read("build_files/alloy-core/src/rules.rs")).group(1)
        self.assertIn("readonly property int room: %s" % n, self.q("Scenes.qml"))

    def test_every_picture_and_icon_exists(self):
        core, shapes, theme = read("build_files/alloy-core/src/rules.rs"), self.q("Shapes.js"), self.q("Theme.qml")
        for i in re.findall(r'"icon": "([a-z-]+)"', core) + re.search(r"icons: \[(.*?)\]", self.q("ScenesSection.qml")).group(1).replace('"', "").split(", "):
            self.assertIn('"%s":[' % i, shapes)
        for p in re.findall(r'"picture": "([a-z]+)"', core.split("#[cfg(test)]")[0]):
            self.assertIn('{ id: "%s"' % p, theme)

    def test_the_rail_rests_while_a_window_fills_the_screen(self):
        s = self.q("LiveRail.qml")
        self.assertIn("readonly property bool awake: Live.on && !hold && visible", s)
        self.assertIn('running: rail.awake && Live.has("pc")', s)

    def test_the_desktop_starts_without_them(self):
        self.assertIn('Qt.resolvedUrl("Shifter.qml")', self.q("shell.qml"))
        self.assertIn('Qt.resolvedUrl("LiveRail.qml")', self.q("Wallpaper.qml"))


# only the tests above, not test_600's own over again
for n in [n for n in dir(test_600.Engine) if n.startswith("test_")]:
    if n not in Scenes.__dict__:
        setattr(Scenes, n, None)

if __name__ == "__main__":
    unittest.main(argv=[sys.argv[0]] + (sys.argv[1:] or ["Scenes", "Shell"]))
