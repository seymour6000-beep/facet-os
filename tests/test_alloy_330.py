"""Alloy 3.3: Ask Alloy, the PC doctor, the Software Inc. page and the truck dashboard."""
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import unittest
import urllib.error
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LIB = os.path.join(ROOT, "system_files/usr/libexec/facet")
QML = os.path.join(ROOT, "system_files/usr/share/vertex/quickshell/facet")


def port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def text(*p):
    with open(os.path.join(ROOT, *p), encoding="utf-8") as f:
        return f.read()


class Base(unittest.TestCase):
    def setUp(self):
        self.home = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.home, True)
        self.env = {**os.environ, "HOME": self.home, "PYTHONDONTWRITEBYTECODE": "1", "no_proxy": "*"}
        for k in ("XDG_CONFIG_HOME", "XDG_STATE_HOME", "XDG_DATA_HOME"):
            self.env.pop(k, None)

    def run_(self, name, *a, **env):
        return subprocess.run([sys.executable, "-IB", os.path.join(LIB, name), *a], capture_output=True, text=True, env={**self.env, **env}, timeout=60)

    def start(self, *a, **k):
        p = subprocess.Popen([sys.executable, *a], env={**self.env, **k.pop("env", {})}, **k)
        self.addCleanup(lambda: (p.kill(), p.wait(), [f.close() for f in (p.stdin, p.stdout) if f]))
        return p


class Doctor(Base):
    def bin(self, **tools):
        b = os.path.join(self.home, "bin")
        os.makedirs(b, exist_ok=True)
        for n, s in tools.items():
            with open(os.path.join(b, n.replace("_", "-")), "w") as f:
                f.write("#!/bin/bash\n" + s)
            os.chmod(os.path.join(b, n.replace("_", "-")), 0o755)
        return b + ":/usr/bin:/bin"

    def look(self, path):
        d = json.loads(self.run_("doctor.py", "check", PATH=path).stdout)
        for c in d["checks"]:
            self.assertEqual(set(c), {"id", "name", "state", "says", "fix", "page"})
            self.assertEqual(c["fix"] == "", c["state"] == "ok", c)
            self.assertEqual(c["page"] != "", c["state"] == "look", c)
        return {c["id"]: c for c in d["checks"]}

    def test_finds_and_fixes(self):
        s = os.path.join(self.home, "muted")
        open(s, "w").close()
        disks = {"type": "a{oa{sa{sv}}}", "data": [{"/d/1": {"org.freedesktop.UDisks2.Drive": {"Model": {"type": "s", "data": "Old Disk"}}, "org.freedesktop.UDisks2.Drive.Ata": {"SmartFailing": {"type": "b", "data": True}}},
                                                  "/d/2": {"org.freedesktop.UDisks2.Drive": {}, "org.freedesktop.UDisks2.NVMe.Controller": {"SmartCriticalWarning": {"type": "as", "data": []}}}}]}
        p = self.bin(wpctl='if [ "$1" = set-mute ]; then rm -f %s; elif [ -e %s ]; then echo "Volume: 0.40 [MUTED]"; else echo "Volume: 0.40"; fi\n' % (s, s), nmcli="echo full\n", busctl="cat <<'X'\n%s\nX\n" % json.dumps(disks),
                     facet_update='echo \'{"booted": "3.2.0", "staged": "3.3.0", "auto": true, "busy": false}\'\n', facet_dnd="echo off\n", timedatectl="printf 'NTP=yes\\nNTPSynchronized=yes\\n'\n",
                     systemctl='case "$*" in *list-units*) echo "facet-clips.service loaded failed failed Clips" ;; *is-active*) echo active ;; esac\n')
        c = self.look(p)
        self.assertEqual((c["sound"]["state"], c["sound"]["fix"]), ("fix", "Unmute"))
        self.assertEqual(c["drives"]["state"], "look")
        self.assertIn("Old Disk", c["drives"]["says"])
        self.assertEqual((c["updates"]["page"], c["internet"]["state"], c["clock"]["state"], c["core"]["state"]), ("restart", "ok", "ok", "ok"))
        self.assertIn("facet-clips", c["programs"]["says"])
        r = json.loads(self.run_("doctor.py", "fix", "sound", PATH=p).stdout)
        self.assertEqual((r["state"], r["says"]), ("ok", "On, at 40%"))
        self.assertEqual(self.run_("doctor.py", "fix", "storage", PATH=p).returncode, 2)      # nothing is ever deleted

    def test_words(self):
        s = text("system_files/usr/libexec/facet/doctor.py")
        self.assertNotRegex(s, r"unlink|rmtree|\brm\b|pkexec|sudo")
        pages = set(re.findall(r'\{ id: "(\w+)"', text("system_files/usr/share/vertex/quickshell/facet/SettingsWindow.qml"))) | {"restart", "taskmanager"}
        for page in re.findall(r'look\(.*, "(\w+)"\)', s):
            self.assertIn(page, pages)


