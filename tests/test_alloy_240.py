"""Alloy 2.4: the Bridge taskbar, and one scene from the start-up screen to the desktop."""
import os
import re
import subprocess
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SF = os.path.join(ROOT, "system_files/usr/")
QS = SF + "share/vertex/quickshell/facet/"
PLY = SF + "share/plymouth/themes/facet/"


def read(p, how="r"):
    with open(p, how, **({} if "b" in how else {"encoding": "utf-8"})) as f:
        return f.read()


class Taskbar(unittest.TestCase):
    def test_every_choice_is_known_everywhere(self):
        row = re.search(r"barChoices: \(\{(.*?)\}\)", read(QS + "Theme.qml"), re.S).group(1)
        page, tool = read(QS + "SettingsWindow.qml"), read(SF + "bin/facet-look").replace("/usr/libexec/facet/common.sh", SF + "libexec/facet/common.sh")
        choices = {k: re.findall(r'"(\w+)"', v) for k, v in re.findall(r"(\w+): \[(.*?)\]", row)}
        self.assertEqual(choices["clock"], ["center", "left", "right"])            # the first is what you get
        self.assertEqual(choices["apps"], ["left", "center", "right"])
        with tempfile.TemporaryDirectory() as d:
            env = dict(os.environ, HOME=d, XDG_STATE_HOME=d)
            with open(d + "/look", "w") as f:
                f.write(tool)
            tool = d + "/look"
            for k, vs in choices.items():
                self.assertRegex(page, r'win\.(setBar|nextBar)\("%s"' % k)
                for v in vs:
                    self.assertEqual(subprocess.run(["bash", tool, "bar", k, v], env=env, capture_output=True).returncode, 0, (k, v))
            self.assertNotEqual(subprocess.run(["bash", tool, "bar", "clock", "top"], env=env, capture_output=True).returncode, 0)
            for a in (("gap", "16"), ("edges", "off")):
                subprocess.run(["bash", tool, "snap", *a], env=env, check=True)
            self.assertEqual(sorted(read(d + "/facet/snap-options").split()), ["edges=off", "gap=16"])
            self.assertNotEqual(subprocess.run(["bash", tool, "snap", "gap", "900"], env=env, capture_output=True).returncode, 0)

    def test_windows_and_clicks_are_left_alone(self):
        t = read(QS + "Taskbar.qml")
        self.assertIn("exclusiveZone: Ui.taskbarAutoHide ? 0 : barH", t)           # not the room the clock stands in
        self.assertIn("y: bar.shown ? bar.implicitHeight - block.height : 0;", t)          # only the block's own part takes clicks
        # a Region doesn't follow an item whose parent moves: the blur would sit above the bar (it did, in 2.4's test build)
        self.assertIn("Region { id: barGlass; y: bar.headroom; width: bar.width; height: bar.barH }", t)
        self.assertIn("if (w.g[1] + w.g[3] > sh - barH - headroom + 2", t)          # it comes down for a window

    def test_the_song_can_never_take_the_taskbar_down(self):
        self.assertIn('source: Qt.resolvedUrl("SongChip.qml")', read(QS + "Taskbar.qml"))
        for f in os.listdir(QS):
            if f.endswith(".qml") and f not in ("SongChip.qml", "LiveRail.qml"):      # (3.0: LiveRail is loaded by its file name too, by Wallpaper.qml)
                self.assertNotIn("Services.Mpris", read(QS + f), f)


class TheWayIn(unittest.TestCase):
    def test_the_same_pictures(self):
        for a, b in (("back.png", "boot-back.png"), ("block.png", "boot-block.png")):
            from PIL import Image
            self.assertEqual(Image.open(PLY + a).convert("RGBA").tobytes(), Image.open(QS + b).convert("RGBA").tobytes(), a)

    def test_the_same_places(self):
        s, c = read(PLY + "facet.script"), read(QS + "Curtain.qml")
        for there, here in (("TOP + 754 * S", "curtain.top0 + 754 * curtain.s"), ("TOP + 290 * S", "curtain.top0 + 290 * curtain.s"),
                            ("TOP + 518 * S", "curtain.top0 + 518 * curtain.s"), ("TOP + 813 * S", "curtain.top0 + 813 * curtain.s"), ("606 * S", "606 +"), ("646 * S", "-646 -")):
            self.assertIn(there, s)
            self.assertIn(here, c)

    def test_nothing_global_is_used_twice(self):
        """in the start-up script a name set inside a function is the same one everywhere"""
        s = re.sub(r"//.*", "", read(PLY + "facet.script"))
        lists = set(re.findall(r"^\s*(\w+)\[\w+\] =", s, re.M))
        plain = set(re.findall(r"^\s*(\w+) =", s, re.M))
        self.assertEqual(lists & plain, set())

    def test_the_curtain_ends_as_the_taskbar(self):
        c = read(QS + "Curtain.qml")
        self.assertIn("bar: Theme.barHeight + Theme.gap", c)
        self.assertIn("edge: lift * (height - bar)", c)

    def test_a_locked_screen_stays_covered(self):
        e = read(SF + "share/vertex/greeter/early.qml")
        self.assertRegex(e, r"cover: root\.open \|\| !root\.up \? 1 : 0")
        self.assertIn("color: Theme.plateBottom", e)
        wait = int(re.search(r"id: cover\s+interval: Theme\.reduceMotion \? 1 : (\d+)", e).group(1))
        fade = int(re.search(r"Behavior on cover \{ NumberAnimation \{ duration: Theme\.reduceMotion \? 0 : (\d+)", e).group(1))
        self.assertGreater(wait, fade)                     # it opens only once it's covered

    def test_the_list_beside_a_snapped_window_is_made_first(self):
        """a window that closed itself while it was being made came back empty the next time"""
        s = read(QS + "SnapLayer.qml")
        self.assertIn('else if (m.t === "assist") offer(m);', s)
        self.assertRegex(s, r"assist = w\.length > 0 && m\.places\.length > 0 \? m : null")
        self.assertNotRegex(s, r"onCompleted: [^\n]*snap\.assist = null")

    def test_a_held_key_pastes_once(self):
        s = read(SF + "share/vertex/quickshell/facet-files/Files.qml")
        self.assertLess(s.index("event.isAutoRepeat && (ctrl"), s.index('win.paste("")'))

    def test_the_whole_start_plate_is_the_button(self):
        t = read(QS + "Taskbar.qml")
        area = t[t.index("id: startArea"):t.index("id: startMark")]
        self.assertIn("anchors.fill: parent", area)
        self.assertIn("Ui.toggleLauncher()", area)
        self.assertIn("visible: startArea.containsMouse || Ui.launcherOpen", t)
        self.assertIn("reach: taskbar ? taskbar.reach(height) : 0", read(QS + "TaskButton.qml"))

    def test_no_app_uses_qts_own_folder_list(self):
        """it can miss a file for good (2.6.1): FolderList.qml looks a second time"""
        apps = SF + "share/vertex/quickshell/"
        for a in ("facet", "facet-files", "facet-media"):
            for f in sorted(os.listdir(apps + a)):
                if f.endswith(".qml") and f != "FolderList.qml":
                    self.assertNotIn("FolderListModel {", read(apps + a + "/" + f), f)
        self.assertIn("for a in facet-files facet-media; do cp /usr/share/vertex/quickshell/facet/FolderList.qml", read(os.path.join(ROOT, "build_files/build.sh")))


if __name__ == "__main__":
    unittest.main()
