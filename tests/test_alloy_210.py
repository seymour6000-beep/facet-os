#!/usr/bin/env python3
"""Alloy 2.1: the equalizer's own page. (The sound itself is measured in tests/eq_sound.py.)"""
import importlib.util
import io
import json
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
EQ = os.path.join(ROOT, "system_files/usr/libexec/facet/eq.py")
QS = os.path.join(ROOT, "system_files/usr/share/vertex/quickshell/facet/")
spec = importlib.util.spec_from_file_location("eq210", EQ)
eq = importlib.util.module_from_spec(spec)
spec.loader.exec_module(eq)
GAINS = [6.7, 0.5, -3.0, -5.8, 1.6, -2.7, 3.0, 5.0, 1.0, 8.0]
PROFILE = "Preamp: -7.1 dB\n" + "".join("Filter %d: ON PK Fc %d Hz Gain %.1f dB Q 1.41\n" % (i + 1, f, g) for i, (f, g) in enumerate(zip(eq.BANDS, GAINS)))


def read(n):
    return open(QS + n, encoding="utf-8").read()


class Sums(unittest.TestCase):
    def test_the_sides_can_never_go_over(self):
        for bal in (-100, -30, 0, 60, 100):
            for w in (0, 50, 100, 150, 200):
                for feed in (False, True):
                    for s in eq.sides({"balance": bal, "width": w, "feed": feed}):
                        self.assertLessEqual(sum(s), 1.0001)
                        self.assertGreaterEqual(min(s), 0)          # (a mixer can't take less than 0)
        self.assertEqual(eq.sides(eq.PLAIN), [[1, 0, 0, 0], [1, 0, 0, 0]], "untouched, it changes nothing")
        self.assertEqual(eq.sides({"balance": 100, "width": 100, "feed": False})[0], [0, 0, 0, 0])

    def test_headphones_come_out_as_measured(self):
        b = eq.phones_bands(PROFILE)
        for f, _ in list(zip(eq.BANDS, GAINS))[1:9]:
            want = sum(eq.peak(g, c, f) for c, g in zip(eq.BANDS, GAINS))
            self.assertAlmostEqual(eq.response(b, f), want, delta=0.5)
        self.assertLessEqual(max(b[0], b[9]), 8)
        for bad in ("", PROFILE.replace("125", "126"), PROFILE.split("Filter 7")[0], "<html>"):
            self.assertIsNone(eq.phones_bands(bad))

    def test_comparing_is_never_louder(self):
        for _, _, g in eq.PRESETS:
            self.assertLessEqual(eq.as_loud(g), 0)

    def test_the_bars_show_the_right_band(self):
        for i in (3, 5, 7, 8):
            n = eq.levels([9000 * math.sin(2 * math.pi * eq.BANDS[i] * k / 48000) for k in range(eq.SIZE)])
            self.assertEqual(n.index(max(n)), i)
            self.assertGreater(n[i], 0.6)
        self.assertEqual(eq.levels([0] * eq.SIZE), [0] * 10)

    def test_old_settings_still_open(self):
        d = eq.clean({"presets": [], "devices": {"x": {"on": True, "use": "music"}}})["devices"]["x"]
        self.assertEqual((d["on"], d["use"], d["balance"], d["width"], d["feed"], d["phones"]), (True, "music", 0, 100, False, None))
        d = eq.clean({"devices": {"x": {"balance": 1e9, "width": "wide", "feed": 1, "phones": {"name": "a", "bands": [1]}}}})["devices"]["x"]
        self.assertEqual((d["balance"], d["width"], d["feed"], d["phones"]), (100, 100, False, None))