class Company(Base):
    LINE = 'ALLOY-COMPANY {"v":1,"name":"Tidewater","money":%d,"year":1994,"month":%d,"people":42,"teams":6,"making":["Beacon"],"products":[{"name":"Paint","users":10,"price":4950,"out":7},{"name":"Office","users":900,"price":1000,"out":9}]}\n'

    def game(self):
        steam = os.path.join(self.home, ".local/share/Steam")
        os.makedirs(os.path.join(steam, "steamapps/common/Software Inc"))
        with open(os.path.join(steam, "steamapps/appmanifest_362620.acf"), "w") as f:
            f.write('"AppState"\n{\n\t"appid"\t"362620"\n\t"installdir"\t"Software Inc"\n}\n')
        return os.path.join(steam, "steamapps/common/Software Inc"), os.path.join(steam, "steamapps/compatdata/362620/pfx/drive_c/users/steamuser/AppData/LocalLow/Coredumping/Software Inc_")

    def run_(self, *a):
        return super().run_("company.py", *a, ALLOY_STEAM_RECENT=os.path.join(ROOT, "system_files/usr/bin/facet-steam-recent"), ALLOY_COMPANY_DIR=os.path.join(ROOT, "system_files/usr/share/alloy/softwareinc/AlloyCompany"))

    def book(self):
        return json.loads(self.run_("book").stdout)

    def test_no_game(self):
        self.assertEqual(self.book(), {"installed": False, "on": False, "stopped": False, "company": None})
        self.assertEqual(self.run_("on").returncode, 1)

    def test_in_and_out(self):
        game, logs = self.game()
        os.makedirs(os.path.join(game, "DLLMods/Other"))
        self.assertEqual(self.run_("on").returncode, 0)
        self.assertEqual(sorted(os.listdir(os.path.join(game, "DLLMods/AlloyCompany"))), ["AlloyCompany.cs", "meta.tyd"])
        self.assertTrue(self.book()["on"])
        os.makedirs(logs)
        with open(os.path.join(logs, "Player.log"), "w") as f:
            f.write("Mono path\n" + self.LINE % (1000, 1) + "UnityEngine.Debug:Log(Object)\n" + self.LINE % (1500, 2) + "ALLOY-COMPANY {broken\n" + self.LINE % (1200, 3))
        c = self.book()["company"]
        self.assertEqual((c["name"], c["months"], c["up"], c["people"]), ("Tidewater", [1000, 1500, 1200], -300, 42))
        self.assertEqual([p["name"] for p in c["products"]], ["Office", "Paint"])
        self.assertEqual(c["products"][1]["price"], 49.5)
        # an older save was opened: what came after isn't true any more; and reading twice changes nothing
        with open(os.path.join(logs, "Player.log"), "w") as f:
            f.write(self.LINE % (1700, 2) + "ALLOY-COMPANY-STOPPED\n")
        self.assertEqual(self.book()["company"]["months"], [1000, 1700])
        b = self.book()
        self.assertEqual((b["company"]["months"], b["stopped"]), ([1000, 1700], True))
        self.assertEqual(self.run_("off").returncode, 0)
        self.assertEqual(os.listdir(os.path.join(game, "DLLMods")), ["Other"])
        self.assertEqual(self.book()["company"]["money"], 1700)

    @unittest.skipUnless(shutil.which("mcs") and shutil.which("mono"), "no C# compiler here")
    def test_the_add_on_compiles_as_the_game_does_it(self):
        exe = os.path.join(self.home, "t.exe")
        subprocess.run(["mcs", "-langversion:3", "-out:" + exe, os.path.join(ROOT, "tests/fake_softwareinc.cs"), os.path.join(ROOT, "system_files/usr/share/alloy/softwareinc/AlloyCompany/AlloyCompany.cs")], check=True, capture_output=True)
        out = subprocess.run(["mono", exe], capture_output=True, text=True).stdout.splitlines()
        self.assertEqual(len(out), 1)           # switched off: it says nothing more
        self.assertEqual(json.loads(out[0][14:])["products"][0], {"name": 'Harbour "Office" 3', "users": 12400, "price": 4950, "out": 7})

    def test_the_add_on_only_reads(self):
        s = re.sub(r"//.*", "", text("system_files/usr/share/alloy/softwareinc/AlloyCompany/AlloyCompany.cs"))
        self.assertNotRegex(s, r"System\.IO|System\.Net|Reflection|GetType|GiveMeFreedom|\benum\b|MakeTransaction|SaveSetting")
        self.assertNotRegex(s, r"(mine|product|work|Instance)\.\w+ *[-+]?= ")


