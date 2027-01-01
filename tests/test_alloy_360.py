"""Alloy 3.6: lighter. The things that ran all the time, and the base that came with every update."""
import json
import os
import re
import subprocess
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
QML = "system_files/usr/share/vertex/quickshell/facet/"
OPEN = os.path.join(ROOT, "system_files/usr/bin/facet-open")


def text(p):
    with open(os.path.join(ROOT, p), encoding="utf-8") as f:
        return f.read()


class Light(unittest.TestCase):
    def look(self, procs):
        with tempfile.TemporaryDirectory() as t:
            for i, (comm, cmd) in enumerate(procs, 100):
                d = os.path.join(t, str(i))
                os.mkdir(d)
                with open(d + "/comm", "w") as f:
                    f.write(comm + "\n")
                with open(d + "/cmdline", "w") as f:
                    f.write("".join(a + "\0" for a in cmd))
            r = subprocess.run(["bash", OPEN, "--running"], env=dict(os.environ, FACET_PROC=t), capture_output=True, text=True, timeout=20)
            self.assertEqual(r.stderr, "")
            return {k for k, v in json.loads(r.stdout).items() if v}

    def test_running(self):
        self.assertEqual(self.look([]), set())
        self.assertEqual(self.look([("chrome", ["chrome"]), ("steam", ["steam"]), ("konsole", ["konsole"])]), {"browser", "steam", "terminal"})
        self.assertEqual(self.look([("qs", ["qs", "-p", "/usr/share/vertex/quickshell/facet-files/shell.qml"])]), {"files"})
        self.assertEqual(self.look([("quickshell", ["/usr/bin/quickshell", "-p", "/usr/share/vertex/quickshell/facet-store/shell.qml"])]), {"store"})
        # the desktop itself, and something that only has the name in it
        self.assertEqual(self.look([("qs", ["qs", "-p", "/usr/share/vertex/quickshell/facet/shell.qml"]), ("steamwebhelper", ["x"]), ("chrome_crashpad", ["x"])]), set())

    def test_one_program(self):
        part = text("system_files/usr/bin/facet-open").split("running_json() {")[1].split("\n}\n")[0]
        for w in ("pgrep", "$(", "`", " | "):
            self.assertNotIn(w, part)

    def test_nothing_every_few_seconds(self):
        """a timer that always runs and starts programs: not more than once a minute"""
        for f in sorted(os.listdir(os.path.join(ROOT, QML))):
            if not f.endswith(".qml"):
                continue
            for body in re.findall(r"Timer \{(.*?)\n    \}", text(QML + f), re.S):
                every = re.search(r"interval: (\d+)\s*$", body, re.M)
                if every and re.search(r"running: true\s*$", body, re.M) and re.search(r"repeat: true", body):
                    self.assertGreaterEqual(int(every.group(1)), 30000, f + body[:120])

    def test_base_is_kept(self):
        b = text(".github/workflows/build.yml")
        self.assertIn(':base-$key"', b)
        self.assertIn("date -u +%G-%V", b)                 # Fedora's fixes, every week

    def test_no_drawing_all_the_time(self):
        """a small thing that fades for ever draws its whole window again 60 times a second"""
        self.assertNotIn("Animation.Infinite", text(QML + "Taskbar.qml"))

    def test_waiting_without_programs(self):
        for f in ("idle", "nightlight"):
            s = text("system_files/usr/libexec/facet/" + f)
            self.assertNotIn("sleep 3", s)
            self.assertNotIn("stat -c", s)

    def test_settings_is_made_when_opened(self):
        self.assertRegex(text(QML + "shell.qml"), r"active: Ui\.settingsUsed\s+SettingsWindow \{\}")
        self.assertIn("visible: made && Ui.settingsOpen", text(QML + "SettingsWindow.qml"))

    def test_everything_on_never(self):
        """swayidle with nothing to wait for stops at once: it mustn't be started again and again"""
        with tempfile.TemporaryDirectory() as t:
            os.makedirs(t + "/s/facet")
            os.mkdir(t + "/b")
            for f in ("idle-screen", "idle-sleep", "idle-drive"):
                with open(t + "/s/facet/" + f, "w") as h:
                    h.write("0\n")
            with open(t + "/b/swayidle", "w") as h:
                h.write("#!/bin/sh\necho x >> %s/ran\n" % t)
            os.chmod(t + "/b/swayidle", 0o755)
            import socket
            s = socket.socket(socket.AF_UNIX)
            s.bind(t + "/w")
            env = dict(os.environ, XDG_STATE_HOME=t + "/s", XDG_RUNTIME_DIR=t, WAYLAND_DISPLAY="w", PATH=t + "/b:" + os.environ["PATH"])
            try:
                subprocess.run(["bash", os.path.join(ROOT, "system_files/usr/libexec/facet/idle")], env=env, timeout=4, capture_output=True)
            except subprocess.TimeoutExpired:
                pass
            s.close()
            self.assertFalse(os.path.exists(t + "/ran"))

    def test_restart_question(self):
        """with nothing downloaded, it asks online twice an hour, not every 2 minutes"""
        with tempfile.TemporaryDirectory() as t:
            os.mkdir(t + "/bin")
            with open(t + "/bin/facet-update", "w") as f:
                f.write('#!/bin/sh\necho "$@" >> "$ASKED"\necho \'{"want": false, "stage": "none", "version": ""}\'\n')
            os.chmod(t + "/bin/facet-update", 0o755)
            s = text("system_files/usr/libexec/facet/auto-restart").replace("/usr/libexec/facet/common.sh", os.path.join(ROOT, "system_files/usr/libexec/facet/common.sh"))
            env = dict(os.environ, PATH=t + "/bin:" + os.environ["PATH"], HOME=t, XDG_STATE_HOME=t + "/state", ASKED=t + "/asked",
                       FACET_RUN_DIR=t, FACET_STAGED=t + "/staged")
            env.pop("FACET_FAKE_RPMOSTREE", None)
            def go():
                subprocess.run(["bash", "-c", s], env=env, capture_output=True, timeout=20)
                return len(open(t + "/asked").readlines()) if os.path.exists(t + "/asked") else 0
            self.assertEqual([go(), go(), go()], [1, 1, 1])
            open(t + "/staged", "w").close()                  # something is waiting: every time
            self.assertEqual([go(), go()], [2, 3])


if __name__ == "__main__":
    unittest.main()
