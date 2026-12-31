"""3.1.0: the truck logbook: the add-on itself (compiled here, loaded the way the game does),
putting it in and taking it out, and what the window is told."""
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from importlib.machinery import SourceFileLoader

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))
SF = os.path.join(ROOT, "system_files")
QML = os.path.join(SF, "usr/share/vertex/quickshell/facet")
sys.dont_write_bytecode = True
sys.path.insert(0, HERE)


def read(*p):
    with open(os.path.join(ROOT, *p), encoding="utf-8") as f:
        return f.read()


class Home(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t)
        old = dict(os.environ)
        self.addCleanup(lambda: (os.environ.clear(), os.environ.update(old)))
        os.environ.update(HOME=self.t, ALLOY_TRUCK_DIR=self.t + "/shipped", ALLOY_STEAM_RECENT=SF + "/usr/bin/facet-steam-recent")
        os.makedirs(self.t + "/shipped")
        for n in ("alloy-logbook.so", "alloy-logbook.dll"):
            self.put(self.t + "/shipped/" + n, "new " + n)
        loader = SourceFileLoader("truck310", SF + "/usr/libexec/facet/truck.py")
        self.m = importlib.util.module_from_spec(importlib.util.spec_from_loader("truck310", loader))
        loader.exec_module(self.m)
        self.book = self.t + "/.local/share/alloy/truck/trips.jsonl"

    def put(self, p, text=""):
        os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "w") as f:
            f.write(text)
        return p

    def game(self, appid="270880", folder="American Truck Simulator", kinds=("linux_x64",)):
        s = self.t + "/.local/share/Steam/steamapps"
        self.put(s + "/appmanifest_%s.acf" % appid, '"AppState"\n{\n"appid" "%s"\n"name" "x"\n"installdir" "%s"\n}\n' % (appid, folder))
        for k in kinds:
            os.makedirs(s + "/common/%s/bin/%s" % (folder, k), exist_ok=True)
        return s + "/common/%s/bin/" % folder

    def trip(self, **k):
        return json.dumps(dict({"v": 1, "game": "ats", "when": int(time.time()), "from": "A", "to": "B", "cargo": "C", "kg": 1000, "pay": 100, "xp": 1, "damage": 0, "km": 100, "minutes": 60, "drivenM": 100000, "burnedMl": 40000}, **k))


class Collector(Home):
    def test_in_and_out(self):
        b = self.game()
        theirs = self.put(b + "linux_x64/plugins/someone-elses.so", "theirs")
        self.assertFalse(self.m.book()["on"])
        self.assertEqual(self.m.main(["on"]), 0)
        self.assertEqual(open(b + "linux_x64/plugins/alloy-logbook.so").read(), "new alloy-logbook.so")
        self.assertTrue(self.m.book()["on"])
        self.assertEqual(self.m.main(["off"]), 0)
        self.assertEqual(os.listdir(b + "linux_x64/plugins"), ["someone-elses.so"])
        self.assertEqual(open(theirs).read(), "theirs")
        self.assertFalse(self.m.book()["on"])

    def test_never_put_in_by_itself(self):
        b = self.game()
        self.m.book()
        self.assertFalse(os.path.exists(b + "linux_x64/plugins"))
        # but an old one is renewed after an update
        self.put(b + "linux_x64/plugins/alloy-logbook.so", "old")
        self.m.book()
        self.assertEqual(open(b + "linux_x64/plugins/alloy-logbook.so").read(), "new alloy-logbook.so")

    def test_no_game(self):
        self.assertEqual(self.m.book()["games"], [])
        self.assertEqual(self.m.main(["on"]), 1)

    def test_a_strange_folder_name_goes_nowhere(self):
        self.game(folder="../../../x")
        self.assertEqual(self.m.folders(), [])

    def test_under_proton_the_trips_are_collected_once(self):
        b = self.game(kinds=("win_x64",))
        self.m.main(["on"])
        self.assertTrue(os.path.isfile(b + "win_x64/plugins/alloy-logbook.dll"))
        self.put(b + "win_x64/plugins/alloy-trips.jsonl", self.trip(to="One") + "\nrubbish\n" + self.trip(to="Two") + "\n")
        self.assertEqual(self.m.book()["count"], 2)
        self.assertEqual(self.m.book()["count"], 2)
        self.m.main(["off"])
        self.assertEqual(self.m.book()["count"], 2, "turning it off keeps the trips")
        self.assertEqual(os.listdir(b + "win_x64/plugins"), [])

    def test_the_week_and_the_figures(self):
        now = time.mktime((2026, 12, 30, 23, 0, 0, 0, 0, -1))
        self.put(self.book, "\n".join([self.trip(when=int(now) - 20 * 86400, pay=9), self.trip(when=int(now) - 86400, pay=200, to="Old"), "{broken", '"x"', self.trip(when=int(now), pay=300, burnedMl=30000, to="New", kg=18600, damage=21),
                                              self.trip(when=int(now) - 60, game="eut2", drivenM=3000)]))
        b = self.m.book(now)
        self.assertEqual([b["count"], b["trips"][0]["to"], b["trips"][0]["weight"], b["trips"][0]["far"], b["trips"][0]["damage"]], [4, "New", 41000, 62, 2.1])
        self.assertEqual((b["week"]["ats"]["pay"], b["week"]["ats"]["trips"], b["week"]["ats"]["best"][0]), (500, 2, 7.8))
        e = [t for t in b["trips"] if t["game"] == "eut2"][0]
        self.assertEqual((e["far"], e["money"], e["fuel"]), (100, "€", None), "kilometres and euros, and no fuel figure for a short hop")