class Tool(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.t, True)
        os.makedirs(self.t + "/bin")
        with open(self.t + "/bin/pactl", "w") as f:
            f.write("#!/bin/bash\necho headset\n")
        os.chmod(self.t + "/bin/pactl", 0o755)
        self.env = {"HOME": self.t, "XDG_RUNTIME_DIR": self.t, "PATH": self.t + "/bin:" + os.environ["PATH"], "PYTHONDONTWRITEBYTECODE": "1", "VERTEX_AUTOEQ": "http://127.0.0.1:9/"}

    def run_(self, *a, **k):
        return json.loads(subprocess.run([sys.executable, EQ, *a], env=self.env, capture_output=True, text=True, timeout=30, **k).stdout.splitlines()[-1])

    def edit(self, *q):
        return self.run_("edit", input="".join(json.dumps(x) + "\n" for x in q))

    def test_tone_moves_its_bands_together(self):
        r = self.edit({"use": "bass"}, {"tone": "treble", "gain": 4})
        self.assertEqual((r["use"], r["tone"]["treble"], r["bands"][:7]), ("custom", 4.0, [6, 5, 4, 2, 0, 0, 0]))
        r = self.edit({"use": "bass"}, {"tone": "bass", "gain": 0})
        self.assertAlmostEqual(r["tone"]["bass"], 0, delta=0.1)
        self.assertEqual(max(self.edit({"tone": "bass", "gain": 99})["bands"]), 12)
        for bad in ({"tone": "x", "gain": 1}, {"tone": ["bass"], "gain": 1}, {"tone": "bass"}, {"balance": "left"}, {"width": True}):
            self.assertFalse(self.edit(bad)["ok"], bad)

    def test_space(self):
        r = self.edit({"balance": -20}, {"width": 150}, {"feed": True}, {"hold": True})
        self.assertEqual((r["on"], r["balance"], r["width"], r["feed"]), (True, -20, 150, True))

    def test_finding_headphones(self):
        w = self.t + "/web"
        for by, n in (("Rtings", "Corsair HS80"), ("oratory1990", "Corsair HS80"), ("Rtings", "Corsair HS80 MAX"), ("Rtings", "Sony WH-1000XM4")):
            os.makedirs("%s/%s/over-ear/%s" % (w, by, n))
            open("%s/%s/over-ear/%s/%s FixedBandEQ.txt" % (w, by, n, n), "w").write(PROFILE)
        line = "- [%s](./%s/over-ear/%s) by %s on Rig\n"
        entries = [("Corsair HS80", "Rtings"), ("Corsair HS80", "oratory1990"), ("Corsair HS80 MAX", "Rtings"), ("Sony WH-1000XM4", "Rtings"), ("Nowhere", "Rtings")] + [("Model %d" % i, "x") for i in range(120)]
        open(w + "/INDEX.md", "w").write("# Index\n" + "".join(line % (n, by, n.replace(" ", "%20"), by) for n, by in entries))
        s = ThreadingHTTPServer(("127.0.0.1", 0), partial(type("Q", (SimpleHTTPRequestHandler,), {"log_message": lambda *a: None}), directory=w))
        threading.Thread(target=s.serve_forever, daemon=True).start()
        self.addCleanup(s.server_close); self.addCleanup(s.shutdown)
        self.assertFalse(self.run_("phones", "find", "hs80")["ok"], "no internet: it says so")
        self.env["VERTEX_AUTOEQ"] = "http://127.0.0.1:%d/" % s.server_port
        got = self.run_("phones", "find", "corsair hs80")["found"]
        self.assertEqual([(p["name"], p["by"]) for p in got], [("Corsair HS80", "oratory1990"), ("Corsair HS80 MAX", "Rtings")])
        self.assertEqual(self.run_("phones", "find", "wh1000xm4 sony")["found"], [])
        self.assertEqual(len(self.run_("phones", "find", "1000xm4")["found"]), 1)
        self.edit({"use": "music"})
        r = self.run_("phones", "use", got[0]["id"])
        self.assertEqual((r["ok"], r["on"], r["use"], r["phones"]["name"], r["bands"]), (True, True, "music", "Corsair HS80", [4, 3, 1, 0, -1, -1, 0, 2, 3, 4]))
        self.assertFalse(self.run_("phones", "use", "../../etc/passwd")["ok"], "only one that's on the list")
        self.assertIn("no correction", self.run_("phones", "use", "Rtings/over-ear/Nowhere")["error"])
        self.assertIsNone(self.edit({"phones": False})["phones"])


class Page(unittest.TestCase):
    def test_its_own_page(self):
        s = read("SettingsWindow.qml")
        self.assertIn('Ui.settingsPage === "equalizer"', s)
        self.assertIn('id: "equalizer"', s)
        for f in ("Levers.qml", "ControlDeck.qml"):
            self.assertIn('Ui.openSettings("equalizer")', read(f))
        self.assertNotIn("EqualizerSection {", read("SoundSection.qml"))

    def test_it_only_listens_while_you_look(self):
        self.assertIn("running: eq.open && eq.ready", read("Eq.qml"))
        self.assertIn("vertex.equalizer.meter", open(EQ).read())      # (SoundSection leaves out everything called that)


if __name__ == "__main__":
    unittest.main()
