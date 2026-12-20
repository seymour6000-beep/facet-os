#!/usr/bin/env python3
"""3.3.0: window snapping on Niri (vertex-snap)."""
import importlib.machinery
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "system_files", "usr", "bin", "vertex-snap")
ld = importlib.machinery.SourceFileLoader("vsnap", SRC)
vs = importlib.util.module_from_spec(importlib.util.spec_from_loader("vsnap", ld))
ld.exec_module(vs)

SCREEN = (3440.0, 1440.0)


class T(unittest.TestCase):
    def test_edges(self):
        self.assertEqual(vs.edge_for((-60, 200, 1200, 800), SCREEN), "left")
        self.assertEqual(vs.edge_for((2300, 200, 1200, 800), SCREEN), "right")
        self.assertEqual(vs.edge_for((800, -40, 1200, 800), SCREEN), "max")
        self.assertIsNone(vs.edge_for((10, 10, 1200, 800), SCREEN))          # near, not past
        self.assertIsNone(vs.edge_for((2230, 200, 1200, 800), SCREEN))
        self.assertIsNone(vs.edge_for((0, 0, 100, 100), (0, 0)))

    def test_plan_left_right(self):
        left = vs.plan("left", (500, 300, 1200, 800), SCREEN)
        self.assertEqual(left[0], ["action", "set-window-width", "50%"])
        self.assertEqual(left[1], ["action", "set-window-height", "100%"])
        self.assertEqual(left[2], ["action", "move-floating-window", "--x", "-500", "--y", "-300"])
        right = vs.plan("right", (500, 300, 1200, 800), SCREEN)
        self.assertEqual(right[2], ["action", "move-floating-window", "--x", "+1220", "--y", "-300"])
        self.assertEqual(vs.plan("max", (0, 0, 1, 1), SCREEN), [])

    def test_with_id(self):
        out = vs.with_id([["action", "set-window-width", "50%"]], 7)
        self.assertEqual(out, [["action", "set-window-width", "--id", "7", "50%"]])

    def test_snap_and_restore_with_fake_niri(self):
        tmp = tempfile.mkdtemp()
        log = os.path.join(tmp, "log")
        win = {"id": 7, "is_focused": True, "is_floating": True,
               "layout": {"tile_pos_in_workspace_view": [500, 300], "window_size": [1200, 800]}}
        fake = os.path.join(tmp, "niri")
        with open(fake, "w") as f:
            f.write("#!/bin/sh\necho \"$@\" >> %s\n" % log)
            f.write("case \"$*\" in\n")
            f.write("  *'--json windows'*) echo '%s' ;;\n" % json.dumps([win]))
            f.write("  *'--json focused-output'*) echo '{\"logical\": {\"width\": 3440, \"height\": 1440}}' ;;\n")
            f.write("esac\n")
        os.chmod(fake, 0o755)
        env = dict(os.environ, VERTEX_NIRI=fake, XDG_RUNTIME_DIR=tmp)
        subprocess.run([sys.executable, SRC, "left"], env=env, check=True)
        txt = open(log).read()
        self.assertIn("action set-window-width --id 7 50%", txt)
        self.assertIn("action move-floating-window --id 7 --x -500 --y -300", txt)
        saved = json.load(open(os.path.join(tmp, "facet", "snap.json")))
        self.assertEqual(saved["7"], [500.0, 300.0, 1200.0, 800.0])
        subprocess.run([sys.executable, SRC, "restore"], env=env, check=True)
        txt = open(log).read()
        self.assertIn("action set-window-width --id 7 1200", txt)
        self.assertIn("action set-window-height --id 7 800", txt)


if __name__ == "__main__":
    unittest.main(verbosity=1)
