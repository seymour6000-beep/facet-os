"""Alloy 3.3.1: the keyboard blinks with your truck's turn signals. (What reaches the keyboard: tests/gear/hub_test.py.)"""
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


class Signals(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t)
        self.was, gear.TRUCK = gear.TRUCK, os.path.join(self.t, "truck.json")
        self.addCleanup(setattr, gear, "TRUCK", self.was)
        self.s = gear.Signals(Board())

    def see(self, clock, **k):
        with open(gear.TRUCK + ".new", "w") as f:
            json.dump(dict({"driving": True}, **k), f)
        os.replace(gear.TRUCK + ".new", gear.TRUCK)
        return self.s.look(clock=clock)

    def test_in_step_with_the_lamps(self):
        self.assertEqual(self.see(10), (0, 0))
        self.assertEqual(self.see(11, left=1, leftLamp=1), (2, 0))
        self.assertEqual(self.see(11.4, left=1, leftLamp=0), (1, 0))
        self.assertEqual(self.see(11.8, left=0, leftLamp=0), (0, 0))
        self.assertEqual(self.see(12, hazard=1, leftLamp=1, rightLamp=1), (2, 2))
        self.assertEqual(self.see(12.4, hazard=1, leftLamp=0, rightLamp=0), (1, 1))
        # the switch is on, but the truck's power isn't: nothing flashes, so nothing stays dark
        self.assertEqual(self.see(20, right=1, rightLamp=0), (0, 0))
        self.assertEqual(self.see(30, driving=False, right=1, rightLamp=1), (0, 0))

    def test_only_while_someone_drives(self):
        self.assertIsNone(self.s.look())
        self.see(1, left=1, leftLamp=1)
        os.utime(gear.TRUCK, (1, time.time() - 5))
        self.assertIsNone(self.s.look())
        os.unlink(gear.TRUCK)
        os.symlink("/etc/passwd", gear.TRUCK)
        self.assertIsNone(self.s.look())
        os.unlink(gear.TRUCK)
        for bad in ("[1]", "{", "", "{\"leftLamp\": [1]}", "[" * 8000):
            with open(gear.TRUCK, "w") as f:
                f.write(bad)
            self.assertIn(self.s.look(), (None, (0, 0)))

    def test_the_switch(self):
        self.assertTrue(gear.clean({})["signals"])
        d = gear.clean({})
        self.assertEqual(gear.change(d, {"set": {"signals": False}}), "")
        self.assertFalse(gear.clean(d)["signals"])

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
for n, v in (("truck.lblinker", 1), ("truck.light.lblinker", 1), ("truck.light.lblinker", 0), ("truck.lblinker", 0), ("truck.hazard.warning", 1), ("truck.light.rblinker", 1)):
    g.lamp(n, v)        # (nothing waits: a lamp is told in the same frame)
    d = json.load(open("/dev/shm/alloy-truck.json"))
    print(*(d.get(k, "-") for k in ("left", "leftLamp", "right", "rightLamp", "hazard")), d["speed"])
g.quit()
""" % (os.path.join(ROOT, "tests"), self.t + "/out/alloy-logbook.so")
        r = subprocess.run([sys.executable, "-B", "-c", code], capture_output=True, text=True, env=dict(os.environ, HOME=self.t), timeout=60)
        self.addCleanup(lambda: os.path.exists("/dev/shm/alloy-truck.json") and os.unlink("/dev/shm/alloy-truck.json"))
        self.assertEqual(r.stdout.splitlines(), ["1 - - - - 27700", "1 1 - - - 27700", "1 0 - - - 27700", "0 0 - - - 27700", "0 0 - - 1 27700", "0 0 - 1 1 27700"], r.stderr)


class Wired(unittest.TestCase):
    def test_everywhere(self):
        def text(*p):
            with open(os.path.join(ROOT, *p), encoding="utf-8") as f:
                return f.read()
        patch = text("build_files/vertex-gear/openlinkhub.patch")
        self.assertIn("+\td.writeColorBuffer(d.vertexPaint(data))", patch)
        self.assertIn('+\thandleFunc(r, "/api/vertex/signal"', patch)
        self.assertIn("set: { signals: on }", text("system_files/usr/share/vertex/quickshell/facet/GearSection.qml"))


if __name__ == "__main__":
    unittest.main()
