"""5.2.0: Task Manager (tasks.py), controllers, printers, phone pairing, sound modes, the
terminal's colours."""
import contextlib
import importlib.util
import io
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
SF = os.path.join(ROOT, "system_files")
QML = os.path.join(SF, "usr/share/vertex/quickshell")
sys.dont_write_bytecode = True


def load(rel, name):
    from importlib.machinery import SourceFileLoader
    loader = SourceFileLoader(name, os.path.join(SF, rel))
    m = importlib.util.module_from_spec(importlib.util.spec_from_loader(name, loader))
    loader.exec_module(m)
    return m


tasks = load("usr/libexec/facet/tasks.py", "tasks")
pads = load("usr/libexec/facet/controllers.py", "controllers")
padmin = load("usr/libexec/facet/printer-admin.py", "padmin")


def read(*p):
    with open(os.path.join(SF, *p), encoding="utf-8") as f:
        return f.read()


def proc(pid, ppid, comm, cmd="", uid=1000, cgroup="", exe=""):
    p = tasks.Proc()
    p.pid, p.ppid, p.comm, p.cmd, p.uid, p.cgroup, p.exe, p.start, p.ticks, p.mem = pid, ppid, comm, cmd.replace(" ", "\0"), uid, cgroup, exe or "/usr/bin/" + comm, 100 + pid, 0, 1 << 20
    return p


class Grouping(unittest.TestCase):
    def setUp(self):
        self.apps = tasks.Apps.__new__(tasks.Apps)
        self.apps.by_id, self.apps.by_exec = {}, {}
        for did, text in (("google-chrome", "[Desktop Entry]\nName=Google Chrome\nExec=/usr/bin/google-chrome-stable %U\nIcon=google-chrome\nStartupWMClass=Google-chrome"),
                          ("steam", "[Desktop Entry]\nName=Steam\nExec=/usr/bin/steam %U\nIcon=steam"), ("vertex-files", "[Desktop Entry]\nName=Files\nExec=facet-files %u\nIcon=system-file-manager"),
                          ("com.discordapp.Discord", "[Desktop Entry]\nName=Discord\nExec=/usr/bin/flatpak run com.discordapp.Discord\nIcon=com.discordapp.Discord")):
            self.apps.add(did, text)
        L = [proc(1, 0, "systemd", uid=0), proc(2, 0, "kthreadd", uid=0), proc(9, 2, "kworker/0:1", uid=0), proc(40, 1, "NetworkManager", uid=0),
             proc(100, 1, "systemd", "/usr/lib/systemd/systemd --user"), proc(110, 100, "niri", "niri --session"), proc(120, 110, "bash", "bash /usr/bin/facet-session"),
             proc(130, 120, "qs", "qs -p /usr/share/vertex/quickshell/facet/shell.qml"), proc(131, 130, "python3", "/usr/bin/python3 -I /usr/libexec/facet/windows.py"),
             proc(200, 100, "chrome", "/opt/google/chrome/chrome", exe="/opt/google/chrome/chrome"), proc(201, 200, "chrome", "/opt/google/chrome/chrome --type=renderer"),
             proc(300, 130, "steam", "/home/greg/.local/share/Steam/ubuntu12_32/steam"), proc(301, 300, "steamwebhelper", "steamwebhelper"),
             proc(310, 300, "reaper", "/home/greg/Steam/ubuntu12_32/reaper SteamLaunch AppId=1551360 -- proton"), proc(311, 310, "ForzaHorizon5.e", "Z:\\Forza"),
             proc(400, 130, "qs", "qs -p /usr/share/vertex/quickshell/facet-files/shell.qml"),
             proc(500, 100, "bwrap", "bwrap", cgroup="0::/user.slice/app-flatpak-com.discordapp.Discord-1234.scope"), proc(501, 500, "Discord", "Discord", cgroup="0::/user.slice/app-flatpak-com.discordapp.Discord-1234.scope"),
             proc(600, 100, "kdeconnectd", "/usr/bin/kdeconnectd"), proc(700, 110, "xwayland-satell", "xwayland-satellite")]
        self.p = {x.pid: x for x in L}
        self.wins = [(200, "google-chrome", "YouTube"), (301, "steam", "Steam"), (700, "steam_app_1551360", "Forza Horizon 5"), (400, "vertex-files", "Home")]
        self.g = tasks.group(self.p, self.wins, self.apps, 1000)

    def pids(self, key):
        return sorted(x.pid for x in self.g[key]["procs"])

    def test_apps(self):
        self.assertEqual((self.g["app:google-chrome"]["name"], self.pids("app:google-chrome")), ("Google Chrome", [200, 201]))
        self.assertEqual((self.g["app:steam"]["kind"], self.pids("app:steam")), ("app", [300, 301]))
        self.assertEqual((self.g["game:1551360"]["name"], self.pids("game:1551360")), ("Forza Horizon 5", [310, 311]), "a game is its own, not part of Steam")
        self.assertEqual((self.g["app:vertex-files"]["name"], self.pids("app:vertex-files")), ("Files", [400]))
        self.assertEqual((self.g["app:com.discordapp.Discord"]["name"], self.pids("app:com.discordapp.Discord")), ("Discord", [500, 501]))

    def test_the_rest(self):
        self.assertEqual(self.g["vertex"]["kind"], "vertex")
        self.assertEqual(self.pids("vertex"), [100, 110, 120, 130, 131, 700])
        self.assertEqual(self.g["bg:kdeconnectd"]["kind"], "background")
        self.assertEqual(self.g["system:NetworkManager"]["kind"], "system")
        self.assertEqual(self.pids("kernel"), [2, 9])
        self.assertEqual(sum(len(g["procs"]) for g in self.g.values()), len(self.p), "nothing is counted twice or lost")


