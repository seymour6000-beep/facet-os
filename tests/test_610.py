#!/usr/bin/env python3
"""6.1.0: the equalizer. (The sound itself is measured in tests/eq_sound.py.)"""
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

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
EQ = os.path.join(ROOT, "system_files/usr/libexec/facet/eq.py")
QS = "system_files/usr/share/vertex/quickshell/facet/"
spec = importlib.util.spec_from_file_location("eq610", EQ)
eq = importlib.util.module_from_spec(spec)
spec.loader.exec_module(eq)


def read(p):
    return open(os.path.join(ROOT, p), encoding="utf-8").read()


class Sums(unittest.TestCase):
    def test_one_band_reaches_its_gain(self):
        for i in range(1, 9):
            g = [0.0] * 10
            g[i] = 6.0
            self.assertAlmostEqual(eq.response(g, eq.BANDS[i]), 6.0, delta=0.05)
        self.assertAlmostEqual(eq.response([6.0] + [0.0] * 9, 20), 5.1, delta=0.5)
        self.assertAlmostEqual(eq.response([0.0] * 9 + [-6.0], 20000), -5.2, delta=0.8)

    def test_no_preset_can_go_over(self):
        for _, name, g in eq.PRESETS:
            top = max(eq.response(g, f) for f in eq.POINTS) + eq.cut(g)
            self.assertLess(top, 0.01, name)
        self.assertEqual(eq.cut([-3.0] * 10), 0.0)


