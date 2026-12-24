#!/usr/bin/env python3
"""3.10.0: five taskbar styles in Settings > Look & feel > Taskbar."""
import os
import re
import subprocess
import tempfile
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SF = os.path.join(ROOT, "system_files")
QS = os.path.join(SF, "usr/share/vertex/quickshell/facet")
STYLES = ["halo", "vertex", "floating", "islands", "clear", "solid", "tinted", "glow", "dock"]      # 4.3: three more


def read(*p):
    return open(os.path.join(*p), encoding="utf-8").read()


class Look(unittest.TestCase):
    def run_look(self, tmp, *args):
        src = read(SF, "usr/bin/facet-look").replace("source /usr/libexec/facet/common.sh", 'FACET_STATE="$XDG_STATE_HOME/facet"')
        script = os.path.join(tmp, "facet-look")
        with open(script, "w") as f:
            f.write(src)
        env = dict(os.environ, XDG_STATE_HOME=tmp, PATH="/usr/bin:/bin")
        return subprocess.run(["bash", script, *args], capture_output=True, text=True, env=env)

    def test_remembers_each_style(self):
        with tempfile.TemporaryDirectory() as tmp:
            self.assertEqual(self.run_look(tmp, "taskbar", "status").stdout.strip(), "halo")
            for st in STYLES:
                self.assertEqual(self.run_look(tmp, "taskbar", st).returncode, 0)
                self.assertEqual(self.run_look(tmp, "taskbar", "status").stdout.strip(), st)
                self.assertEqual(read(tmp, "facet", "taskbar-style").strip(), st)

    def test_refuses_anything_else(self):
        with tempfile.TemporaryDirectory() as tmp:
            r = self.run_look(tmp, "taskbar", "../../x")
            self.assertNotEqual(r.returncode, 0)
            self.assertFalse(os.path.exists(os.path.join(tmp, "facet", "taskbar-style")))
            with open(os.path.join(tmp, "x"), "w"):
                pass
            os.makedirs(os.path.join(tmp, "facet"), exist_ok=True)
            with open(os.path.join(tmp, "facet", "taskbar-style"), "w") as f:
                f.write("rm -rf\n")
            self.assertEqual(self.run_look(tmp, "taskbar", "status").stdout.strip(), "halo")


class Shell(unittest.TestCase):
    def test_theme_lists_five(self):
        t = read(QS, "Theme.qml")
        ids = re.findall(r'\{ id: "(\w+)",\s+label: "[^"]+",\s+blurb: "[^"]+" \}', t.split("taskbarStyles:")[1].split("]")[0])
        self.assertEqual(ids, STYLES)
        self.assertIn('/facet/taskbar-style"', t)
        self.assertIn('taskbarStyle = validTaskbar(n) ? n : "halo";', t)

    def test_taskbar_follows_it(self):
        b = read(QS, "Taskbar.qml")
        self.assertIn("readonly property string look: Theme.taskbarStyle", b)
        # three islands (4.0: VCard draws each one in your corner style)
        self.assertEqual(b.count("visible: bar.islands\n"), 3)
        self.assertIn("visible: bar.floating", b)
        self.assertIn("visible: !bar.islands && !bar.floating", b)
        # the default (Vertex) keeps the old spacing
        self.assertIn("readonly property int edgePad: floating ? floatSide + 6 : 6", b)
        self.assertIn("readonly property real leftmost: startIsland.x - 6 + startIsland.width + Theme.islandGap", b)
        # height unchanged, so menus and flyouts still line up above it
        self.assertIn("readonly property int barH: Theme.barHeight + Theme.gap", b)
        self.assertIn("exclusiveZone: Ui.taskbarAutoHide ? 0 : barH", b)

    def test_settings_picker(self):
        s = read(QS, "SettingsWindow.qml")
        self.assertIn("model: Theme.taskbarStyles", s)
        self.assertIn('Ui.run(["facet-look", "taskbar", style]);', s)
        self.assertIn("TapHandler { onTapped: win.setTaskbar(tb.sid) }", s)


if __name__ == "__main__":
    unittest.main(verbosity=1)