class Dash(Base):
    def test_from_the_game_to_the_page(self):
        if not shutil.which("gcc"):
            self.skipTest("no compiler")
        subprocess.run(["bash", os.path.join(ROOT, "build_files/alloy-truck/build.sh"), os.path.join(self.home, "out")], check=True, capture_output=True)
        live = "/dev/shm/alloy-truck.json"
        self.addCleanup(lambda: os.path.exists(live) and os.unlink(live))
        self.start(os.path.join(ROOT, "tests/fake_truck.py"), os.path.join(self.home, "out/alloy-logbook.so"), "cruise")
        n = port()
        self.start("-IB", os.path.join(LIB, "dash.py"), "serve", env={"ALLOY_DASH_PORT": str(n), "ALLOY_DASH_DIR": os.path.join(ROOT, "system_files/usr/share/alloy/dash"), "ALLOY_FONT_DIR": os.path.join(ROOT, "system_files/usr/share/fonts/barlow")})
        ask = urllib.request.build_opener(urllib.request.ProxyHandler({}))
        at = "http://127.0.0.1:%d" % n
        for _ in range(50):
            try:
                page = ask.open(at + "/", timeout=2)
                break
            except OSError:
                time.sleep(0.1)
        self.assertIn(b"Alloy dashboard", page.read())
        self.assertIn("default-src 'none'", page.headers["Content-Security-Policy"])
        self.assertEqual(ask.open(at + "/bold.ttf", timeout=2).status, 200)
        for bad in ("/../truck.py", "/etc/passwd", "/live?x=1"):
            with self.assertRaises(urllib.error.HTTPError):
                ask.open(at + bad, timeout=2)
        time.sleep(0.5)
        s = ask.open(at + "/live", timeout=5)
        d = json.loads(s.readline()[6:])
        s.close()
        self.assertEqual({k: d[k] for k in ("on", "driving", "speed", "limit", "over", "gear", "range", "rest", "to", "toGo", "left", "spare", "pay", "miles", "money")},
                         {"on": True, "driving": True, "speed": 62, "limit": 65, "over": False, "gear": "11", "range": 340, "rest": 190, "to": "Santa Fe", "toGo": 108, "left": 112, "spare": 188, "pay": 18240, "miles": True, "money": "$"})
        self.assertEqual(os.stat(live).st_mode & 0o777, 0o600)

    def test_nothing_strange_is_read(self):
        f = os.path.join(self.home, "live")
        run = lambda: json.loads(subprocess.run([sys.executable, "-IBc", "import importlib.util as u,json;s=u.spec_from_file_location('d',%r);m=u.module_from_spec(s);s.loader.exec_module(m);print(json.dumps(m.view()))" % os.path.join(LIB, "dash.py")], capture_output=True, text=True, env={**self.env, "ALLOY_DASH_LIVE": f}).stdout)
        self.assertEqual(run(), {"on": False})
        os.symlink("/etc/hostname", f)
        self.assertEqual(run(), {"on": False})
        os.unlink(f)
        for bad in ("[]", "{", '{"speed":"x"}', '{"speed":1e99,"gear":-2,"game":"eut2"}'):
            with open(f, "w") as o:
                o.write(bad)
            run()
        self.assertEqual((run()["gear"], run()["money"]), ("R2", "€"))

    def test_only_at_home(self):
        z = "system_files/usr/lib/firewalld/zones/"
        self.assertIn('port="8787"', text(z + "facet-home.xml"))
        self.assertNotIn("8787", text(z + "facet.xml"))
        self.assertIn("running: truck.dash", text("system_files/usr/share/vertex/quickshell/facet/Truck.qml"))


