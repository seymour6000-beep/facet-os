#!/usr/bin/env python3
"""6.3.0: touch screens and tablets."""
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
TAB = os.path.join(ROOT, "system_files/usr/libexec/facet/tablet.py")
LETTERS = "%x" % ((1 << 30) | (1 << 44) | (1 << 57))


def text(p):
    with open(os.path.join(ROOT, p), encoding="utf-8") as f:
        return f.read()


class Tablet(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        for d in ("sys", "udev", "bin", "run", "lib", "real", "virtual"):
            os.mkdir(os.path.join(self.t, d))
        shutil.copy(TAB, self.t + "/lib/tablet.py")
        self.tool("lib/niri-config", 'echo config >> "$T/did"')
        self.tool("bin/niri", '''case "$*" in
"msg --json outputs") t=$(cat "$T/turn" 2>/dev/null || echo Normal); echo "{\\"eDP-1\\":{\\"logical\\":{\\"transform\\":\\"$t\\"}},\\"DP-1\\":{\\"logical\\":{\\"transform\\":\\"Normal\\"}}}" ;;
"msg output"*) echo "$3 $5" >> "$T/did"; case $5 in normal) echo Normal ;; *) echo "_$5" ;; esac > "$T/turn" ;; esac''')
        self.tool("bin/monitor-sensor", 'echo "    Waiting for iio-sensor-proxy to appear"; echo "=== Has accelerometer (orientation: normal, tilt: vertical)"; exec tail -n +1 -F "$T/way" 2>/dev/null')
        open(self.t + "/way", "w").close()
        self.env = dict(os.environ, T=self.t, HOME=self.t, XDG_CONFIG_HOME=self.t + "/c", XDG_RUNTIME_DIR=self.t + "/run", VERTEX_TABLET_SYS=self.t + "/sys", VERTEX_TABLET_UDEV=self.t + "/udev",
                        PATH=self.t + "/bin:" + os.environ["PATH"], PYTHONDONTWRITEBYTECODE="1")
        self.p = None

    def tearDown(self):
        if self.p:
            self.p.send_signal(signal.SIGTERM)
            self.assertEqual(self.p.wait(10), 0)
        shutil.rmtree(self.t)

    def tool(self, n, body):
        with open(os.path.join(self.t, n), "w") as f:
            f.write("#!/bin/bash\n" + body + "\n")
        os.chmod(os.path.join(self.t, n), 0o755)

    def plug(self, i, kind, key="0", sw="0", virtual=False):
        real = "%s/%s/i%d" % (self.t, "devices/virtual" if virtual else "devices/usb", i)
        os.makedirs(real + "/capabilities", exist_ok=True)
        e = self.t + "/sys/event%d" % i
        os.mkdir(e + ".new")
        for p, v in ((e + ".new/dev", "13:%d" % i), (real + "/capabilities/key", key), (real + "/capabilities/sw", sw), ("%s/udev/c13:%d" % (self.t, i), "E:ID_INPUT=1\nE:%s=1\n" % kind)):
            with open(p, "w") as f:
                f.write(v + "\n")
        os.symlink(real, e + ".new/device")
        os.rename(e + ".new", e)

    def unplug(self, i):
        shutil.rmtree(self.t + "/sys/event%d" % i)

    def run_(self, *a, **k):
        r = subprocess.run([sys.executable, self.t + "/lib/tablet.py", *a], env=self.env, capture_output=True, text=True, timeout=20, **k)
        return r.returncode, r.stdout

    def st(self):
        return json.loads(self.run_("status")[1])

    def start(self):
        self.p = subprocess.Popen([sys.executable, self.t + "/lib/tablet.py", "run"], env=self.env)
        self.soon(lambda: os.path.exists(self.t + "/run/vertex-tablet.json"))

    def soon(self, f, secs=9):
        end = time.monotonic() + secs
        while time.monotonic() < end:
            if f():
                return
            time.sleep(0.05)
        self.fail("%s\n%s" % (self.st(), self.did()))

    def did(self):
        try:
            with open(self.t + "/did") as f:
                return f.read().split("\n")[:-1]
        except OSError:
            return []

    def way(self, w):
        with open(self.t + "/way", "a") as f:
            f.write("    Accelerometer orientation changed: %s\n" % w)

    def test_a_desktop_stays_as_it_is(self):
        self.plug(0, "ID_INPUT_KEYBOARD", LETTERS)
        self.plug(1, "ID_INPUT_MOUSE")
        self.start()
        time.sleep(1)
        self.assertEqual(self.did(), [])
        s = self.st()
        self.assertFalse(s["touch"] or s["tablet"] or s["keys"] or s["swipe"])
        self.unplug(0)          # a PC without a keyboard isn't a tablet either
        time.sleep(6)
        self.assertEqual((self.st()["tablet"], self.did()), (False, []))

    def test_a_tablet(self):
        self.plug(0, "ID_INPUT_TOUCHSCREEN")
        self.plug(1, "ID_INPUT_KEY", "10000000000000 0")                 # power button
        self.plug(2, "ID_INPUT_KEYBOARD", LETTERS, virtual=True)         # one a program made
        self.plug(3, "ID_INPUT_KEYBOARD", LETTERS, sw="2")               # the cover
        self.start()
        self.soon(lambda: self.st()["touch"])
        self.assertFalse(self.st()["tablet"])
        self.unplug(3)
        self.soon(lambda: self.st()["tablet"] and self.st()["keys"] and self.st()["swipe"])
        self.soon(lambda: "config" in self.did())
        self.way("left-up")
        self.soon(lambda: "eDP-1 90" in self.did())
        self.way("undefined")
        time.sleep(0.5)
        self.assertEqual(self.st()["turned"], "90")
        self.way("bottom-up")
        self.soon(lambda: "eDP-1 180" in self.did())
        self.assertNotIn("DP-1 180", self.did())
        # the lock: it stays how it is
        self.run_("set", "rotate", "off")
        self.way("right-up")
        time.sleep(1)
        self.assertNotIn("eDP-1 270", self.did())
        self.run_("turn")
        self.soon(lambda: "eDP-1 270" in self.did())
        # the cover is back on: the right way up
        self.run_("set", "rotate", "on")
        self.plug(3, "ID_INPUT_KEYBOARD", LETTERS, sw="2")
        self.soon(lambda: not self.st()["tablet"] and self.did()[-1] == "eDP-1 normal" or "eDP-1 normal" in self.did())
        # folded behind
        self.run_("switch", "on")
        self.soon(lambda: self.st()["tablet"])
        self.run_("switch", "off")
        self.soon(lambda: not self.st()["tablet"])
        self.run_("set", "mode", "on")
        self.soon(lambda: self.st()["tablet"] and not self.st()["keys"])   # with a keyboard there, it doesn't pop up

    def test_settings(self):
        for bad in ("[]", "{", '{"mode": 5, "rotate": ["on"]}'):
            os.makedirs(self.t + "/c/facet", exist_ok=True)
            with open(self.t + "/c/facet/tablet.json", "w") as f:
                f.write(bad)
            self.assertEqual(json.loads(self.run_("export")[1]), {"mode": "auto", "rotate": "on", "keys": "auto", "swipe": "on"})
        self.assertEqual(self.run_("set", "mode", "x")[0], 2)
        self.run_("import", input='{"mode": "off", "evil": 1}')
        self.assertEqual(json.loads(self.run_("export")[1])["mode"], "off")


if __name__ == "__main__":
    unittest.main()
