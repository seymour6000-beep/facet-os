"""Vertex 3.4.0: clipboard history, Power & sleep, New folder, saved desktop
spots, and not re-installing the version you went back from."""
import json, os, re, subprocess, sys, tempfile, unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SF = os.path.join(ROOT, "system_files")
CLIP = os.path.join(SF, "usr/libexec/facet/clipboard.py")
IDLE = os.path.join(SF, "usr/libexec/facet/idle")
ITEMS = os.path.join(SF, "usr/libexec/facet/desktop-items.py")
QML = os.path.join(SF, "usr/share/vertex/quickshell/facet")


def read(*p):
    with open(os.path.join(*p)) as f:
        return f.read()


class Clipboard(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.env = dict(os.environ, XDG_STATE_HOME=self.tmp)
        self.env.pop("CLIPBOARD_STATE", None)

    def run_clip(self, *args, data=b"", env=None):
        return subprocess.run([sys.executable, CLIP, *args], input=data, capture_output=True, env=env or self.env)

    def items(self):
        return json.loads(self.run_clip("list").stdout)

    def test_newest_first_and_dedupe(self):
        self.run_clip("store", "text", data=b"first")
        self.run_clip("store", "text", data=b"second")
        self.run_clip("store", "text", data=b"first")
        self.assertEqual([i["preview"] for i in self.items()], ["first", "second"])

    def test_keeps_25(self):
        for n in range(30):
            self.run_clip("store", "text", data=b"item %d" % n)
        got = self.items()
        self.assertEqual(len(got), 25)
        self.assertEqual(got[0]["preview"], "item 29")
        files = os.listdir(os.path.join(self.tmp, "facet", "clipboard"))
        self.assertEqual(len([f for f in files if f.endswith(".txt")]), 25)

    def test_skips_passwords_and_blank(self):
        env = dict(self.env, CLIPBOARD_STATE="sensitive")
        self.run_clip("store", "text", data=b"hunter2", env=env)
        self.run_clip("store", "text", data=b"   \n")
        self.assertEqual(self.items(), [])

    def test_images_delete_clear(self):
        png = b"\x89PNG\r\n\x1a\n" + b"x" * 50
        self.run_clip("store", "image", data=png)
        self.run_clip("store", "text", data=b"hello   there\nfriend")
        got = self.items()
        self.assertEqual(got[0]["preview"], "hello there friend")
        self.assertTrue(got[1]["file"].endswith(".png") and os.path.exists(got[1]["file"]))
        self.run_clip("delete", got[0]["id"])
        self.assertEqual(len(self.items()), 1)
        self.run_clip("clear")
        self.assertEqual(self.items(), [])

    def test_private_folder(self):
        self.run_clip("store", "text", data=b"x")
        mode = os.stat(os.path.join(self.tmp, "facet", "clipboard")).st_mode & 0o777
        self.assertEqual(mode, 0o700)

    def test_wired_up(self):
        kdl = read(SF, "usr/share/vertex/niri/config.kdl")
        self.assertIn('"clipboard" "toggle"', kdl)
        self.assertRegex(kdl, r"Mod\+V\s")
        self.assertIn("clipboard.py store text", read(SF, "usr/libexec/facet/core-fallback"))     # 6.0: moved from niri-startup
        self.assertIn("ClipboardPanel {}", read(QML, "shell.qml"))
        self.assertIn('target: "clipboard"', read(QML, "ClipboardPanel.qml"))
        self.assertIn("wl-clipboard wtype swayidle", read(ROOT, "build_files/build.sh"))


class Idle(unittest.TestCase):
    def args(self, screen=None, sleep=None, drive="0"):
        tmp = tempfile.mkdtemp()
        os.makedirs(os.path.join(tmp, "facet"))
        for name, v in (("idle-screen", screen), ("idle-sleep", sleep), ("idle-drive", drive)):
            if v is not None:
                with open(os.path.join(tmp, "facet", name), "w") as f:
                    f.write(v)
        out = subprocess.run(["bash", IDLE, "args"], capture_output=True, text=True, env=dict(os.environ, XDG_STATE_HOME=tmp))
        return out.stdout.splitlines()

    def test_defaults_screen_15_never_sleep(self):
        a = self.args()
        self.assertEqual(a[:3], ["-w", "timeout", "900"])
        self.assertNotIn("systemctl suspend", a)

    def test_both(self):
        a = self.args("5", "30")
        self.assertIn("300", a)
        self.assertEqual(a[-3:], ["timeout", "1800", "systemctl suspend"])

    def test_never_and_junk(self):
        self.assertEqual(self.args("0", "x"), ["-w"])
        self.assertEqual(self.args("99999", "0")[:3], ["-w", "timeout", "900"])

    def test_settings_keys(self):
        s = read(SF, "usr/bin/facet-settings")
        for k in ("screenoff:15", "sleep:120", "wol:on", '"screenoff": "%s"'):
            self.assertIn(k, s)
        w = read(QML, "SettingsWindow.qml")
        self.assertIn('id: "power"', w)
        self.assertIn('Ui.settingsPage === "power"', w)
        self.assertIn(" /usr/libexec/facet/idle\n", read(SF, "usr/libexec/facet/core-fallback"))


class Desktop(unittest.TestCase):
    def test_new_folder(self):
        tmp = tempfile.mkdtemp()
        os.makedirs(os.path.join(tmp, "Desktop"))
        env = dict(os.environ, HOME=tmp)
        for _ in range(3):
            subprocess.run([sys.executable, ITEMS, "newfolder"], env=env, check=True, capture_output=True)
        self.assertEqual(sorted(os.listdir(os.path.join(tmp, "Desktop"))), ["New folder", "New folder 2", "New folder 3"])

    def test_spots_saved(self):
        w = read(QML, "Wallpaper.qml")
        self.assertIn("desktop-spots.json", w)
        self.assertIn("drag.target: tile", w)
        self.assertIn('"New folder"', w)


class RollbackHold(unittest.TestCase):
    def test_hold(self):
        a = read(SF, "usr/libexec/facet/update-admin")
        self.assertIn("rollback-hold", a)
        w = read(SF, "usr/libexec/facet/update-watch")
        self.assertIn("rollback-hold", w)
        d = read(SF, "usr/lib/systemd/system/uupd.service.d/50-vertex-rollback-hold.conf")
        self.assertIn("ExecCondition=", d)


if __name__ == "__main__":
    unittest.main()