@unittest.skipUnless(shutil.which("gcc") and os.uname().machine == "x86_64", "no compiler here (the image's build does this)")
class AddOn(Home):
    def run_game(self, code):
        out = self.t + "/built"
        subprocess.run(["bash", os.path.join(ROOT, "build_files/alloy-truck/build.sh"), out], check=True, stdout=subprocess.DEVNULL)
        r = subprocess.run([sys.executable, "-B", "-c", "import sys; sys.path.insert(0, %r)\nfrom fake_truck import *\nA = %r\n%s" % (HERE, out + "/alloy-logbook.so", code)], capture_output=True, text=True, env=dict(os.environ))
        self.assertEqual(r.returncode, 0, r.stderr)
        self.said = r.stdout
        return self.m.trips()

    def test_five_deliveries(self):
        t = self.run_game("play(A)")
        self.assertEqual([x["to"] for x in t], ["Santa Fe", "Amarillo", "Denver", "Salt Lake City", "Boise"])
        self.assertEqual((t[0]["cargo"], t[0]["weight"], t[0]["pay"], t[0]["far"], t[0]["minutes"], t[0]["damage"], t[0]["fuel"]), ("Frozen Food", 41000, 18240, 286, 291, 0, 6.6))
        self.assertEqual(t[3]["damage"], 2.1)

    def test_odd_names_and_two_sittings(self):
        t = self.run_game('''
g = Game(A)
j = dict(source_city='San "Q" \\\\ x\\n', destination_city="é" * 80, cargo="C", cargo_mass=1000.0, income=5)
g.job(**j); g.drive(50.0, 20.0)
g.job(**j)                                   # the trailer was loaded: the same job
g.measure("truck.fuel.amount", 900.0); g.measure("truck.fuel.amount", 100.0)      # filled up, then another truck
g.drive(50.0, 20.0)
g.job(); g.delivered(revenue=-3, distance_km=100)
g.delivered(revenue=7)
g.quit()''')
        self.assertEqual(len(t), 2)
        first = [x for x in t if x["far"] == 62][0]
        self.assertEqual((first["from"], first["pay"]), ('San "Q" \\ x\n', 0))
        self.assertRegex(first["to"], "^é{40,47}$")
        self.assertAlmostEqual(first["fuel"], 5.9, delta=0.1)

    def test_an_older_game_is_left_alone(self):
        self.run_game("g = Game(A, version=(1, 0)); print(g.started); h = Game(A, old=True); print(h.started, h.log)")
        self.assertTrue(self.said.startswith("-1\n-7 "), self.said)


class Shell(unittest.TestCase):
    def test_nothing_runs_while_you_drive(self):
        t = read(QML, "Truck.qml")
        self.assertNotIn("repeat: true", t)
        self.assertIn("if (playing) return;", t)
        self.assertIn("if (proc.pop && more && !truck.playing) truck.open = true;", t)

    def test_the_kits_license_ships(self):
        self.assertIn("SCS Software", read("build_files/alloy-truck/scs/sdk_license.txt"))
        self.assertIn("SCS-LICENSE.txt", read("build_files/alloy-truck/build.sh"))
        self.assertIn("COPY --from=truck /out /usr/lib64/alloy-truck", read("Containerfile"))

    def test_the_first_gear(self):
        r = read("build_files/alloy-core/src/rules.rs")
        self.assertTrue(re.search(r'"id": "racing", "name": "Trucking".*"steam:270880"', r))


if __name__ == "__main__":
    unittest.main()
