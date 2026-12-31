#!/usr/bin/env python3
"""6.0.0: Alloy Core, for real: the engine is built and run with stand-in programs."""
import importlib.util
import json
import os
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from unittest import mock

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
CRATE = os.path.join(ROOT, "build_files", "alloy-core")
BIN = os.path.join(CRATE, "target", "release", "alloy-core")
SF = os.path.join(ROOT, "system_files", "usr")


def read(*p):
    return open(os.path.join(ROOT, *p), encoding="utf-8").read()


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


@unittest.skipUnless(shutil.which("cargo"), "no Rust here")
class Engine(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        subprocess.run(["cargo", "build", "--release", "--locked", "-q"], cwd=CRATE, check=True)

    def setUp(self):
        self.t = t = tempfile.mkdtemp(prefix="core-")
        for d in ("bin", "lib", "home/.config/facet", "home/.local/state/facet", "run", "proc", "sys/dev/dri", "sys/sys/bus/pci/devices"):
            os.makedirs(os.path.join(t, d))
        open(os.path.join(t, "sys/dev/dri/renderD128"), "w").close()
        self.write("version", "6.0.0")
        self.write("mounts", "")
        # stand-ins: each writes what it was asked to do; "sound" keeps a volume in a file
        self.tool("bin/wpctl", 'case "$1" in get-volume) echo "Volume: 0.$(cat $T/volume)";; set-volume) echo "${5%\\%}" > $T/volume; echo "volume $5" >> $T/did;; inspect) [ ! -e $T/nosound ] && echo speakers;; esac')
        self.write("volume", "85")
        self.tool("bin/pactl", 'case "$1" in get-default-sink) cat $T/sink;; set-default-sink) echo "$2" > $T/sink; echo "sink $2" >> $T/did;; *) echo "[{\\"name\\":\\"usb.headset\\",\\"description\\":\\"Headset\\"}]";; esac')
        self.write("sink", "speakers")
        self.tool("bin/facet-dnd", 'case "$1" in status) [ -e $T/dnd ] && echo on || echo off;; on) touch $T/dnd; echo "dnd on" >> $T/did;; off) rm -f $T/dnd; echo "dnd off" >> $T/did;; esac')
        self.tool("bin/facet-weather", 'echo "weather $*" >> $T/did; echo "{\\"ok\\": true, \\"alerts\\": [], \\"n\\": \\"$1\\"}"')
        self.tool("bin/nmcli", "echo full")
        self.tool("bin/qs", "exit 0")
        self.tool("bin/notify-send", 'echo "notify $*" >> $T/did')
        self.tool("bin/systemctl", 'echo "systemctl $*" >> $T/did')
        for n in ("vertex-snap", "wl-paste"):
            self.tool("bin/" + n, "exec sleep 600")
        self.tool("bin/facet-report", 'echo "report $*" >> $T/did')
        self.tool("bin/facet-update", 'case "$1" in available) echo "{\\"ok\\": true, \\"newer\\": true, \\"version\\": \\"6.1.0\\"}";; download) echo "update download" >> $T/did; echo "{\\"message\\": \\"Installed.\\"}";; status) echo "{\\"staged\\": \\"\\"}";; esac')
        for n in ("niri-windows.py", "niri-lock-watch.py", "nightlight", "idle"):
            self.tool("lib/" + n, "echo start-%s >> $T/did; exec sleep 600" % n)
        self.tool("lib/mail.py", "echo mail >> $T/did; exec sleep 600")
        self.tool("lib/gear.py", 'case "$1" in run) exec sleep 600;; get) cat $T/gear-$2 2>/dev/null || echo mine;; use) echo "$3" > $T/gear-$2; echo "gear $2 $3" >> $T/did;; esac')
        self.tool("lib/eq.py", 'case "$1" in run) exec sleep 600;; current) cat $T/eq 2>/dev/null || echo off;; use) echo "$2" > $T/eq; echo "eq $2" >> $T/did;; esac')
        for n in ("auto-restart", "reports.py", "clipboard.py"):
            self.tool("lib/" + n, "exit 0")
        self.tool("lib/backup.py", 'echo "backup $*" >> $T/did; echo "{\\"saved\\": true, \\"changed\\": [\\"Accent colour\\"]}"')
        self.env = {"PATH": t + "/bin:/usr/bin:/bin:/usr/local/bin", "HOME": t + "/home", "XDG_RUNTIME_DIR": t + "/run", "T": t, "FACET_LIB": t + "/lib",
                    "ALLOY_CORE_PROC": t + "/proc", "ALLOY_CORE_SYS": t + "/sys", "ALLOY_CORE_MOUNTS": t + "/mounts", "ALLOY_VERSION_FILE": t + "/version", "ALLOY_CORE_QUICK": "1", "LC_ALL": "C.UTF-8"}
        self.p = None

    def tearDown(self):
        if self.p:
            self.p.kill()
            self.p.wait()
        subprocess.run("pkill -9 -f %s/ 2>/dev/null; true" % self.t, shell=True)
        shutil.rmtree(self.t, ignore_errors=True)

    # helpers
    def write(self, name, text):
        p = os.path.join(self.t, name)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "w") as f:
            f.write(text)

    def tool(self, name, body):
        self.write(name, "#!/bin/bash\n%s\n" % body)
        os.chmod(os.path.join(self.t, name), 0o755)

    def did(self):
        try:
            return open(self.t + "/did").read().splitlines()
        except OSError:
            return []

    def start(self):
        self.p = subprocess.Popen([BIN, "run"], env=self.env, stderr=open(self.t + "/log", "a"))
        self.until(lambda: os.path.exists(self.t + "/run/alloy/core.sock") and self.ask("ping"))

    def stop(self):
        self.p.send_signal(signal.SIGTERM)
        self.assertEqual(self.p.wait(10), 0)
        self.p = None

    def ask(self, do, **k):
        s = socket.socket(socket.AF_UNIX)
        s.settimeout(20)
        try:
            s.connect(self.t + "/run/alloy/core.sock")
        except OSError:
            return None
        with s, s.makefile("rw") as f:
            f.write(json.dumps(dict(k, do=do)) + "\n")
            f.flush()
            return json.loads(f.readline())

    def until(self, f, limit=15):
        end = time.time() + limit
        while time.time() < end:
            r = f()
            if r:
                return r
            time.sleep(0.1)
        self.fail("didn't happen in time: %s\n%s\n%s" % (self.did(), open(self.t + "/log").read() if os.path.exists(self.t + "/log") else "", json.dumps(self.ask("status") or {})))

    def part(self, i):
        return [p for p in self.ask("status")["parts"] if p["id"] == i][0]["state"]

    def pids(self):
        out = []
        for pid in os.listdir("/proc"):
            if pid.isdigit():
                try:
                    if int(open("/proc/%s/stat" % pid).read().rsplit(")", 1)[1].split()[1]) == self.p.pid:
                        out.append(int(pid))
                except (OSError, ValueError):
                    pass
        return out

    def play(self, appid="270880"):
        self.write("proc/4242/cmdline", "/x/reaper\0SteamLaunch\0AppId=%s\0--\0game\0" % appid)

    def quit(self):
        shutil.rmtree(self.t + "/proc/4242", ignore_errors=True)

    def steam(self, appid="270880", name="American Truck Simulator"):
        self.write("home/.local/share/Steam/steamapps/appmanifest_%s.acf" % appid, '"AppState"\n{\n\t"appid"\t"%s"\n\t"name"\t"%s"\n}\n' % (appid, name))

    # ---- the engine
    def test_starts_and_stops_cleanly(self):
        self.start()
        self.until(lambda: "start-niri-windows.py" in self.did() and "start-idle" in self.did())
        self.assertEqual({p["state"] for p in self.ask("status")["parts"]}, {"ok"})
        self.assertEqual(os.stat(self.t + "/run/alloy/core.sock").st_mode & 0o777, 0o600)
        kids = self.pids()
        self.assertGreaterEqual(len(kids), 7)
        self.stop()
        time.sleep(0.3)
        self.assertFalse([k for k in kids if os.path.exists("/proc/%d/stat" % k) and ") Z" not in open("/proc/%d/stat" % k).read()], "left running")
        self.assertFalse(os.path.exists(self.t + "/run/alloy/core.sock"))

    def test_only_one_at_a_time(self):
        self.start()
        self.assertEqual(subprocess.run([BIN, "run"], env=self.env, stderr=subprocess.DEVNULL, timeout=10).returncode, 1)
        self.assertTrue(self.ask("ping")["ok"])

    def test_guard_starts_a_crashed_helper_again(self):
        self.tool("lib/niri-windows.py", "echo go >> $T/go; [ $(wc -l < $T/go) -lt 3 ] && exit 1; exec sleep 600")
        self.start()
        self.until(lambda: os.path.exists(self.t + "/go") and open(self.t + "/go").read().count("go") == 3 and self.part("windows") == "ok")
        self.assertTrue(any("started taskbar windows again" in x["text"] for x in self.ask("status")["log"]))

    def test_one_that_keeps_crashing_is_said_and_the_rest_go_on(self):
        self.tool("lib/idle", "exit 1")
        self.start()
        self.until(lambda: self.part("look") == "trouble", 40)
        self.assertEqual(self.part("windows"), "ok")
        self.tool("lib/idle", "exec sleep 600")
        self.assertTrue(self.ask("restart", part="look")["ok"])
        self.until(lambda: self.part("look") == "ok")

    def test_nothing_to_do_isnt_a_crash(self):
        self.tool("lib/mail.py", "echo mail >> $T/did; exit 0")       # no accounts
        self.start()
        time.sleep(2.5)
        self.assertEqual(self.did().count("mail"), 1)
        self.assertEqual(self.part("mail"), "ok")
        self.write("home/.config/facet/mail.json", "{}")              # added one
        self.until(lambda: self.did().count("mail") == 2)

    def test_bad_questions(self):
        self.start()
        s = socket.socket(socket.AF_UNIX)
        s.connect(self.t + "/run/alloy/core.sock")
        s.sendall(b"hello\n" + b"[1,2]\n" + b"{}\n")
        f = s.makefile()
        for _ in range(3):
            self.assertFalse(json.loads(f.readline())["ok"])
        s.sendall(b"x" * 200000)                                      # never ends its line: let go
        for q in ({"do": "restart", "part": "../x"}, {"do": "game", "game": "../../x", "settings": {}}, {"do": "game", "game": "1", "settings": {"run": "x"}},
                  {"do": "saves-back", "game": "1", "copy": "../../../etc"}, {"do": "rule", "rule": {"id": "a", "when": {"type": "game", "value": "any"}, "do": {"run": "reboot"}}},
                  {"do": "set", "key": "rules", "value": True}, {"do": "phone", "what": "rm"}):
            self.assertFalse(self.ask(**q)["ok"], q)
        self.assertTrue(self.ask("ping")["ok"])

    def test_an_app_that_stops_listening_cant_hold_it_up(self):
        self.start()
        s = socket.socket(socket.AF_UNIX)
        s.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 2048)
        s.connect(self.t + "/run/alloy/core.sock")
        s.sendall(b'{"do": "watch"}\n')
        for i in range(400):
            self.ask("set", key="quiet", value=bool(i % 2))
        self.assertTrue(self.ask("ping")["ok"])

    def test_weather_and_drives_reach_the_shell(self):
        self.start()
        s = socket.socket(socket.AF_UNIX)
        s.settimeout(15)
        s.connect(self.t + "/run/alloy/core.sock")
        s.sendall(b'{"do": "watch"}\n')
        got = set()
        f = s.makefile()
        while not {"state", "weather", "alerts"} <= got:
            got.add(json.loads(f.readline())["event"])

    # ---- games
    def test_a_games_settings_go_on_and_come_off(self):
        self.steam()
        self.start()
        self.assertTrue(self.ask("game", game="270880", settings={"volume": 60, "sound": "usb.headset", "eq": "engines", "lights": "#ff0000", "dpi": 800})["ok"])
        self.assertTrue(self.ask("rule", rule={"id": "r1", "when": {"type": "game", "value": "any"}, "do": {"dnd": True, "volume": 20}})["ok"])
        self.play()
        self.until(lambda: "volume 60%" in self.did() and "dnd on" in self.did())
        self.assertNotIn("volume 20%", self.did(), "the game's own volume wins")
        self.assertLess(self.did().index("sink usb.headset"), self.did().index("volume 60%"))
        self.until(lambda: "eq engines" in self.did())
        self.assertEqual(self.ask("status")["game"]["name"], "American Truck Simulator")
        self.until(lambda: self.part("mail") == "waiting")
        self.quit()
        self.until(lambda: "volume 85%" in self.did() and "dnd off" in self.did() and "sink speakers" in self.did())
        self.assertIn("eq off", self.did())
        for w in ("gear lights #ff0000", "gear dpi 800", "gear lights mine", "gear dpi mine"):
            self.assertIn(w, self.did())
        self.until(lambda: self.part("mail") == "ok")
        self.assertFalse(os.path.exists(self.t + "/home/.local/state/alloy-core/put-back.json"))

    def test_settings_go_back_after_a_power_cut(self):
        self.steam()
        self.start()
        self.ask("game", game="270880", settings={"volume": 30})
        self.play()
        self.until(lambda: "volume 30%" in self.did())
        self.p.kill()
        self.p.wait()
        self.quit()
        os.unlink(self.t + "/did")
        self.start()
        self.until(lambda: "volume 85%" in self.did())

    def test_core_restarting_mid_game_keeps_the_real_old_volume(self):
        self.steam()
        self.start()
        self.ask("game", game="270880", settings={"volume": 30})
        self.play()
        self.until(lambda: "volume 30%" in self.did())
        self.p.kill()
        self.p.wait()
        self.start()
        self.quit()
        self.until(lambda: "volume 85%" in self.did())

    def test_quiet_off(self):
        self.start()
        self.ask("set", key="quiet", value=False)
        self.play()
        self.until(lambda: self.ask("status")["gaming"])
        self.assertEqual(self.part("mail"), "ok")

    # ---- save backups
    def saves(self):
        d = "home/.local/share/Steam/steamapps/compatdata/1551360/pfx/drive_c/users/steamuser/"
        self.steam("1551360", "Forza Horizon 5")
        return d

    def test_saves_are_copied_and_come_back(self):
        d = self.saves()
        self.write(d + "Documents/My Games/save 1.dat", "one")
        self.write(d + "AppData/Local/Game/Cache/big", "cache")
        self.start()
        self.play("1551360")
        self.until(lambda: self.ask("status")["game"])
        self.quit()
        c = self.until(lambda: self.ask("saves", game="1551360")["copies"])
        self.assertEqual((c[0]["files"], c[0]["why"]), (1, "After playing"))
        self.assertFalse(self.ask("saves-copy", game="1551360")["new"], "nothing changed: no second copy")
        self.write(d + "Documents/My Games/save 1.dat", "lost it all")
        self.write(d + "Documents/My Games/save 2.dat", "newer")
        r = self.ask("saves-back", game="1551360", copy=c[0]["copy"])
        self.assertTrue(r["ok"], r)
        g = os.path.join(self.t, d, "Documents/My Games")
        self.assertEqual(open(g + "/save 1.dat").read(), "one")
        self.assertEqual(os.listdir(g), ["save 1.dat"])
        self.assertEqual(open(os.path.join(self.t, d, "AppData/Local/Game/Cache/big")).read(), "cache")
        now = self.ask("saves", game="1551360")["copies"]
        self.assertEqual(now[0]["why"], "Before going back")
        self.assertTrue(self.ask("saves-back", game="1551360", copy=now[0]["copy"])["ok"])
        self.assertEqual(open(g + "/save 1.dat").read(), "lost it all")
        self.assertEqual([x for x in os.listdir(os.path.join(self.t, d)) if "vertex" in x], [], "nothing left lying around")

    def test_the_newest_copies_and_the_oldest_can_still_come_back(self):      # (3.2: test_alloy_320.py has the rest)
        d = self.saves()
        self.start()
        for i in range(8):
            self.write(d + "Saved Games/s", "v%d" % i + "x" * i)
            self.assertTrue(self.ask("saves-copy", game="1551360")["new"])
        c = self.ask("saves", game="1551360")["copies"]
        self.assertEqual(len(c), 6)
        self.write(d + "Saved Games/s", "now, much longer than before")
        self.assertTrue(self.ask("saves-back", game="1551360", copy=c[-1]["copy"])["ok"])
        self.assertEqual(open(os.path.join(self.t, d, "Saved Games/s")).read(), "v2xx")

    def test_a_damaged_copy_changes_nothing(self):
        d = self.saves()
        self.write(d + "Saved Games/s", "good")
        self.start()
        self.ask("saves-copy", game="1551360")
        c = self.ask("saves", game="1551360")["copies"][0]["copy"]
        self.write("home/.local/share/alloy/saves/1551360/%s/0.tar.gz" % c, "junk")
        self.write(d + "Saved Games/s", "precious")
        r = self.ask("saves-back", game="1551360", copy=c)
        self.assertFalse(r["ok"])
        self.assertEqual(open(os.path.join(self.t, d, "Saved Games/s")).read(), "precious")

    def test_a_link_out_of_the_games_folder_isnt_followed(self):
        d = self.saves()
        os.makedirs(os.path.join(self.t, d))
        self.write("home/private/diary.txt", "secret")
        os.symlink(self.t + "/home/private", os.path.join(self.t, d, "Documents"))
        self.start()
        r = self.ask("saves-copy", game="1551360")
        self.assertEqual((r["new"], r["found"]), (False, False))

    def test_not_while_the_game_is_open(self):
        d = self.saves()
        self.write(d + "Saved Games/s", "good")
        self.start()
        self.play("1551360")
        self.until(lambda: self.ask("status")["game"])
        self.assertFalse(self.ask("saves-back", game="1551360", copy="000000000001")["ok"])

    # ---- the update self-check
    def broke(self, name):
        self.start()
        self.until(lambda: (self.ask("status")["check"] or {}).get("version") == "6.0.0")
        self.stop()
        self.write("version", "6.1.0")
        if name:
            self.write(name, "")
        self.start()
        return self.until(lambda: (self.ask("status")["check"] or {}).get("version") == "6.1.0" and self.ask("status")["check"])

    def test_update_that_breaks_the_sound(self):
        self.assertEqual(self.broke("nosound")["broken"], ["sound"])
        self.until(lambda: any("notify" in x and "Go back" in x and "sound" in x for x in self.did()))

    def test_update_that_works_is_quiet(self):
        self.assertEqual(self.broke("")["broken"], [])
        self.assertFalse([x for x in self.did() if x.startswith("notify")])

    def test_a_change_makes_a_point_to_go_back_to(self):
        self.start()
        self.until(lambda: self.did().count("backup snapshot") == 1)
        self.write("home/.local/state/facet/notify-pictures.json", "{}")
        time.sleep(2.5)
        self.assertEqual(self.did().count("backup snapshot"), 1, "not for the shell's own notes")
        self.write("home/.local/state/facet/accent", "ember")
        self.until(lambda: self.did().count("backup snapshot") == 2)

    # ---- phone
    def test_phone(self):
        self.start()
        self.assertIn("No problems", self.ask("phone", what="check")["text"])
        self.assertIn("again within 2 minutes", self.ask("phone", what="update")["text"])
        self.assertNotIn("update download", self.did())
        self.assertEqual(self.ask("phone", what="update")["text"], "Installed.")
        self.play()
        self.until(lambda: self.ask("status")["gaming"])
        self.assertIn("Not going to sleep", self.ask("phone", what="sleep")["text"])
        self.assertNotIn("systemctl suspend", self.did())

    def test_a_damaged_choices_file(self):
        self.write("home/.config/facet/core.json", '{"rules": 7, "games": [], "quiet": "x"')
        self.start()
        self.assertTrue(self.ask("status")["quiet"])


