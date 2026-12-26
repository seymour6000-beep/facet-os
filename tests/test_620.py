#!/usr/bin/env python3
"""6.2.0: Corsair settings. (With the real OpenLinkHub and pretend devices: tests/gear/hub_test.py,
which runs while the image is built.)"""
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
GEAR = os.path.join(ROOT, "system_files/usr/libexec/facet/gear.py")
spec = importlib.util.spec_from_file_location("gear620", GEAR)
g = importlib.util.module_from_spec(spec)
spec.loader.exec_module(g)


def read(p):
    return open(os.path.join(ROOT, p), encoding="utf-8").read()


class Settings(unittest.TestCase):
    def test_damaged_files(self):
        base = g.clean({})
        self.assertFalse(base["use"])
        for bad in (None, [], 5, {"lights": 3}, {"lights": {"mouse": []}}, {"dpi": [1, 2]}, {"dpi": [True] * 5}, {"buttons": {"8": 1, "1": {"do": "none"}}}, {"keys": []},
                    {"macros": [1, {"id": "x"}]}, {"keys": {"999": {"do": "none"}, "30": {"do": "aim"}}}, {"buttons": {"8": {"do": "macro", "macro": ["a"]}}}, {"lights": {"mouse": {"effect": [], "color": {}}}}):
            self.assertEqual(g.clean(bad), base, bad)

    def test_the_left_button_stays(self):
        self.assertTrue(g.change(g.clean({}), {"button": "1", "act": {"do": "none"}}))

    def test_changes(self):
        d = g.clean({})
        self.assertEqual(g.change(d, {"macro": "new"}), "")
        self.assertEqual(g.change(d, {"macro": "m-1", "add": {"text": "é"}}) != "", True)
        self.assertEqual(g.change(d, {"macro": "m-1", "add": {"keys": [29, 46]}}), "")
        self.assertEqual(g.change(d, {"key": "88", "act": {"do": "macro", "macro": "m-1"}}), "")
        self.assertEqual(g.change(d, {"button": "8", "act": {"do": "macro", "macro": "m-1"}}), "")
        self.assertEqual(g.clean(d), d)
        g.change(d, {"macro": "m-1", "remove": True})
        self.assertEqual((d["keys"], d["buttons"], d["macros"]), ({}, {}, []))
        g.change(d, {"key": "58", "act": {"do": "keys", "keys": [58]}})      # itself: nothing to change
        self.assertEqual(d["keys"], {})
        self.assertTrue(g.change(d, {"key": "58", "act": {"do": "keys", "keys": [4000]}}))
        g.change(d, {"lights": {"color": "#123456"}})
        self.assertEqual(d["lights"]["keyboard"]["color"], "#123456")
        g.change(d, {"set": {"together": False}})
        g.change(d, {"who": "mouse", "lights": {"color": "#ffffff"}})
        self.assertEqual((d["lights"]["mouse"]["color"], d["lights"]["keyboard"]["color"]), ("#ffffff", "#123456"))

    def test_every_key_has_a_name(self):
        for c in g.PLACES.values():
            self.assertNotEqual(g.keyname(c), "?")

    def test_battery_warns_twice(self):
        t = tempfile.mkdtemp()
        with open(t + "/notify-send", "w") as f:
            f.write("#!/bin/sh\necho x >> %s/n\n" % t)
        os.chmod(t + "/notify-send", 0o755)
        old = os.environ["PATH"]
        os.environ["PATH"] = t + ":" + old
        try:
            b = g.Battery()
            for v in (50, 21, 20, 19, 15, 11, 10, 9, 8, None, 5):
                b.look({"battery": v, "awake": True, "wired": False})
            self.assertEqual(open(t + "/n").read(), "x\nx\n")
        finally:
            os.environ["PATH"] = old
            shutil.rmtree(t)


class Files(unittest.TestCase):
    def test_same_devices_everywhere(self):
        rules = {int(x, 16) for x in re.findall(r'idProduct\}=="(\w{4})"', read("system_files/usr/lib/udev/rules.d/70-vertex-corsair.rules"))}
        patch = read("build_files/vertex-gear/openlinkhub.patch")
        ours = {int(x, 16) for x in re.findall(r"0x(\w{4}): true", patch)}
        self.assertEqual(rules, set(g.KINDS))
        self.assertEqual(ours, set(g.KINDS))

    def test_never_on_the_network(self):
        patch = read("build_files/vertex-gear/openlinkhub.patch")
        self.assertIn('net.Listen("unix", socket)', patch)
        self.assertIn("if false && config.GetConfig().ListenPort > 0", patch)

    def test_use_and_get(self):
        t = tempfile.mkdtemp()
        env = dict(os.environ, HOME=t, XDG_RUNTIME_DIR=t, XDG_CONFIG_HOME=t + "/c", PYTHONDONTWRITEBYTECODE="1")
        def run(*a, i=None):
            r = subprocess.run([sys.executable, GEAR, *a], env=env, input=i, capture_output=True, text=True)
            return r.returncode, r.stdout.strip()
        try:
            self.assertEqual(run("get", "dpi"), (0, "mine"))
            for a in (("lights", "#ff0000"), ("lights", "rainbow"), ("dpi", "800"), ("lights", "mine")):
                self.assertEqual(run("use", *a)[0], 0)
                self.assertEqual(run("get", a[0]), (0, a[1]))
            for a in (("lights", "--x"), ("dpi", "5"), ("dpi", "x"), ("lights", "nope")):
                self.assertEqual(run("use", *a)[0], 1)
            run("import", i=json.dumps({"use": True, "dpi": [100, 200, 300, 400, 500]}))
            self.assertEqual(json.loads(run("export")[1])["dpi"], [100, 200, 300, 400, 500])
        finally:
            shutil.rmtree(t)

    def test_version(self):
        self.assertIn("## " + read("VERSION").strip() + " ", read("CHANGELOG.md"))


if __name__ == "__main__":
    unittest.main()