class Ending(unittest.TestCase):
    def start(self, code):
        p = subprocess.Popen([sys.executable, "-c", code], stdout=subprocess.PIPE)
        self.addCleanup(lambda: (p.poll() is None and p.kill(), p.wait(), p.stdout.close()))
        p.stdout.readline()
        import threading
        threading.Thread(target=p.wait, daemon=True).start()
        return p, "%d:%d" % (p.pid, tasks.stat(p.pid)[3])

    def tool(self, *a):
        # (detached, so that the test itself isn't the parent it refuses to end)
        r = subprocess.run([sys.executable, os.path.join(SF, "usr/libexec/facet/tasks.py"), *a], capture_output=True, text=True)
        return json.loads(r.stdout)

    def test_ends(self):
        p, t = self.start("print(1, flush=True)\nimport time; time.sleep(60)")
        self.assertEqual(self.tool("end", t), {"ok": True, "left": [], "error": ""})

    def tree(self, sh):
        """A program started by a shell that waits for it: every process in it, like the UI passes."""
        p = subprocess.Popen(["bash", "-c", sh], stdout=subprocess.PIPE, start_new_session=True)
        p.stdout.readline()
        time.sleep(0.2)
        import threading
        threading.Thread(target=p.wait, daemon=True).start()
        self.addCleanup(lambda: (subprocess.run(["pkill", "-KILL", "-s", str(p.pid)]), p.wait(), p.stdout.close()))
        return ["%d:%d" % (x.pid, x.start) for x in tasks.read_all({}).values() if os.path.exists("/proc/%d" % x.pid) and os.getsid(x.pid) == p.pid]

    def test_the_real_program_is_asked_not_its_wrapper(self):
        t = self.tree("%s -c 'print(1, flush=True); import time; time.sleep(60)'; true" % sys.executable)
        self.assertEqual(len(t), 2, "a shell and the program")
        self.assertEqual(self.tool("end", *t), {"ok": True, "left": [], "error": ""})
        self.assertFalse([x for x in t if tasks.still(*map(int, x.split(":")))], "nothing is left running")

    def test_whats_left_is_reported(self):
        t = self.tree("%s -c 'import signal, time; signal.signal(15, signal.SIG_IGN); print(1, flush=True); time.sleep(60)'; true" % sys.executable)
        r = self.tool("end", *t)
        self.assertFalse(r["ok"])
        self.assertEqual(sorted(r["left"]), sorted(t))
        self.assertTrue(self.tool("force", *t)["ok"])

    def test_who_is_asked(self):
        app = {x.pid: x for x in (proc(5, 1, "bwrap"), proc(6, 5, "bwrap"), proc(7, 6, "Discord"), proc(8, 7, "Discord"))}
        self.assertEqual([p for p, _ in tasks.ask_first(app)], [7])
        app = {x.pid: x for x in (proc(5, 1, "reaper", "reaper SteamLaunch AppId=12 -- x"), proc(6, 5, "wineserver"))}
        self.assertEqual(sorted(p for p, _ in tasks.ask_first(app)), [5, 6])

    def test_kde_session_is_not_endable(self):
        for n in ("startplasma-way", "kwin_wayland_wr", "kglobalacceld", "kactivitymanage", "plasmashell", "ksmserver"):
            self.assertTrue(tasks.is_vertex(proc(9, 1, n)), n)

    def test_stuck_then_forced(self):
        p, t = self.start("import signal, time\nsignal.signal(signal.SIGTERM, signal.SIG_IGN)\nprint(1, flush=True)\ntime.sleep(60)")
        self.assertEqual(self.tool("end", t), {"ok": False, "left": [t], "error": ""})
        self.assertTrue(self.tool("force", t)["ok"])

    def test_a_reused_number_is_left_alone(self):
        p, t = self.start("print(1, flush=True)\nimport time; time.sleep(60)")
        self.assertTrue(self.tool("end", "%d:%d" % (p.pid, 5))["ok"])
        self.assertIsNone(p.poll())

    def test_the_desktop_cant_be_ended(self):
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, True)
        f = d + "/usr/libexec/facet/thing.py"
        os.makedirs(os.path.dirname(f))
        with open(f, "w") as h:
            h.write("print(1, flush=True)\nimport time; time.sleep(60)")
        p = subprocess.Popen([sys.executable, f], stdout=subprocess.PIPE)
        self.addCleanup(lambda: (p.kill(), p.wait(), p.stdout.close()))
        p.stdout.readline()
        r = self.tool("force", "%d:%d" % (p.pid, tasks.stat(p.pid)[3]))
        self.assertFalse(r["ok"])
        self.assertIn("part of the system", r["error"])
        self.assertIsNone(p.poll())
        self.assertFalse(self.tool("end", "1:%d" % tasks.stat(1)[3])["ok"])

    def test_bad_arguments(self):
        self.assertFalse(self.tool("end", "12; rm")["ok"])

    def test_watch(self):
        p = subprocess.Popen([sys.executable, os.path.join(SF, "usr/libexec/facet/tasks.py"), "watch", "0.3"], stdout=subprocess.PIPE, text=True)
        try:
            for _ in range(3):
                d = json.loads(p.stdout.readline())
            self.assertGreater(d["mem"]["total"], 0)
            self.assertTrue(0 <= d["cpu"]["load"] <= 100)
            self.assertTrue(d["items"] and all(k in d["items"][0] for k in ("key", "name", "kind", "cpu", "mem", "end")))
        finally:
            p.terminate()
            p.stdout.close()
            p.wait()

    def test_nvidia_line(self):
        g = tasks.Gpu.parse("NVIDIA GeForce RTX 3060, 43, 61, 2210, 12288, 88.15")
        self.assertEqual((g["name"], g["load"], g["temp"], g["total"]), ("GeForce RTX 3060", 43, 61, 12288 * 1048576))
        self.assertIsNone(tasks.Gpu.parse("NVIDIA-SMI has failed because it couldn't communicate with the NVIDIA driver."))


