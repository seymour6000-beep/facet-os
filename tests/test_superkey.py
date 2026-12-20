#!/usr/bin/env python3
"""3.3.0: the Windows key on its own opens Start (only a clean, quick tap)."""
import os
import sys
import types
import unittest

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "system_files", "usr", "libexec", "facet", "superkey.py")

# a stand-in for python-evdev (only the key codes are needed for the tap logic)
ec = types.SimpleNamespace(KEY_LEFTMETA=125, KEY_RIGHTMETA=126, KEY_SPACE=57, KEY_E=18, BTN_LEFT=272, EV_KEY=1)
fake = types.ModuleType("evdev")
fake.ecodes = ec
sys.modules["evdev"] = fake
ns = {"__name__": "superkey"}
exec(compile(open(SRC).read(), SRC, "exec"), ns)
Tap = ns["Tap"]


class T(unittest.TestCase):
    def test_clean_tap(self):
        t = Tap()
        self.assertFalse(t.feed(125, 1, 0.0))
        self.assertTrue(t.feed(125, 0, 0.2))

    def test_with_another_key(self):
        t = Tap()
        t.feed(125, 1, 0.0)
        t.feed(18, 1, 0.1)      # Super+E
        t.feed(18, 0, 0.15)
        self.assertFalse(t.feed(125, 0, 0.2))

    def test_with_mouse_button(self):
        t = Tap()
        t.feed(125, 1, 0.0)
        t.feed(272, 1, 0.1)     # Super+drag
        self.assertFalse(t.feed(125, 0, 0.3))

    def test_long_hold(self):
        t = Tap()
        t.feed(125, 1, 0.0)
        t.feed(125, 2, 0.5)     # key repeat
        self.assertFalse(t.feed(125, 0, 1.2))

    def test_right_super_and_stray_release(self):
        t = Tap()
        self.assertFalse(t.feed(126, 0, 0.0))     # release without press
        t.feed(126, 1, 1.0)
        self.assertTrue(t.feed(126, 0, 1.1))


if __name__ == "__main__":
    unittest.main(verbosity=1)