class Undo(unittest.TestCase):
    def setUp(self):
        self.b = b = load("backup600", os.path.join(SF, "libexec", "facet", "backup.py"))
        self.t = tempfile.mkdtemp()
        self.s = {"look": {"accent": "ocean", "theme": "halo"}, "switches": {"nightmode": "off"}, "background": "halo", "pins": "steam"}
        self.v = "6.0.0"
        for k, v in (("UNDO", self.t + "/undo"), ("STATE", self.t + "/state"), ("collect", lambda: json.loads(json.dumps(self.s))), ("version", lambda: self.v), ("documents", lambda: self.t + "/docs")):
            p = mock.patch.object(b, k, v)
            p.start()
            self.addCleanup(p.stop)
        self.addCleanup(shutil.rmtree, self.t, True)

    def test_points(self):
        b = self.b
        self.assertEqual(b.snapshot(1000), {"saved": True, "changed": []})
        self.assertFalse(b.snapshot(1001)["saved"])
        self.s["look"]["accent"] = "ember"
        self.assertEqual(b.snapshot(5000)["changed"], ["Accent colour"])
        self.assertEqual([(p["id"], p["what"]) for p in b.undo_list()], [("000000001000", ["Accent colour"])])

    def test_changes_in_a_row_are_one_step(self):
        b = self.b
        b.snapshot(1000)
        for i, a in enumerate(("ember", "rose", "gold")):
            self.s["look"]["accent"] = a
            b.snapshot(5000 + i * 60)
        self.assertEqual(len(b.undo_list()), 1)
        self.s["look"]["accent"] = "ocean"                 # changed their mind: nothing to undo
        b.snapshot(5300)
        self.assertEqual(b.undo_list(), [])

    def test_an_update_is_a_point_of_its_own(self):
        self.b.snapshot(1000)
        self.v = "6.1.0"
        self.b.snapshot(1100)
        self.assertEqual(self.b.undo_list()[0]["update"], "6.1.0")

    def test_going_back_runs_the_settings_commands_and_can_be_undone(self):
        b, ran = self.b, []
        b.snapshot(1000)
        self.s["look"]["accent"] = "ember"
        b.snapshot(5000)

        def run(cmd, timeout=60):
            ran.append(cmd)
            if cmd[:2] == ["facet-look", "accent"] and len(cmd) == 3 and cmd[2] != "status":
                self.s["look"]["accent"] = cmd[2]
            return 0, ""
        with mock.patch.object(b, "run", run):
            self.assertTrue(b.undo("000000001000")["ok"])
        self.assertIn(["facet-look", "accent", "ocean"], ran)
        self.assertEqual(self.s["look"]["accent"], "ocean")
        self.assertEqual(b.undo_list()[0]["what"], ["Accent colour"])
        self.assertFalse(os.path.exists(self.t + "/docs"), "no copy in Documents for this")

    def test_only_real_points(self):
        for i in ("../../x", "1", "000000009999"):
            with self.assertRaises(SystemExit), mock.patch("builtins.print"):
                self.b.undo(i)

    def test_twenty_at_most(self):
        for i in range(30):
            self.s["pins"] = "app%d" % i
            self.b.snapshot(1000 * (i + 1))
        self.assertEqual(len(self.b.undo_points()), 20)


