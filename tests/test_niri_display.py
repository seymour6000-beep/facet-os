#!/usr/bin/env python3
"""3.0 (Niri): each screen at its largest size and highest refresh rate."""
import importlib.machinery
import importlib.util
import os
import sys
import unittest

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "system_files", "usr", "bin", "vertex-niri-display")
loader = importlib.machinery.SourceFileLoader("nd", SRC)
spec = importlib.util.spec_from_loader("nd", loader)
nd = importlib.util.module_from_spec(spec)
loader.exec_module(nd)

ULTRAWIDE = {"modes": [
    {"width": 3440, "height": 1440, "refresh_rate": 59973},
    {"width": 3440, "height": 1440, "refresh_rate": 164900},
    {"width": 3440, "height": 1440, "refresh_rate": 143923},
    {"width": 2560, "height": 1440, "refresh_rate": 165000},
    {"width": 1920, "height": 1080, "refresh_rate": 240000}]}


class T(unittest.TestCase):
    def test_greg_monitor(self):
        m = nd.best_mode(ULTRAWIDE["modes"])
        self.assertEqual(nd.mode_text(m), "3440x1440@164.900")

    def test_kdl(self):
        k = nd.kdl_for({"DP-1": ULTRAWIDE, "bad\"name": ULTRAWIDE, "HDMI-A-1": {"modes": []}})
        self.assertIn('output "DP-1"', k)
        self.assertIn('mode "3440x1440@164.900"', k)
        self.assertNotIn("bad", k)
        self.assertNotIn("HDMI", k)

    def test_nothing(self):
        self.assertIsNone(nd.best_mode([]))
        self.assertIsNone(nd.best_mode([{"width": 0}]))
        self.assertEqual(nd.kdl_for({}), "")


if __name__ == "__main__":
    unittest.main(verbosity=1)