class Desktop(unittest.TestCase):
    def test_every_window_opens_and_closes_by_name(self):
        """smoke-shell.sh, an hour into the real build, opens and closes every one of them."""
        import glob
        import re
        left = re.search(r"grep -vxE '([a-z|]+)'", text("tests/smoke-shell.sh")).group(1).split("|")
        seen = 0
        for f in glob.glob(os.path.join(ROOT, "system_files/usr/share/vertex/quickshell/facet/**/*.qml"), recursive=True):
            for name, body in re.findall(r'IpcHandler \{\s*(?://[^\n]*\n\s*)?target: "([a-z]+)"(.*?)\n {4}\}', open(f, encoding="utf-8").read(), re.S):
                if name not in left:
                    seen += 1
                    for what in ("open", "close"):
                        self.assertRegex(body, r"function %s\(\)" % what, name + " can't " + what)
        self.assertGreater(seen, 20)

    @unittest.skipUnless(shutil.which("node"), "no node")
    def test_ask_understands(self):
        r = subprocess.run(["node", os.path.join(ROOT, "tests/ask_test.mjs")], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_wired_up(self):
        shell = text("system_files/usr/share/vertex/quickshell/facet/shell.qml")
        for w, f, app in (("Doctor", "DoctorWindow", "doctor"), ("Company", "CompanyWindow", "company")):
            self.assertIn('active: %s.open; source: Qt.resolvedUrl("%s.qml")' % (w, f), shell)
            self.assertTrue(os.path.exists(os.path.join(QML, f + ".qml")))
            self.assertIn("ipc call %s open" % app, text("system_files/usr/share/applications/facet-%s.desktop" % app))
            for t in ("Halo", "hicolor"):
                self.assertTrue(os.path.exists(os.path.join(ROOT, "system_files/usr/share/icons", t, "scalable/apps/facet-%s.svg" % app)))
        for f in ("doctor", "company", "dash"):
            self.assertTrue(os.access(os.path.join(LIB, f + ".py"), os.X_OK))
        # nothing of the house or the car: he doesn't use Harbour
        for d, _, fs in os.walk(QML):
            for f in fs:
                if f.endswith((".qml", ".js")):
                    self.assertNotRegex(text(os.path.join(d, f)), r"(?<![\w.])Home\.[a-z]|[Hh]arbour|Maverick", f)


if __name__ == "__main__":
    unittest.main()
