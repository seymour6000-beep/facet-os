"""Alloy 3.4: your Ford, straight from Ford (ford.py with a stand-in for Ford)."""
import importlib.util
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import unittest
import urllib.error
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FORD = os.path.join(ROOT, "system_files/usr/libexec/facet/ford.py")
QML = os.path.join(ROOT, "system_files/usr/share/vertex/quickshell/facet")
ME = {"id": "pretend-client-id", "secret": "pretend-client-secret"}
sys.dont_write_bytecode = True
web = urllib.request.build_opener(urllib.request.ProxyHandler({}))


def port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def text(*p):
    with open(os.path.join(ROOT, *p), encoding="utf-8") as f:
        return f.read()


class Ford(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)
        self.far, self.near, self.log = port(), port(), self.t + "/log"
        open(self.log, "w").close()
        os.makedirs(self.t + "/bin")
        with open(self.t + "/bin/notify-send", "w") as f:
            f.write('#!/bin/sh\necho "$6|$7" >> "$HOME/notes"\n')
        os.chmod(self.t + "/bin/notify-send", 0o755)
        self.env = {k: v for k, v in os.environ.items() if not k.startswith("XDG_") and "proxy" not in k.lower()}
        self.env.update(HOME=self.t, PATH=self.t + "/bin:" + os.environ["PATH"], PYTHONDONTWRITEBYTECODE="1", ALLOY_FORD_URL="http://127.0.0.1:%d" % self.far, ALLOY_FORD_PORT=str(self.near), ALLOY_FORD_EVERY="0.4", ALLOY_FORD_SOONEST="0.1", ALLOY_FORD_WAIT="6")
        self.fake = self.start(os.path.join(ROOT, "tests/fake_ford.py"), str(self.far), self.log)
        for _ in range(80):
            try:
                socket.create_connection(("127.0.0.1", self.far), 0.2).close()
                break
            except OSError:
                time.sleep(0.05)

    def start(self, *a):
        p = subprocess.Popen([sys.executable, *a], env=self.env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        self.addCleanup(lambda: (p.kill(), p.wait(), p.stdin.close(), p.stdout.close()))
        return p

    def link(self, q=ME):
        p = self.start(FORD, "link")
        p.stdin.write(json.dumps(q) + "\n")
        p.stdin.flush()
        return p, json.loads(p.stdout.readline())

    def linked(self):
        p, d = self.link()
        page = web.open(d["open"], timeout=10).read().decode()
        self.assertIn("signed in", page)
        out = [json.loads(x) for x in p.stdout]
        self.assertEqual(out[-1], {"linked": True, "name": "Maverick"})

    def live(self):
        p = self.start(FORD, "live")

        def until(want, secs=15):
            end = time.monotonic() + secs
            while time.monotonic() < end:
                d = json.loads(p.stdout.readline())
                if want(d):
                    return d
            self.fail("never said it")
        return p, until

    def truck(self, **k):
        with open(self.log + ".new", "w") as f:
            json.dump(k, f)
        os.replace(self.log + ".new", self.log + ".truck")

    def key_file(self):
        return self.t + "/.config/alloy/ford.json"

    def poke(self, **q):
        web.open("http://127.0.0.1:%d/x" % self.far, urllib.parse.urlencode(q).encode()).read()

    def test_linking(self):
        p, d = self.link()
        u = urllib.parse.urlsplit(d["open"])
        q = dict(urllib.parse.parse_qsl(u.query))
        self.assertEqual(q["redirect_uri"], "http://localhost:%d/callback" % self.near)
        self.assertEqual(len(q["state"]), 16)           # (Ford takes no more)
        self.assertNotIn(ME["secret"], d["open"])
        # somebody else's answer isn't taken, and it only listens on this PC
        for bad in ("/callback?code=x&state=wrong", "/callback?code=x", "/", "/other?code=x&state=" + q["state"]):
            with self.assertRaises(urllib.error.HTTPError) as e:
                web.open("http://127.0.0.1:%d%s" % (self.near, bad))
            e.exception.close()
        with self.assertRaises(urllib.error.HTTPError) as e:
            web.open(urllib.request.Request("http://127.0.0.1:%d/callback?code=x&state=%s" % (self.near, q["state"]), headers={"Host": "evil.example"}))
        e.exception.close()
        web.open(d["open"]).read()
        out = [json.loads(x) for x in p.stdout]
        self.assertEqual(out[-1], {"linked": True, "name": "Maverick"})
        self.assertNotIn("3FTT", json.dumps(out))
        self.assertEqual(os.stat(self.key_file()).st_mode & 0o777, 0o600)
        self.assertNotIn("3FTT", open(self.key_file()).read())
        with self.assertRaises(OSError):                # the door is shut again
            socket.create_connection(("127.0.0.1", self.near), 0.3).close()

    def test_linking_goes_wrong(self):
        for q in ({}, {"id": "x", "secret": "y"}, {"id": 5, "secret": ME["secret"]}, {"id": "has a space here", "secret": ME["secret"]}, {"again": True}, [1]):
            self.assertIn("error", self.link(q)[1])
        p, d = self.link(dict(ME, secret="not-the-right-one"))
        web.open(d["open"]).read()
        self.assertIn("doesn't accept", [json.loads(x) for x in p.stdout][-1]["error"])
        p, d = self.link()
        st = dict(urllib.parse.parse_qsl(urllib.parse.urlsplit(d["open"]).query))["state"]
        web.open("http://127.0.0.1:%d/callback?%s" % (self.near, urllib.parse.urlencode({"error": "access_denied", "error_description": "<b>No", "state": st}))).read()
        self.assertEqual(json.loads(p.stdout.readline())["error"], "Ford said no: <b>No")
        p, d = self.link()
        self.assertIn("Another program", self.link()[1]["error"])
        self.assertIn("Nobody signed in", json.loads(p.stdout.readline())["error"])
        self.assertFalse(os.path.exists(self.key_file()))

    def test_the_truck(self):
        self.linked()
        p, until = self.live()
        d = until(lambda d: d["ok"])
        c = d["car"]
        self.assertEqual((c["name"], c["fuel"], c["range"], c["rangeUnit"], c["odometer"], c["locked"], c["doorsOpen"], c["windowsOpen"], c["running"], c["oil"], c["battery"], c["outside"]), ("Maverick", 68.4, 410, "km", 8214, True, False, False, False, 87.0, 82.0, -3))
        self.assertEqual([(t["name"], t["pressure"], t["low"]) for t in c["tires"]][:2], [("Front left", "240 kPa", False), ("Front right", "241 kPa", False)])
        for private in ("3FTT", "45.8", "64.2", "pretend-client", "access-", "refresh-"):
            self.assertNotIn(private, json.dumps(d))
            self.assertNotIn(private, open(self.t + "/.local/state/facet/car.json").read())
        W = lambda v, **k: dict({"value": v}, **k)
        self.truck(doorLockStatus=[W("LOCKED", vehicleDoor="FRONT_LEFT"), W("UNLOCKED", vehicleDoor="REAR_LEFT")], doorStatus=[W("CLOSED", vehicleDoor="FRONT_LEFT"), W("OPEN", vehicleDoor="TAILGATE")], ignitionStatus=W("ON"), displaySystemOfMeasure=W("IMPERIAL"),
                   tirePressureStatus=[W("LOW", vehicleWheel="REAR_LEFT")], tirePressure=[W(170, vehicleWheel="FRONT_LEFT", wheelPlacardFront=241)], windowStatus=[W({"doubleRange": {"lowerBound": 10, "upperBound": 20}})])
        c = until(lambda d: d["car"]["running"])["car"]
        self.assertEqual((c["locked"], c["doorsOpen"], c["opened"], c["windowsOpen"], c["range"], c["rangeUnit"], c["outside"]), (False, True, "The tailgate", True, 255, "mi", 26))
        self.assertEqual([(t["name"], t["pressure"], t["low"]) for t in c["tires"]], [("Front left", "25 psi", True), ("Rear left", "", True)])

    def test_what_isnt_there(self):
        """A truck that doesn't say something: it's left out, never made up."""
        self.linked()
        p, until = self.live()
        until(lambda d: d["ok"])
        self.truck(**{k: None for k in ("fuelLevel", "fuelRange", "oilLifeRemaining", "doorLockStatus", "doorStatus", "hoodStatus", "windowStatus", "tirePressure", "tirePressureStatus", "ignitionStatus", "batteryStateOfCharge", "outsideTemperature")})
        c = until(lambda d: d["car"]["fuel"] is None)["car"]
        self.assertEqual([c[k] for k in ("range", "charge", "oil", "locked", "doorsOpen", "windowsOpen", "running", "battery", "outside", "tires")], [None] * 9 + [[]])
        for odd in ({"fuelLevel": {"value": "68"}, "odometer": {"value": -4}, "tirePressure": "x", "doorLockStatus": [5, {"value": None}], "windowStatus": [{"value": 3}], "outsideTemperature": {"value": True}}, {"fuelLevel": [{"value": 1e400}], "hoodStatus": [], "tirePressure": [{"vehicleWheel": "FRONT_LEFT", "value": "NaN"}]}):
            self.truck(**odd)
            time.sleep(0.8)
            self.assertIsNone(p.poll())
        self.truck(_={"metrics": {}})
        d = until(lambda d: not d["ok"])
        self.assertIn("no news", d["error"])
        self.assertTrue(d["car"])                       # what it knew stays

    def test_keys(self):
        self.linked()
        p, until = self.live()
        until(lambda d: d["ok"])
        first = json.load(open(self.key_file()))["refresh"]
        self.poke(expire=1)                             # the short key ran out: a new one, by itself
        time.sleep(1.5)
        now = json.load(open(self.key_file()))
        self.assertNotEqual(first, now["refresh"])
        self.assertEqual((now["id"], now["secret"], now["name"]), (ME["id"], ME["secret"], "Maverick"))
        self.truck(_={"status": 503})
        d = until(lambda d: not d["ok"])
        self.assertEqual((d["signin"], d["linked"], d["car"]["name"]), (False, True, "Maverick"))
        self.truck()
        until(lambda d: d["ok"])
        self.poke(forget=1)                             # a year went by
        d = until(lambda d: d["signin"])
        self.assertEqual(d["error"], "Sign in to Ford again.")
        q, o = self.link({"again": True})               # without typing it all again
        web.open(o["open"]).read()
        self.assertEqual([json.loads(x) for x in q.stdout][-1]["linked"], True)
        until(lambda d: d["ok"])
        # unlinked: all of it is gone, and it stops by itself
        subprocess.run([sys.executable, FORD, "unlink"], env=self.env, check=True)
        self.assertFalse(until(lambda d: not d["linked"])["ok"])
        self.assertEqual(p.wait(10), 0)
        self.assertEqual([f for _, _, fs in os.walk(self.t) for f in fs if f in ("ford.json", "car.json", "car-told.json")], [])

    def test_it_waits_when_ford_says_so(self):
        self.linked()
        self.truck(_={"status": 429, "head": {"Retry_After": "90"}})
        p, until = self.live()
        self.assertIn("wait", until(lambda d: not d["ok"])["error"])
        n = open(self.log).read().count("GET telemetry")
        time.sleep(1.5)
        self.assertEqual(open(self.log).read().count("GET telemetry"), n)

    def test_it_says_it_once(self):
        spec = importlib.util.spec_from_file_location("ford", FORD)
        m = importlib.util.module_from_spec(spec)
        old = dict(os.environ)
        self.addCleanup(lambda: (os.environ.clear(), os.environ.update(old)))
        os.environ.clear()
        os.environ.update(self.env)
        spec.loader.exec_module(m)
        T = 1e9

        def car(**k):
            return dict({"name": "Maverick", "fuel": 68, "charge": None, "range": 410, "rangeUnit": "km", "locked": True, "running": False, "tires": [], "oil": 87, "at": T * 1000}, **k)
        n = m.Notices()
        n.look(car(), T)
        n.look(car(fuel=14, range=85), T)
        n.look(car(fuel=16), T)
        n = m.Notices()                                 # (also after a restart)
        n.look(car(fuel=13), T)
        n.look(car(fuel=90), T)
        n.look(car(tires=[{"at": "rearLeft", "name": "Rear left", "pressure": "198 kPa", "low": True}]), T)
        for s in (0, 300, 700, 900):
            n.look(car(locked=False), T + s)
        n.look(car(), T + 1000)
        n.look(car(locked=False, running=True), T + 1100)
        n.look(car(locked=False), T + 90000)            # (old news)
        n.look(car(fuel=9), T)
        self.assertEqual(open(self.t + "/notes").read().splitlines(), ["The Maverick needs gas|14% left, about 85 km", "A tire is low on the Maverick|Rear left, 198 kPa", "The Maverick is unlocked|Lock it with FordPass or your key", "The Maverick needs gas|9% left, about 410 km"])


class Wired(unittest.TestCase):
    def test_everywhere(self):
        self.assertTrue(os.access(FORD, os.X_OK))
        self.assertIn('active: Car.open; source: Qt.resolvedUrl("CarWindow.qml")', text("system_files/usr/share/vertex/quickshell/facet/shell.qml"))
        self.assertIn("ipc call car open", text("system_files/usr/share/applications/facet-car.desktop"))
        for t in ("Halo", "hicolor"):
            self.assertTrue(os.path.exists(os.path.join(ROOT, "system_files/usr/share/icons", t, "scalable/apps/facet-car.svg")))
        # only Ford's own address is ever opened, and the key only goes there
        self.assertIn('"https://api.vehicle.ford.com/") === 0', text("system_files/usr/share/vertex/quickshell/facet/Car.qml"))
        ford = text("system_files/usr/libexec/facet/ford.py")
        self.assertIn('http://localhost:%d/callback', ford)
        self.assertIn("http://localhost:8080/callback", text("system_files/usr/share/vertex/quickshell/facet/Car.qml"))
        self.assertNotIn('"vin"', ford)
        self.assertNotIn('"position"', ford)


if __name__ == "__main__":
    unittest.main()
