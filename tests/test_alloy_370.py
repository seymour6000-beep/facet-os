#!/usr/bin/env python3
"""Alloy 3.7: a new version is an optional update, and the one engine behind it, with a pretend server."""
import json, os, subprocess, tempfile, time, unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SF = os.path.join(ROOT, "system_files")
LIB = SF + "/usr/libexec/facet/"
Q = SF + "/usr/share/vertex/quickshell/facet/"
A, B, C = ("%064x" % n for n in (10, 11, 12))


def text(p):
    with open(p, encoding="utf-8") as f:
        return f.read()


class Engine(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.TemporaryDirectory(); self.t = t = self.d.name
        for n in ("bin", "run", "home", "root/usr/share/facet", "root/var/lib/facet"):
            os.makedirs(t + "/" + n)
        self.put("root/usr/share/facet/version", "3.7.0\n"); self.put("root/usr/share/facet/image-ref", "x.io/me/alloy-os:stable\n")
        self.put("deps", '{"deployments": []}')
        self.env = dict(os.environ, PATH=t + "/bin:" + os.environ["PATH"], HOME=t + "/home", XDG_STATE_HOME=t + "/state", FACET_ROOT=t + "/root",
                        FACET_RUN_DIR=t + "/run", FACET_FAKE_RPMOSTREE=t + "/deps", FACET_RETRY_WAITS="0,0,0", FACET_FAKE_GAMING="0", FACET_FAKE_FREE=str(10 ** 12),
                        FACET_UPDATE_HELPER=LIB + "update", FACET_LIVE_UPDATE=LIB + "live-update.py", T=t, FACET_FAKE_BUSY="0")
        self.tool("pgrep", "exit 1")
        self.tool("busctl", 'echo "u ${METERED:-4}"')
        self.tool("ostree", 'echo ostree/container/blob/sha256_3A_%s' % A)
        self.tool("pkexec", 'shift; exec "%supdate" "$@"' % LIB)
        self.server("3.8.0")
        self.bootc("echo Queued for next boot")

    def tearDown(self):
        self.d.cleanup()

    def put(self, name, s):
        os.makedirs(os.path.dirname(self.t + "/" + name), exist_ok=True)
        with open(self.t + "/" + name, "w") as f:
            f.write(s)

    def tool(self, name, body):
        self.put("bin/" + name, "#!/bin/bash\n" + body + "\n"); os.chmod(self.t + "/bin/" + name, 0o755)

    def server(self, version, digest="sha256:new"):
        self.put("server", json.dumps({"Digest": digest, "Labels": {"org.opencontainers.image.version": version},
                                       "LayersData": [{"Digest": "sha256:" + A, "Size": 4 * 10 ** 9}, {"Digest": "sha256:" + B, "Size": 500 * 10 ** 6},
                                                      {"Digest": "sha256:" + C, "Size": 92 * 10 ** 6}, {"Digest": "sha256:" + C, "Size": 92 * 10 ** 6}]}))
        self.tool("skopeo", 'echo "$*" >> "$T/asked"; [ -z "${OFFLINE:-}" ] && cat "$T/server"')

    def bootc(self, body):
        # like the real one: --progress-fd works, but --help doesn't say so
        self.tool("bootc", '[ "$2" = --help ] && { echo "Options: --quiet"; exit; }\necho "$*" >> "$T/bootc.log"\n' + body)

    def run_(self, *a, **env):
        return subprocess.run(a, env=dict(self.env, **env), capture_output=True, text=True, timeout=60, stdin=subprocess.DEVNULL)

    def engine(self, *a, **env):
        r = self.run_(LIB + "update-engine.py", *a, **env)
        self.assertEqual(len(r.stdout.splitlines()), 1, r.stdout + r.stderr)
        return json.loads(r.stdout)

    def fu(self, *a, **env):
        return json.loads(self.run_(SF + "/usr/bin/facet-update", *a, **env).stdout)

    def log(self, name="bootc.log"):
        return text(self.t + "/" + name).splitlines() if os.path.exists(self.t + "/" + name) else []

    def watch(self, **env):
        r = self.run_(LIB + "update-watch", **env); self.assertEqual(r.returncode, 0, r.stderr)

    def auto(self):
        self.put("root/var/lib/facet/updates-auto", "")

    def deps(self, version, ref="x.io/me/alloy-os"):
        self.put("deps", json.dumps({"deployments": [{"staged": True, "osname": "default", "checksum": "s", "serial": 0, "version": version}]}))
        d = "root/sysroot/ostree/deploy/default/deploy/s.0/usr/share/facet/"
        self.put(d + "version", version); self.put(d + "image-ref", ref + ":stable")

    # ---- optional
    def test_it_is_offered_and_not_taken(self):
        self.watch()
        self.assertEqual(self.log(), [])
        s = self.fu("status")
        self.assertEqual((s["available"], s["staged"], s["popup"], s["auto"], s["size"]), ("3.8.0", "", True, False, 592 * 10 ** 6))   # only what isn't here, once

    def test_the_restart_helper_no_longer_takes_it_either(self):
        s = text(LIB + "auto-restart")
        self.assertNotIn("facet-update download", s)
        self.assertNotIn("skopeo", text(SF + "/usr/bin/facet-update"))

    def test_the_daily_update_is_for_apps(self):
        s = text(SF + "/usr/lib/systemd/system/uupd.service.d/50-alloy-apps.conf")
        self.assertRegex(s, r"(?m)^ExecStart=\nExecStart=/usr/bin/uupd .*--disable-module-system$")
        self.assertIn("--disable-module-system", text(ROOT + "/build_files/build.sh"))

    def test_by_themselves_if_you_want(self):
        self.auto(); self.watch()
        self.assertEqual(self.log(), ["upgrade --progress-fd 3"])
        self.assertTrue(self.fu("status")["auto"])

    def test_not_in_a_game_or_on_a_hotspot(self):
        self.auto()
        self.watch(FACET_FAKE_GAMING="1"); self.watch(METERED="1"); self.watch(METERED="3")
        self.assertEqual(self.log(), [])
        self.assertEqual(self.engine("download", FACET_FAKE_GAMING="1", METERED="1")["code"], "downloaded")     # your own choice always goes

    def test_nothing_new_nothing_done(self):
        self.auto()
        for v in ("3.7.0", "3.6.9", "stable-45", ""):
            self.server(v); self.watch()
        self.assertEqual(self.log(), [])
        self.assertEqual(self.fu("status")["available"], "")

    def test_what_waits_already_is_not_fetched_again(self):
        self.auto(); self.deps("3.8.0"); self.watch()
        self.assertEqual(self.log(), [])
        s = self.fu("status"); self.assertEqual((s["staged"], s["available"]), ("3.8.0", ""))
        self.server("3.8.1"); self.watch()
        self.assertEqual(len(self.log()), 1)

    def test_vertex_waiting_is_left_alone(self):
        self.auto(); self.deps("6.5.0", "x.io/me/facet-os"); self.watch()
        self.assertEqual(self.log() + self.log("asked"), [])

    def test_skip_and_back(self):
        self.watch()
        self.run_(SF + "/usr/bin/facet-update", "skip", "3.8.0")
        s = self.fu("status"); self.assertEqual((s["available"], s["skipped"], s["popup"]), ("3.8.0", True, False))
        self.server("3.8.1", "sha256:newer"); self.watch()
        s = self.fu("status"); self.assertEqual((s["available"], s["skipped"], s["popup"]), ("3.8.1", False, True))
        self.run_(SF + "/usr/bin/facet-update", "skip", "3.8.1"); self.run_(SF + "/usr/bin/facet-update", "check")
        self.assertFalse(self.fu("status")["skipped"])
        self.assertEqual(self.run_(SF + "/usr/bin/facet-update", "skip", "../../x").returncode, 2)

    def test_the_one_you_went_back_from(self):
        self.auto(); self.put("root/var/lib/facet/rollback-hold", "sha256:new\n"); self.watch()
        self.assertEqual(self.log(), [])
        s = self.fu("status"); self.assertEqual((s["held"], s["popup"]), (True, False))
        self.engine("download")                                              # unless you ask for it
        self.assertFalse(os.path.exists(self.t + "/root/var/lib/facet/rollback-hold"))
        self.put("root/var/lib/facet/rollback-hold", "sha256:old\n"); self.watch()
        self.assertFalse(os.path.exists(self.t + "/root/var/lib/facet/rollback-hold"))
        self.assertEqual(len(self.log()), 2)

    def test_the_switch(self):
        self.assertIn('"ok": true', self.run_(LIB + "update-admin", "auto-on").stdout); self.assertTrue(self.fu("status")["auto"])
        self.assertIn('"ok": true', self.run_(LIB + "update-admin", "auto-off").stdout); self.assertFalse(self.fu("status")["auto"])

    # ---- asking
    def test_available_asks_only_when_old(self):
        self.assertEqual(self.fu("available"), {"ok": True, "version": "3.8.0", "newer": True, "size": 592 * 10 ** 6})
        self.fu("available"); self.fu("status")
        self.assertEqual(sum("sunholm" not in l for l in self.log("asked")), 1)

    def test_offline(self):
        self.assertFalse(self.engine("look", OFFLINE="1")["ok"])
        self.watch(OFFLINE="1")
        self.assertFalse(json.loads(self.run_(SF + "/usr/bin/facet-update", "available", OFFLINE="1").stdout)["ok"])
        self.assertEqual(self.fu("status")["available"], "")

    def test_a_broken_note_is_not_trusted(self):
        for s in ("{", "[]", '{"ok": true, "version": "3.9.0; rm -rf /", "newer": true}', ""):
            self.put("run/update.json", s)
            self.assertEqual(self.fu("status")["available"], "", s)
            self.assertTrue(self.engine("look")["ok"])

    # ---- downloading
    def test_progress_speed_and_time(self):
        self.bootc('for i in 0 100 200 300 400; do echo "{\\"type\\":\\"ProgressBytes\\",\\"bytes\\":${i}000000,\\"bytesTotal\\":592000000}" >&3; sleep 1.05; cp $T/run/update-progress.json $T/p$i 2>/dev/null; done\n'
                   'echo "not json" >&3; echo "{\\"type\\":\\"ProgressSteps\\",\\"steps\\":1,\\"stepsTotal\\":3}" >&3; sleep 0.3; cp $T/run/update-progress.json $T/last; stat -c %a $T/run/update-progress.json > $T/mode')
        self.assertEqual(self.engine("download")["code"], "downloaded")
        p = json.loads(text(self.t + "/p400")); self.assertEqual((p["phase"], p["done"], p["total"]), ("download", 400 * 10 ** 6, 592 * 10 ** 6))
        self.assertTrue(70e6 < p["speed"] < 110e6, p); self.assertIn(p["left"], (1, 2, 3))
        self.assertEqual(json.loads(text(self.t + "/last"))["phase"], "install")
        self.assertEqual(text(self.t + "/mode").strip(), "644")
        self.assertFalse(os.path.exists(self.t + "/run/update-progress.json"))

    def test_a_dropped_connection_is_tried_again(self):
        self.bootc('[ $(wc -l < $T/bootc.log) -ge 3 ] || { echo "error: reading blob: unexpected EOF" >&2; exit 1; }; echo ok')
        self.assertEqual(self.engine("download")["code"], "downloaded"); self.assertEqual(len(self.log()), 3)

    def test_gives_up_in_the_end_and_says_why(self):
        for said, code, tries in (("connection reset by peer", "offline", 4), ("No space left on device", "full", 1), ("signature required", "failed", 1)):
            self.put("bootc.log", ""); self.bootc('echo "error: %s" >&2; exit 1' % said)
            r = self.engine("download"); self.assertEqual((r["ok"], r["code"], len(self.log())), (False, code, tries))
            self.assertFalse(json.loads(text(self.t + "/run/update.json"))["downloading"])

    def test_enough_room_first(self):
        r = self.engine("download", FACET_FAKE_FREE=str(10 ** 9))
        self.assertEqual((r["code"], self.log()), ("full", [])); self.assertIn("2.2 GB", r["message"])

    def test_stop(self):
        self.bootc('echo "{\\"type\\":\\"ProgressBytes\\",\\"bytes\\":1,\\"bytesTotal\\":9}" >&3; sleep 30')
        p = subprocess.Popen([LIB + "update", "download"], env=self.env, stdout=subprocess.PIPE, text=True)
        for _ in range(100):
            if os.path.exists(self.t + "/run/update-progress.json"): break
            time.sleep(0.1)
        self.assertEqual(self.engine("download")["code"], "busy")             # one at a time
        self.assertTrue(json.loads(self.run_(LIB + "update", "stop").stdout)["ok"])
        r = json.loads(p.communicate(timeout=10)[0]); self.assertEqual((r["ok"], r["code"]), (False, "stopped"))
        self.assertEqual(len(self.log()), 1)
        self.assertFalse(self.engine("stop")["ok"])
        self.bootc("echo ok"); self.assertEqual(self.engine("download")["code"], "downloaded")

    def test_stop_one_that_will_not_listen(self):
        self.bootc("trap '' TERM; while :; do sleep 0.2; done")
        p = subprocess.Popen([LIB + "update", "download"], env=self.env, stdout=subprocess.PIPE, text=True)
        for _ in range(100):
            if self.log(): break
            time.sleep(0.1)
        self.engine("stop")
        self.assertEqual(json.loads(p.communicate(timeout=20)[0])["code"], "stopped")

    def test_a_bootc_without_progress(self):
        self.bootc('case "$*" in *progress-fd*) echo "error: unexpected argument \'--progress-fd\' found" >&2; exit 2;; esac; echo ok')
        self.assertEqual(self.engine("download")["code"], "downloaded"); self.assertEqual(self.log()[-1], "upgrade")

    def test_not_while_it_is_being_put_together(self):
        self.put("run/update-progress.json", '{"phase": "install"}'); self.put("run/update.json", '{"downloading": true}')
        self.assertEqual(self.engine("stop")["code"], "late"); self.assertFalse(os.path.exists(self.t + "/run/update-stop"))

    def test_only_its_own_words(self):
        for a in ((), ("x",), ("switch",), ("switch", "--help:stable"), ("switch", "x.io/a:latest"), ("download", "x")):
            self.assertEqual(self.run_(LIB + "update-engine.py", *a).returncode, 2, a)
        self.assertEqual(self.log(), [])

    # ---- the desktop
    def test_the_folder_is_there_from_the_start(self):
        self.assertIn("\nd /run/facet 0755 root root -\n", text(SF + "/usr/lib/tmpfiles.d/alloy-updates.conf"))

    def test_no_rows_made_ahead(self):
        """Qt makes those in the background; a list that changes meanwhile crashed the desktop"""
        import glob, re
        for p in glob.glob(Q + "*.qml"):
            s = text(p)
            self.assertEqual(len(re.findall(r"(?m)^ *(?:ListView|GridView) \{", s)), len(re.findall(r"(?m)^ *cacheBuffer: 0\b", s)), p)
        self.assertIn("model: win.sheet ? [] : win.shown", text(Q + "Launcher.qml"))

    def test_stop_keeps_its_parent(self):
        """pkexec: "Refusing to render service to dead parents", so never started loose"""
        self.assertNotIn('execDetached(["facet-update", "stop"])', text(Q + "Updates.qml"))
        self.assertRegex(text(SF + "/usr/bin/facet-update"), r"(?m)^        pkexec /usr/libexec/facet/update stop ;;$")

    def test_words(self):
        w = text(Q + "UpdatesWindow.qml")
        for s in ("Optional update", "Download and install", "Skip this version", "You don't have to take it.", '"Stop"', "Download new versions by themselves", "Restart and install"):
            self.assertIn(s, w)
        u = text(Q + "Updates.qml")
        self.assertNotIn('"tail"', u); self.assertIn("/run/facet/update-progress.json", u)
        self.assertIn("property bool autoOn: false", u)


if __name__ == "__main__":
    unittest.main()