class Mail(unittest.TestCase):
    def test_waits_on_the_server(self):
        m = load("mail600", os.path.join(SF, "libexec", "facet", "mail.py"))
        a, z = socket.socketpair()
        f = z.makefile("rb")

        class Server:
            sock = a
            r = a.makefile("rb")
            _new_tag = staticmethod(lambda: b"A1")
            send = staticmethod(a.sendall)

            def readline(self):
                return self.r.readline()

        def serve(new):
            self.assertEqual(f.readline(), b"A1 IDLE\r\n")
            z.sendall(b"+ idling\r\n")
            if new:
                z.sendall(b"* 5 EXISTS\r\n")
            self.assertEqual(f.readline(), b"DONE\r\n")
            z.sendall(b"A1 OK\r\n")
        for new in (True, False):
            t = threading.Thread(target=serve, args=(new,))
            t.start()
            self.assertEqual(m.idle_once(Server(), 0.5), new)
            t.join()

    def test_no_accounts(self):
        m = load("mail600b", os.path.join(SF, "libexec", "facet", "mail.py"))
        with mock.patch.object(m, "load_state", lambda: {}):
            self.assertEqual(m.main(["mail.py", "watch"]), 0)

    def test_it_really_runs(self):
        t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, t, True)
        r = subprocess.run([sys.executable, "-I", os.path.join(SF, "libexec", "facet", "mail.py"), "watch"], env={"HOME": t, "PATH": os.environ["PATH"]}, timeout=20)
        self.assertEqual(r.returncode, 0)

    def test_pops_up_when_it_connects_and_starts_over_for_a_new_account(self):
        m = load("mail600c", os.path.join(SF, "libexec", "facet", "mail.py"))
        t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, t, True)
        with open(t + "/check", "w") as f:
            f.write("#!/bin/sh\necho x >> %s/ran\n" % t)
        os.chmod(t + "/check", 0o755)
        st = [{"accounts": [{"email": "greg@example.com"}]}]
        real = threading.Event.wait

        def account(a, wake, stop):
            wake.set()
            time.sleep(0.5)
            st[0] = {"accounts": st[0]["accounts"] + [{"email": "two@example.com"}]}
        with mock.patch.object(m, "load_state", lambda: st[0]), mock.patch.object(m, "watch_account", account), mock.patch.dict(os.environ, FACET_MAIL_CHECK=t + "/check"), \
             mock.patch.object(threading.Event, "wait", lambda s, n=None: real(s, min(n or 1, 0.2))):
            out = sys.stdout
            try:
                self.assertEqual(m.cmd_watch(), 3)
            finally:
                sys.stdout = out
        self.assertTrue(os.path.exists(t + "/ran"))