class Controllers(unittest.TestCase):
    def test_kinds(self):
        self.assertEqual(pads.kind({1: [304, 305, 310], 3: [0, 1, 3, 4]}, "Xbox Wireless Controller"), "pad")
        self.assertEqual(pads.kind({1: list(range(288, 300)), 3: [0, 1, 2, 5]}, "Logitech G29 Driving Force Racing Wheel"), "wheel")
        self.assertEqual(pads.kind({1: list(range(288, 300)), 3: [0, 1, 6]}, "Thrustmaster T.16000M"), "stick")
        self.assertEqual(pads.kind({1: list(range(1, 120))}, "Keyboard"), "", "keyboards are never opened")
        self.assertEqual(pads.kind({1: [272, 273, 274], 2: [0, 1]}, "Mouse"), "")
        self.assertEqual(pads.kind({1: [330, 325, 272], 3: [0, 1]}, "Touchpad"), "")

    def test_x_and_y(self):
        self.assertEqual((pads.PAD[307], pads.PAD[308]), ("x", "y"), "Xbox: the letter on the button")
        self.assertEqual((pads.BY_PLACE[307], pads.BY_PLACE[308]), ("y", "x"), "PlayStation: where it is")

    def test_level(self):
        self.assertEqual(pads.level(0, -32768, 32767, False), 0.0)
        self.assertEqual(pads.level(1023, 0, 1023, True), 1.0)
        self.assertEqual(pads.level(5, 5, 5, True), 0.0)


