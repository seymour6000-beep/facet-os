"""Alloy 3.3.1: the keyboard shows your truck: turn signals, engine speed, fuel, brakes. (What reaches the keyboard: tests/gear/hub_test.py.)"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path[:0] = [os.path.join(ROOT, "system_files/usr/libexec/facet"), os.path.join(ROOT, "tests")]
sys.dont_write_bytecode = True
import gear  # noqa: E402


class Board:
    board = None


ROAD = dict(power=1, running=1, rpm=1400, rpmMost=2400, fuel=55, speed=27000, limit=29000)


class Cab(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t)
        self.was, gear.TRUCK = gear.TRUCK, os.path.join(self.t, "truck.json")
        self.addCleanup(setattr, gear, "TRUCK", self.was)
        self.s = gear.Cab(Board())
        self.s.signals = True

    def see(self, clock, **k):
        with open(gear.TRUCK + ".new", "w") as f:
            json.dump(dict({"driving": True, "game": "ats"}, **k), f)
        os.replace(gear.TRUCK + ".new", gear.TRUCK)
        return self.s.keys(self.s.read(), clock)

    def ends(self, clock, **k):
        o = self.see(clock, **k)
        for e in gear.ENDS:
            self.assertEqual(len({o.get(x) for x in e}), 1)
        return tuple({None: 0, gear.DARK: 1, gear.AMBER: 2}[o.get(e[0])] for e in gear.ENDS)

    def test_in_step_with_the_lamps(self):
        self.assertEqual(self.ends(10), (0, 0))
        self.assertEqual(self.ends(11, left=1, leftLamp=1), (2, 0))
        self.assertEqual(self.ends(11.4, left=1, leftLamp=0), (1, 0))
        self.assertEqual(self.ends(11.8, left=0, leftLamp=0), (0, 0))
        self.assertEqual(self.ends(12, hazard=1, leftLamp=1, rightLamp=1), (2, 2))
        self.assertEqual(self.ends(12.4, hazard=1, leftLamp=0, rightLamp=0), (1, 1))
        # the switch is on, but the truck's power isn't: nothing flashes, so nothing stays dark
        self.assertEqual(self.ends(20, right=1, rightLamp=0), (0, 0))
        self.assertEqual(self.ends(30, driving=False, right=1, rightLamp=1), (0, 0))
        self.s.signals = False
        self.assertEqual(self.ends(31, right=1, rightLamp=1), (0, 0))

    def test_the_dashboard(self):
        self.s.cab = tuple(k for k, _ in gear.CAB if k != "start")
        o = self.see(1, **ROAD)
        row = [o[58 + i] for i in range(12)]
        self.assertEqual(row, [gear.GREEN] * 6 + [gear.DARK] * 6)
        self.assertEqual([o[30 + i] for i in range(10)], [gear.WHITE] * 6 + [gear.DARK] * 4)
        self.assertNotIn(44, o)                                     # the space bar is yours until you brake
        self.assertNotIn(4, o)
        self.assertEqual(self.see(2, **dict(ROAD, rpm=9999))[69], gear.RED)
        self.assertEqual(self.see(2, **dict(ROAD, running=0))[58], gear.DARK)
        self.assertEqual(self.see(3, brake=1, reverse=1, **ROAD)[44], gear.RED)
        self.assertEqual(self.see(3, reverse=1, **ROAD)[44], gear.WHITE)
        o = self.see(4, **dict(ROAD, highBeam=1, parked=1, fuelLow=1, fuel=8))
        self.assertEqual([o[k] for k in (70, 71, 72, 30, 31)], [gear.BLUE, gear.RED, gear.AMBER, gear.RED, gear.DARK])
        # the signals leave the gauges alone
        o = self.see(4, **dict(ROAD, leftLamp=1, rightLamp=1, parked=1, hazard=1))
        self.assertEqual([o[k] for k in (4, 93, 73, 58, 30, 71)], [gear.AMBER, gear.ICE, gear.AMBER, gear.GREEN, gear.WHITE, gear.RED])
        # the speed limit on the numpad, as on the sign
        def sign(**k):
            o = self.see(4, **dict(ROAD, **k))
            return {c: o[n] for c, n in gear.DIGITS.items() if o.get(n, gear.DARK) != gear.DARK}
        self.assertEqual(sign(), {"6": gear.WHITE, "5": gear.ICE})
        self.assertEqual(sign(limit=24587), {"5": gear.ICE})                        # 55
        self.assertEqual(sign(limit=31293), {"7": gear.WHITE, "0": gear.ICE})     # 70
        self.assertEqual(sign(limit=20117, speed=27000), {"4": gear.WHITE, "5": gear.ICE})
        self.assertEqual(sign(limit=22222, game="eut2", speed=0), {"8": gear.WHITE, "0": gear.ICE})     # 80 km/h
        self.assertNotEqual(sign(limit=27778, game="eut2"), sign(limit=30556, game="eut2"))        # 100 and 110
        self.assertNotIn(93, self.see(4, **dict(ROAD, limit=0)))
        self.assertEqual(self.see(4, **ROAD)[85], gear.DARK)
        # too fast: from 5 mph over, and until you're back at the limit
        self.assertNotIn(4, self.see(5, **dict(ROAD, speed=31000)))
        self.assertEqual(self.see(5, **dict(ROAD, speed=31500))[4], gear.RED)
        self.assertEqual(self.see(5, **dict(ROAD, speed=30000))[4], gear.RED)
        self.assertNotIn(4, self.see(5, **dict(ROAD, speed=29200)))
        self.assertNotIn(4, self.see(5, **dict(ROAD, speed=40000, limit=0)))
        # the power is off, it's paused, or nobody's there: all yours
        self.assertEqual(self.see(6, **dict(ROAD, power=0)), {})
        self.assertEqual(self.see(6, driving=False, **ROAD), {})
        self.assertEqual(self.s.keys(None, 7), {})

    def test_starting_up(self):
        self.s.cab = tuple(k for k, _ in gear.CAB)
        calm = dict(ROAD, rpm=650, speed=0, limit=0)
        # already running when we first see it: no show
        self.assertNotIn(4, self.see(1, **calm))
        self.assertEqual(self.see(2, **dict(calm, power=0, running=0)), {})
        # the key
        self.assertEqual(len(self.see(3, **dict(calm, running=0))), len(gear.ACROSS))
        o = self.s.keys(self.s.read(), 3.75)
        self.assertEqual([o[k] for k in (58, 69, 30, 39, 93, 44, 70, 71, 72)], [gear.GREEN, gear.RED, gear.WHITE, gear.WHITE, gear.ICE, gear.RED, gear.BLUE, gear.RED, gear.AMBER])
        o = self.s.keys(self.s.read(), 4.7)
        self.assertEqual([o[k] for k in (58, 93, 44, 70, 71, 72)], [gear.DARK] * 5 + [gear.AMBER])
        self.assertNotIn(4, self.s.keys(self.s.read(), 5))
        # the engine catches: the middle first, the ends last
        o = self.see(8, **calm)
        self.assertEqual((o[41], o[87]), (gear.DARK, gear.DARK))
        o = self.s.keys(self.s.read(), 8.45)
        self.assertNotIn(11, o)                                     # H is yours again
        self.assertEqual(o[87], gear.DARK)
        self.assertNotIn(4, self.s.keys(self.s.read(), 9))
        # both in one go: one after the other
        self.see(20, **dict(calm, power=0, running=0))
        self.see(21, **calm)
        self.assertEqual(self.s.keys(self.s.read(), 21.75)[69], gear.RED)
        self.assertEqual(self.s.keys(self.s.read(), 22.95)[87], gear.DARK)
        self.assertNotIn(4, self.s.keys(self.s.read(), 24))
        # the key taken out in the middle of it, or switched off in Settings
        self.see(30, **dict(calm, power=0, running=0))
        self.see(31, **calm)
        self.assertEqual(self.see(31.5, **dict(calm, power=0, running=0)), {})
        self.s.cab = ("fuel",)
        self.assertNotIn(4, self.see(32, **calm))
        # every colour it can send is a colour
        for i in range(200):
            for c in list(gear.key_on(i / 100).values()) + list(gear.catch(i / 200, {}).values()):
                self.assertRegex(c, "^[0-9a-f]{6}$")

    def test_the_seat_belt(self):
        """Flashing for 20 seconds from the key, then it's out."""
        off = dict(ROAD, power=0, running=0)
        for cab in (tuple(k for k, _ in gear.CAB), ("lamps",)):
            self.s.cab = cab
            at = lambda t: self.see(100 + t, **dict(ROAD, rightLamp=1)).get(gear.BELT_KEY)     # (the right signal goes around it)
            self.see(99, **off)
            self.assertEqual([at(t) for t in (0, .6, 1.1, 1.7, 2.2, 10.1, 10.6, 19.2, 19.7)], [gear.RED, gear.DARK, gear.RED, gear.DARK, gear.RED, gear.RED, gear.DARK, gear.RED, gear.DARK])
            self.assertNotIn(gear.BELT_KEY, self.see(120.1, **ROAD))
            self.see(121, **off)
            self.see(122, **ROAD)
            self.assertNotIn(gear.BELT_KEY, self.see(123, **off))           # the key is out again
        self.s.cab = ("fuel",)
        self.see(130, **off)
        self.assertNotIn(gear.BELT_KEY, self.see(131, **ROAD))

    def test_a_delivery(self):
        self.s.cab = ("done",)
        self.assertEqual(self.see(1, delivered=2), {})              # (one from before)
        self.assertEqual(len(self.see(2, driving=False, delivered=3)), len(gear.ACROSS))
        self.assertEqual(self.s.keys(None, 2.5)[44], gear.GREEN)
        self.assertEqual(self.s.keys(None, 4.5), {})
        self.assertEqual(self.see(9, delivered=0), {})              # the game was started again

    def test_every_key_is_on_the_board(self):
        self.assertTrue(all(0 < x < 1 for x in gear.ACROSS.values()))
        self.assertLess(gear.ACROSS[41], gear.ACROSS[44])
        self.assertLess(gear.ACROSS[44], gear.ACROSS[93])
        used = set(gear.ENDS[0]) | set(gear.ENDS[1]) | set(gear.LETTERS) | set(gear.BOTTOM) | set(range(58, 73)) | set(range(30, 40))
        self.assertEqual(used - set(gear.ACROSS), set())
        self.assertEqual(set(gear.PLACES) - set(gear.ACROSS) - {50}, set())

    def test_only_while_someone_drives(self):
        self.assertIsNone(self.s.read())
        self.see(1, left=1, leftLamp=1)
        os.utime(gear.TRUCK, (1, time.time() - 5))
        self.assertIsNone(self.s.read())
        os.unlink(gear.TRUCK)
        os.symlink("/etc/passwd", gear.TRUCK)
        self.assertIsNone(self.s.read())
        os.unlink(gear.TRUCK)
        self.s.cab = tuple(k for k, _ in gear.CAB)
        for bad in ("[1]", "{", "", '{"leftLamp": [1]}', "[" * 8000, '{"driving": true, "power": 1, "rpm": "x", "fuel": null, "speed": {}, "limit": 1}'):
            with open(gear.TRUCK, "w") as f:
                f.write(bad)
            self.s.keys(self.s.read(), 1)

    def test_the_switch(self):
        self.assertTrue(gear.clean({})["signals"])
        d = gear.clean({})
        self.assertEqual(gear.change(d, {"set": {"signals": False}}), "")
        self.assertFalse(gear.clean(d)["signals"])
        self.assertEqual(len(gear.clean({})["cab"]), 8)
        gear.change(d, {"set": {"cab": ["fuel", "nope", 3]}})
        self.assertEqual(gear.clean(d)["cab"], ["fuel"])

    @unittest.skipUnless(shutil.which("gcc"), "no compiler")
    def test_from_the_game(self):
        """The real add-on, loaded the way the game does it."""
        subprocess.run(["bash", os.path.join(ROOT, "build_files/alloy-truck/build.sh"), self.t + "/out"], check=True, capture_output=True)
        code = """
import json, sys
sys.path.insert(0, %r)
import fake_truck
g = fake_truck.Game(%r)
g.cruise()
def told(*names):
    d = json.load(open("/dev/shm/alloy-truck.json"))
    print(*(d.get(k, "-") for k in names))
blink = ("left", "leftLamp", "right", "rightLamp", "hazard", "speed")
for n, v in (("truck.lblinker", 1), ("truck.light.lblinker", 1), ("truck.light.lblinker", 0), ("truck.lblinker", 0), ("truck.hazard.warning", 1), ("truck.light.rblinker", 1)):
    g.lamp(n, v)        # (nothing waits: a lamp is told in the same frame)
    told(*blink)
g.tell(5, "truck", rpm_limit=2200.0, fuel_capacity=800.0)
g.measure("truck.fuel.amount", 440.0)
for n in ("truck.electric.enabled", "truck.engine.enabled", "truck.light.brake", "truck.light.reverse", "truck.light.beam.high", "truck.brake.parking", "truck.fuel.warning"):
    g.lamp(n, 1)
told("power", "running", "brake", "reverse", "highBeam", "parked", "fuelLow", "fuel", "rpmMost", "delivered")
g.delivered(revenue=5)
told("delivered")
g.quit()
""" % (os.path.join(ROOT, "tests"), self.t + "/out/alloy-logbook.so")
        r = subprocess.run([sys.executable, "-B", "-c", code], capture_output=True, text=True, env=dict(os.environ, HOME=self.t), timeout=60)
        self.addCleanup(lambda: os.path.exists("/dev/shm/alloy-truck.json") and os.unlink("/dev/shm/alloy-truck.json"))
        self.assertEqual(r.stdout.splitlines(), ["1 - - - - 27700", "1 1 - - - 27700", "1 0 - - - 27700", "0 0 - - - 27700", "0 0 - - 1 27700", "0 0 - 1 1 27700", "1 1 1 1 1 1 1 55 2200 0", "1"], r.stderr)


class Wired(unittest.TestCase):
    def test_everywhere(self):
        def text(*p):
            with open(os.path.join(ROOT, *p), encoding="utf-8") as f:
                return f.read()
        patch = text("build_files/vertex-gear/openlinkhub.patch")
        self.assertIn("+\td.writeColorBuffer(d.vertexPaint(data))", patch)
        self.assertIn('+\thandleFunc(r, "/api/vertex/keys"', patch)
        self.assertIn("set: { cab: ", text("system_files/usr/share/vertex/quickshell/facet/GearSection.qml"))
        self.assertIn("set: { signals: on }", text("system_files/usr/share/vertex/quickshell/facet/GearSection.qml"))


if __name__ == "__main__":
    unittest.main()