class LockWatch(unittest.TestCase):
    def test_finds_the_session_three_ways(self):
        class Err(Exception):
            pass
        fake = mock.MagicMock(DBusException=Err, UInt32=int)
        fake.Interface.return_value.Get.return_value = ("2", "/session/_32")
        with mock.patch.dict(sys.modules, {"dbus": fake, "dbus.mainloop": fake, "dbus.mainloop.glib": fake, "gi": mock.MagicMock(), "gi.repository": mock.MagicMock()}):
            m = load("lock600", os.path.join(SF, "libexec", "facet", "niri-lock-watch.py"))
        mgr = mock.MagicMock()
        mgr.GetSession.return_value = "/session/env"
        with mock.patch.dict(os.environ, XDG_SESSION_ID="2"):
            self.assertEqual(m.my_session(mgr, mock.MagicMock()), "/session/env")
            mgr.GetSession.side_effect = mgr.GetSessionByPID.side_effect = Err
            self.assertEqual(m.my_session(mgr, mock.MagicMock()), "/session/_32")
        fake.Interface.return_value.Get.return_value = ("", "/")
        with mock.patch.dict(os.environ), self.assertRaises(SystemExit):
            os.environ.pop("XDG_SESSION_ID", None)
            m.my_session(mgr, mock.MagicMock())