class Tools(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.bin = self.tmp + "/bin"
        os.makedirs(self.bin)
        self.log = self.tmp + "/log"
        self.env = dict(os.environ, HOME=self.tmp, XDG_STATE_HOME=self.tmp + "/state", XDG_CONFIG_HOME=self.tmp + "/config", XDG_DATA_HOME=self.tmp + "/data", PATH=self.bin + ":" + os.environ["PATH"], FACET_SYSTEM_TEST="1")

    def fake(self, name, body):
        with open(self.bin + "/" + name, "w") as f:
            f.write('#!/bin/bash\necho "%s $*" >> "%s"\n%s\n' % (name, self.log, body))
        os.chmod(self.bin + "/" + name, 0o755)

    def tool(self, name, *a):
        return subprocess.run([sys.executable, os.path.join(SF, "usr/bin", name), *a], capture_output=True, text=True, env=self.env, timeout=30)

    def test_find_printers(self):
        self.fake("lpstat", 'echo "printer HP_ENVY_6000 is idle.  enabled since x"')
        self.fake("ippfind", r"printf 'Brother HL @ den\tipp://brother.local:631/ipp/print\tBrother HL-L2350DW\nHP ENVY 6000 [A1]\tipps://hp.local/ipp/print\tHP\nBrother HL\tipps://brother.local/ipp/print\tx\nodd\thttp://x/\ty\n'")
        self.assertEqual(json.loads(self.tool("facet-system", "printers", "find").stdout), [{"name": "Brother HL", "uri": "ipp://brother.local:631/ipp/print", "model": "Brother HL-L2350DW"}], "each once, and not the one that's set up")

    def test_add_printer(self):
        self.fake("lpstat", "")
        self.fake("lpoptions", "")
        self.fake("pkexec", "exit 0")
        self.assertTrue(json.loads(self.tool("facet-system", "printers", "add", "Brother HL (den)", "ipp://b/ipp/print").stdout)["ok"])
        with open(self.log) as f:
            self.assertIn("pkexec /usr/libexec/facet/printer-admin.py add Brother_HL ipp://b/ipp/print", f.read())
        self.fake("pkexec", "exit 126")
        self.assertEqual(json.loads(self.tool("facet-system", "printers", "add", "B", "ipp://b/ipp/print").stdout), {"ok": False, "error": ""}, "cancelled: no complaint")
        self.assertEqual(json.loads(self.tool("facet-system", "printers", "address", "192.168.1.40").stdout), {"ok": True, "uri": "ipp://192.168.1.40/ipp/print"})
        self.assertFalse(json.loads(self.tool("facet-system", "printers", "address", "-v x").stdout)["ok"])

    def test_printer_admin_takes_nothing_odd(self):
        ran = []
        padmin.run = lambda *c: ran.append(c) or 0
        for bad in (["add", "x", "file:///etc/passwd"], ["add", "-x", "ipp://a/"], ["add", "a b", "ipp://a/"], ["add", "a", "ipp://a/;reboot"], ["add", "a", "ipp://a/ -o x"], ["add", "a", "ipp://a/x\n"], ["remove", "a\n"], ["remove", "../x"], ["remove"], []):
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(padmin.main(bad), 2, bad)
        self.assertEqual(ran, [])
        self.assertEqual(padmin.main(["add", "Brother", "ipps://b.local:631/ipp/print"]), 0)
        self.assertEqual(ran, [("lpadmin", "-p", "Brother", "-E", "-v", "ipps://b.local:631/ipp/print", "-m", "everywhere")])

    def test_sound_modes(self):
        self.fake("pactl", """[ "$1" = -f ] && echo '[{"name": "bluez_card.1", "active_profile": "a2dp", "properties": {"device.description": "HyperX"}, "profiles": {"off": {"description": "Off", "priority": 0, "available": true}, "a2dp": {"description": "High Fidelity Playback (A2DP Sink, codec AAC)", "priority": 20, "available": true}, "hdmi": {"description": "x", "priority": 3, "available": false}}}]'
true""")
        d = json.loads(self.tool("facet-system", "sound").stdout)["cards"][0]
        self.assertEqual((d["name"], d["mode"], [m["id"] for m in d["modes"]]), ("HyperX", "a2dp", ["a2dp", "off"]))
        self.assertTrue(d["modes"][0]["name"].startswith("Music"))
        self.assertEqual(self.tool("facet-system", "sound", "mode", "bluez_card.1", "off").returncode, 0)
        self.assertEqual(self.tool("facet-system", "sound", "mode", "--help", "off").returncode, 2)

    def test_phone_pairing(self):
        self.fake("busctl", '''case "$*" in
            *forceOnNetworkChange*) ;;
            *" devices "*) echo '{"type":"as","data":[["abcd1234","ffff0000"]]}' ;;
            *abcd1234*pairState*) echo '{"type":"i","data":2}' ;;
            *ffff0000*pairState*) echo '{"type":"i","data":3}' ;;
            *abcd1234*device\\ name*) echo '{"type":"s","data":"Galaxy"}' ;;
            *abcd1234*type*) echo '{"type":"s","data":"phone"}' ;;
            *verificationKey*) echo '{"type":"s","data":"4F2A"}' ;; esac''')
        self.assertEqual(json.loads(self.tool("facet-phone", "nearby").stdout), [{"id": "abcd1234", "name": "Galaxy", "type": "phone", "state": "asks", "code": "4F2A"}])
        self.tool("facet-phone", "pair", "abcd1234")
        self.tool("facet-phone", "unpair", "ffff0000")
        with open(self.log) as f:
            log = f.read()
        self.assertIn("abcd1234 org.kde.kdeconnect.device acceptPairing", log)
        self.assertIn("ffff0000 org.kde.kdeconnect.device unpair", log)

    def test_terminal_colours(self):
        look = read("usr/libexec/facet/terminal-look").replace("/usr/share/vertex/terminal", SF + "/usr/share/vertex/terminal")
        with open(self.tmp + "/look", "w") as f:
            f.write(look)
        def go(palette):
            open(self.log, "w").close()
            self.fake("gsettings", '''case "$*" in list-schemas) echo org.gnome.Ptyxis ;; *"get org.gnome.Ptyxis default-profile-uuid") echo "'abc123'" ;; get*palette) echo "'%s'" ;; esac''' % palette)
            subprocess.run(["bash", self.tmp + "/look"], env=self.env, check=True)
            with open(self.log) as f:
                return "set org.gnome.Ptyxis.Profile:/org/gnome/Ptyxis/Profiles/abc123/ palette vertex-halo" in f.read()
        self.assertTrue(go("gnome"))
        self.assertTrue(os.path.exists(self.tmp + "/data/org.gnome.Ptyxis/palettes/vertex-halo.palette"))
        self.assertFalse(go("gnome"), "once: picking another later is your choice")
        os.unlink(self.tmp + "/state/facet/terminal-look")
        self.assertFalse(go("dracula"), "colours you picked stay")
        p = read("usr/share/vertex/terminal/vertex-halo.palette")
        for part in ("[Dark]", "[Light]"):
            block = p[p.index(part):].split("\n\n")[0]
            self.assertEqual(len(re.findall(r"^Color\d+=#[0-9A-F]{6}$", block, re.M)), 16)


class Wiring(unittest.TestCase):
    def test_opens(self):
        o = read("usr/bin/facet-open")
        self.assertLess(o.index("exec vertex-tasks"), o.index("exec plasma-systemmonitor"))
        self.assertIn('Ctrl+Shift+Escape', read("usr/share/vertex/niri/config.kdl"))
        s = read("usr/share/vertex/quickshell/facet/SettingsWindow.qml")
        self.assertIn("ControllersSection {", s)
        self.assertIn("PhonePairing {", s)
        self.assertNotIn("kcm_pulseaudio", read("usr/share/vertex/quickshell/facet/SoundSection.qml"))

    def test_task_list_holds_still(self):
        t = read("usr/share/vertex/quickshell/facet-tasks/Tasks.qml")
        self.assertIn("if (listHover.hovered && !force)", t)


if __name__ == "__main__":
    unittest.main()
