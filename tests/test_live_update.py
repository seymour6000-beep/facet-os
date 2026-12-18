#!/usr/bin/env python3
"""1.8.0: updates that go in without a restart (live-update.py and the update helper)."""
import json
import os
import shutil
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
SF = os.path.join(REPO, "system_files")
LIVE = os.path.join(SF, "usr/libexec/facet/live-update.py")
HELPER = os.path.join(SF, "usr/libexec/facet/update")

ENV_OK = "recipe=r1\nquickshell=quickshell-0.2.0-1.x86_64\n"
QML = "/usr/share/vertex/quickshell/facet/Taskbar.qml"
ICON = "/usr/share/icons/Facet/scalable/apps/konsole.svg"
GONE = "/usr/libexec/facet/old-helper"
ETC = "/etc/xdg/autostart/facet-session.desktop"
FILES = ["/usr/share/facet/version", "/usr/share/facet/live-files", "/usr/share/facet/live-env", QML, ICON, ETC]


def write(path, text, mode=0o644):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)
    os.chmod(path, mode)


def read(path):
    with open(path) as f:
        return f.read()


class LiveUpdate(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.root = os.path.join(self.t, "root")
        self.staged = os.path.join(self.root, "sysroot/ostree/deploy/default/deploy/abc.0")
        self.run_dir = os.path.join(self.t, "run")
        self.status = os.path.join(self.t, "status.json")
        with open(self.status, "w") as f:
            json.dump({"deployments": [
                {"booted": True, "checksum": "old", "serial": 0, "osname": "default"},
                {"staged": True, "checksum": "abc", "serial": 0, "osname": "default"}]}, f)
        # what's running now: 1.8.0
        self.system(self.root, "1.8.0", ENV_OK, FILES + [GONE], qml="old taskbar", icon="<svg old/>", etc="Exec=a")
        # downloaded: 1.8.1, new taskbar and icon, one script removed
        self.system(self.staged, "1.8.1", ENV_OK, FILES, qml="new taskbar", icon="<svg new/>", etc="Exec=a")

    def tearDown(self):
        shutil.rmtree(self.t, ignore_errors=True)

    def system(self, base, version, env, files, qml, icon, etc):
        write(base + "/usr/share/facet/version", version + "\n")
        write(base + "/usr/share/facet/live-env", env)
        write(base + "/usr/share/facet/live-files", "\n".join(sorted(files)) + "\n")
        write(base + QML, qml)
        write(base + ICON, icon)
        write(base + "/usr" + ETC, etc)
        if GONE in files:
            write(base + GONE, "#!/bin/sh\n", 0o755)

    def env(self, **kw):
        e = dict(os.environ, FACET_ROOT=self.root, FACET_FAKE_RPMOSTREE=self.status,
                 FACET_RUN_DIR=self.run_dir, FACET_FAKE_GAMING="0", FACET_FAKE_BUSY="0")
        e.update(kw)
        return e

    def live(self, action="apply", **kw):
        r = subprocess.run(["python3", "-I", LIVE, action], capture_output=True, text=True, env=self.env(**kw))
        return json.loads(r.stdout.strip().splitlines()[-1])

    def test_vertex_only_update_goes_in_now(self):
        self.assertTrue(self.live("check")["live"])
        r = self.live()
        self.assertTrue(r["applied"], r)
        self.assertEqual(read(self.root + QML), "new taskbar")
        self.assertEqual(read(self.root + ICON), "<svg new/>")
        self.assertEqual(read(self.root + "/usr/share/facet/version").strip(), "1.8.1")
        self.assertFalse(os.path.exists(self.root + GONE), "a file the update removed is removed")
        note = json.load(open(os.path.join(self.run_dir, "live.json")))
        self.assertEqual(note["version"], "1.8.1")
        self.assertTrue(note["shell"] and note["icons"])
        again = self.live()
        self.assertFalse(again["applied"])
        self.assertEqual(again["reason"], "already up to date")

    def test_no_leftover_temp_files(self):
        self.live()
        for d, _, fs in os.walk(os.path.join(self.root, "usr")):
            for f in fs:
                self.assertFalse(f.startswith(".vertex-new-"), os.path.join(d, f))

    def test_system_settings_change_waits_for_restart(self):
        write(self.staged + "/usr" + ETC, "Exec=b")
        r = self.live()
        self.assertFalse(r["applied"])
        self.assertTrue(r["restart"])
        self.assertIn("system settings", r["reason"])
        self.assertEqual(read(self.root + QML), "old taskbar", "nothing copied")

    def test_build_recipe_change_waits_for_restart(self):
        write(self.staged + "/usr/share/facet/live-env", "recipe=r2\nquickshell=quickshell-0.2.0-1.x86_64\n")
        r = self.live()
        self.assertTrue(r["restart"] and not r["applied"])
        self.assertEqual(read(self.root + QML), "old taskbar")

    def test_new_quickshell_waits_for_restart(self):
        write(self.staged + "/usr/share/facet/live-env", "recipe=r1\nquickshell=quickshell-0.3.0-1.x86_64\n")
        r = self.live()
        self.assertTrue(r["restart"] and not r["applied"])
        self.assertIn("Quickshell", r["reason"])

    def test_update_from_before_live_updates_waits(self):
        os.remove(self.staged + "/usr/share/facet/live-files")
        r = self.live()
        self.assertTrue(r["restart"] and not r["applied"])

    def test_waits_while_a_game_runs(self):
        r = self.live(FACET_FAKE_GAMING="1")
        self.assertTrue(r["live"] and not r["applied"])
        self.assertIn("game", r["reason"])
        self.assertEqual(read(self.root + QML), "old taskbar")

    def test_waits_while_another_update_runs(self):
        r = self.live(FACET_FAKE_BUSY="1")
        self.assertFalse(r["applied"])
        self.assertEqual(read(self.root + QML), "old taskbar")

    def test_nothing_downloaded(self):
        with open(self.status, "w") as f:
            json.dump({"deployments": [{"booted": True, "checksum": "old", "serial": 0}]}, f)
        r = self.live()
        self.assertFalse(r["applied"] or r["restart"])

    def test_same_version_rebuild_is_left_for_the_restart(self):
        write(self.staged + "/usr/share/facet/version", "1.8.0\n")
        r = self.live()
        self.assertFalse(r["applied"] or r["restart"])
        self.assertEqual(read(self.root + QML), "old taskbar")

    def test_bad_file_list_refused(self):
        write(self.staged + "/usr/share/facet/live-files", "/usr/share/facet/version\n/usr/../etc/shadow\n")
        r = self.live()
        self.assertFalse(r["applied"])
        self.assertTrue(r["restart"])

    def test_helper_live_messages(self):
        fake = os.path.join(self.t, "live-fake")
        for out, want in (('{"applied": true, "live": true, "version": "1.8.1", "reason": "", "restart": false}', "Installed. No restart needed."),
                          ('{"applied": false, "live": true, "version": "1.8.1", "reason": "game", "restart": false}', "installs by itself when your game is closed"),
                          ('{"applied": false, "live": false, "version": "1.8.1", "reason": "x", "restart": true}', "Restart your PC"),
                          ('{"applied": false, "live": false, "version": "", "reason": "", "restart": false}', "up to date")):
            write(fake, "#!/bin/sh\necho '%s'\n" % out, 0o755)
            r = subprocess.run(["bash", HELPER, "live"], capture_output=True, text=True,
                               env=dict(os.environ, FACET_LIVE_UPDATE=fake))
            self.assertIn(want, r.stdout)
            self.assertTrue(json.loads(r.stdout)["ok"])

    def test_helper_end_to_end(self):
        r = subprocess.run(["bash", HELPER, "live"], capture_output=True, text=True,
                           env=self.env(FACET_LIVE_UPDATE=LIVE))
        self.assertIn("No restart needed", r.stdout)
        self.assertEqual(read(self.root + QML), "new taskbar")


class Wiring(unittest.TestCase):
    def test_build_lists_vertex_files(self):
        b = read(os.path.join(REPO, "build_files/build.sh"))
        self.assertIn("/usr/share/facet/live-files", b)
        self.assertIn("/usr/share/facet/live-env", b)
        self.assertIn("COPY Containerfile /Containerfile", read(os.path.join(REPO, "Containerfile")))

    def test_shell_lives_in_usr(self):
        self.assertFalse(os.path.exists(os.path.join(SF, "etc/xdg/quickshell")))
        self.assertTrue(os.path.exists(os.path.join(SF, "usr/share/vertex/quickshell/facet/shell.qml")))
        for d, _, fs in os.walk(SF):
            for f in fs:
                p = os.path.join(d, f)
                try:
                    t = open(p, encoding="utf-8").read()
                except (UnicodeDecodeError, OSError):
                    continue
                self.assertNotIn("qs -c facet", t, p)
                self.assertNotIn("/etc/xdg/quickshell", t, p)

    def test_watch_and_restart_card_try_live_first(self):
        w = read(os.path.join(SF, "usr/libexec/facet/update-watch"))
        self.assertLess(w.index('"$HELPER" live'), w.index("uupd.timer"))
        a = read(os.path.join(SF, "usr/libexec/facet/auto-restart"))
        self.assertLess(a.index("facet-update live"), a.index("restartask"))


if __name__ == "__main__":
    unittest.main(verbosity=1)