class Wiring(unittest.TestCase):
    def test_every_helper_core_runs_is_in_the_fallback(self):
        e, f = read("build_files/alloy-core/src/engine.rs"), read("system_files/usr/libexec/facet/core-fallback")
        for n in ("niri-windows.py", "niri-lock-watch.py", "nightlight", "idle"):
            self.assertIn('lib("%s")' % n, e)
            self.assertIn("start 'libexec/facet/" + n.replace(".", "\\."), f)
        for n in ("facet-mail-check", "facet-report", "facet-auto-restart"):
            self.assertIn(n + ".timer", f)
            self.assertIn(n + ".timer", read("system_files/usr/lib/systemd/user/alloy-core.service"))

    def test_if_core_cant_start_the_helpers_do(self):
        s = read("system_files/usr/libexec/facet/niri-startup")
        self.assertIn("|| ! alloy-core ping; then", s)
        self.assertIn("OnFailure=alloy-core-fallback.service", read("system_files/usr/lib/systemd/user/alloy-core.service"))
        self.assertLess(s.index("import-environment"), s.index("alloy-core.service"))
        self.assertIn("XDG_SESSION_ID", s)                  # the lock screen's helper needs it

    def test_phone_buttons(self):
        p = read("system_files/usr/bin/facet-phone")
        for w in ("check", "update", "sleep"):
            self.assertIn('"alloy-core phone %s"' % w, p)

    def test_the_shell_asks_itself_when_core_isnt_there(self):
        w = read("system_files/usr/share/vertex/quickshell/facet/Weather.qml")
        self.assertEqual(w.count("!Core.on"), 3)

    def test_what_a_rule_can_do_is_the_same_in_settings_and_core(self):
        r, a = read("system_files/usr/share/vertex/quickshell/facet/RulesSection.qml"), read("build_files/alloy-core/src/actions.rs")
        for k in ("dnd", "volume", "night", "theme", "eq"):
            self.assertIn(('sec.put("%s"' if k == "eq" else 'sec.next("%s"') % k, r)
            self.assertIn('"%s"' % k, a)


if __name__ == "__main__":
    unittest.main()