class Settings(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)
        os.makedirs(self.t + "/bin")
        self.sink("headset")
        with open(self.t + "/bin/pactl", "w") as f:
            f.write("#!/bin/bash\n[ \"$1\" = subscribe ] && { while :; do sleep 0.3; [ -e %s/ev ] && { rm %s/ev; echo \"Event 'change' on server\"; }; done; }\ncat %s/sink\n" % (self.t, self.t, self.t))
        with open(self.t + "/bin/pipewire", "w") as f:
            f.write("#!/bin/bash\necho start >> %s/did\nexec sleep 100\n" % self.t)
        with open(self.t + "/bin/pw-cli", "w") as f:
            f.write("#!/bin/bash\necho \"$*\" >> %s/did\n" % self.t)
        for n in ("pactl", "pipewire", "pw-cli"):
            os.chmod(self.t + "/bin/" + n, 0o755)
        self.env = {"HOME": self.t, "XDG_RUNTIME_DIR": self.t, "PATH": self.t + "/bin:" + os.environ["PATH"]}

    def sink(self, n):
        open(self.t + "/sink", "w").write(n + "\n")

    def run_(self, *a, stdin=""):
        return subprocess.run([sys.executable, "-B", EQ, *a], env=self.env, input=stdin, capture_output=True, text=True, timeout=20)

    def edit(self, *q):
        return [json.loads(l) for l in self.run_("edit", stdin="".join(json.dumps(x) + "\n" for x in q)).stdout.splitlines()]

    def test_each_device_has_its_own(self):
        self.run_("use", "bass")
        self.sink("speakers")
        self.assertEqual(self.run_("current").stdout.strip(), "off")
        self.run_("use", "night")
        self.sink("headset")
        self.assertEqual(self.run_("current").stdout.strip(), "bass")

    def test_dragging_carries_on_from_the_preset(self):
        r = self.edit({"use": "bass"}, {"band": 9, "gain": 3.14})[-1]
        self.assertEqual((r["use"], r["bands"]), ("custom", [6, 5, 4, 2, 0, 0, 0, 0, 0, 3.1]))
        self.assertEqual(self.edit({"band": 0, "gain": 99})[-1]["bands"][0], 12)

    def test_your_own_presets(self):
        r = self.edit({"band": 1, "gain": 5}, {"save": "  Truck   cab "})[-1]
        self.assertEqual((r["use"], r["own"][0]["name"]), ("own-1", "Truck cab"))
        r = self.edit({"band": 1, "gain": 2}, {"save": "truck cab"})[-1]
        self.assertEqual((len(r["own"]), r["own"][0]["bands"][1]), (1, 2))
        r = self.edit({"remove": "own-1"})[-1]
        self.assertEqual((r["own"], r["use"], r["bands"][1]), ([], "custom", 2), "still sounds the same")

    def test_off_and_back_keeps_your_own_bands(self):
        self.edit({"band": 1, "gain": 5})
        self.run_("use", "footsteps")
        self.run_("use", "custom")
        self.assertEqual(self.edit({})[-1]["bands"][1], 5)
        self.run_("use", "off")
        self.assertEqual(self.run_("current").stdout.strip(), "off")

    def test_nonsense_is_refused(self):
        for q in ({"band": 10, "gain": 1}, {"band": True, "gain": 1}, {"band": 1, "gain": "x"}, {"use": "../x"}, {"use": []}, {"save": "  "}):
            self.assertFalse(self.edit(q)[-1]["ok"], q)
        self.assertEqual(self.run_("use", "nope").returncode, 1)
        for bad in ('{"devices": 3, "presets": [7, {"id": "own-1"}]}', "junk", '{"devices": {"$(x)": {"on": true}, "a": {"on": 1, "use": [], "custom": [1]}}}'):
            open(self.t + "/x", "w").write(bad)
            os.makedirs(self.t + "/.config/facet", exist_ok=True)
            shutil.copy(self.t + "/x", self.t + "/.config/facet/equalizer.json")
            self.assertTrue(json.loads(self.run_("status").stdout)["ok"], bad)

    def test_no_sound_device(self):
        self.sink("auto_null")
        self.assertFalse(self.edit({"on": True})[-1]["ok"])

    def test_it_only_runs_while_on(self):
        p = subprocess.Popen([sys.executable, "-B", EQ, "run"], env=self.env)
        did = lambda: open(self.t + "/did").read().splitlines() if os.path.exists(self.t + "/did") else []

        def until(f):
            end = time.time() + 10
            while not f():
                self.assertLess(time.time(), end, did())
                time.sleep(0.05)
        try:
            until(lambda: os.path.exists(self.t + "/vertex/eq.sock"))
            time.sleep(0.3)
            self.assertEqual(did(), [])
            self.run_("use", "bass")
            until(lambda: did() == ["start"])
            self.run_("use", "music")
            until(lambda: len(did()) == 2 and "set-param vertex.equalizer Props" in did()[1])
            self.sink("speakers")                      # a device with it off: the filter goes away
            open(self.t + "/ev", "w").close()
            until(lambda: subprocess.run(["pgrep", "-P", str(p.pid), "-x", "sleep"], capture_output=True).returncode)
        finally:
            p.terminate()
            self.assertEqual(p.wait(5), 0)

    def test_backup_and_back(self):
        self.edit({"band": 1, "gain": 5}, {"save": "Mine"})
        t = self.run_("export").stdout
        self.run_("use", "off")
        self.assertEqual(self.run_("import", stdin=t).returncode, 0)
        self.assertEqual(self.run_("current").stdout.strip(), "own-1")


class Wiring(unittest.TestCase):
    def test_everywhere(self):
        self.assertIn('lib("eq.py"), "run"', read("build_files/vertex-core/src/engine.rs"))
        self.assertIn("eq.py run", read("system_files/usr/libexec/facet/core-fallback"))
        self.assertIn('indexOf("vertex.equalizer") !== 0', read(QS + "SoundSection.qml"), "it isn't listed as a device or an app")
        for f in ("EachGameSection.qml", "RulesSection.qml"):
            self.assertIn('sec.next("eq", [null, "off"].concat(Eq.choices', read(QS + f))
        b = read("system_files/usr/libexec/facet/backup.py")
        self.assertIn('s["equalizer"]', b)
        self.assertTrue(re.search(r'"equalizer", "eq\.py"', b))


if __name__ == "__main__":
    unittest.main()
