#!/usr/bin/env python3
"""3.0 (Niri): the taskbar windows bridge turns Niri's events into the same
list KWin gave, and taskbar requests into the right `niri msg action` calls."""
import importlib.machinery
import importlib.util
import os
import re
import sys
import unittest

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "system_files", "usr", "libexec", "facet", "niri-windows.py")
loader = importlib.machinery.SourceFileLoader("niriwin", SRC)
spec = importlib.util.spec_from_loader("niriwin", loader)
nw = importlib.util.module_from_spec(spec)
loader.exec_module(nw)

# the windows service's own id check (windows.py)
KWIN_UUID = re.compile(r"^\{[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\}$")


def state():
    s = nw.State()
    s.apply({"WorkspacesChanged": {"workspaces": [
        {"id": 1, "idx": 1, "name": None, "is_focused": True, "is_active": True},
        {"id": 9, "idx": 2, "name": None, "is_focused": False, "is_active": False}]}})
    s.apply({"WindowsChanged": {"windows": [
        {"id": 3, "app_id": "google-chrome", "workspace_id": 1, "is_focused": True},
        {"id": 7, "app_id": "steam", "workspace_id": 9, "is_focused": False},
        {"id": 8, "app_id": "org.kde.dolphin; rm -rf /", "workspace_id": 1, "is_focused": False}]}})
    return s


class T(unittest.TestCase):
    def test_ids_round_trip_and_pass_service_check(self):
        for n in (0, 3, 42, 999999999999):
            u = nw.to_uuid(n)
            self.assertTrue(KWIN_UUID.match(u), u)
            self.assertEqual(nw.from_uuid(u), n)
        self.assertIsNone(nw.from_uuid("{12345678-1234-1234-1234-123456789012}"))
        self.assertIsNone(nw.from_uuid("3"))
        with self.assertRaises(ValueError):
            nw.to_uuid(-1)

    def test_list(self):
        lst = state().taskbar_list()
        self.assertEqual([w["app"] for w in lst], ["google-chrome", "steam", "org.kde.dolphin rm -rf "])
        self.assertEqual([w["min"] for w in lst], [False, True, False])
        self.assertEqual([w["active"] for w in lst], [True, False, False])
        self.assertEqual(set(lst[0]), {"id", "app", "cls", "min", "active"})

    def test_events(self):
        s = state()
        self.assertTrue(s.apply({"WindowClosed": {"id": 8}}))
        self.assertEqual(len(s.taskbar_list()), 2)
        s.apply({"WindowFocusChanged": {"id": 7}})
        self.assertEqual(s.focused, 7)
        s.apply({"WindowFocusChanged": {"id": None}})     # the taskbar took the keyboard
        self.assertEqual(s.focused, 7)
        s.apply({"WindowOpenedOrChanged": {"window": {"id": 11, "app_id": "x", "workspace_id": 1, "is_focused": True}}})
        self.assertEqual(s.focused, 11)
        self.assertFalse(s.apply({"Nonsense": {}}))
        self.assertFalse(s.apply("junk"))
        self.assertFalse(s.apply({"a": 1, "b": 2}))

    def test_activate_focused_minimises(self):
        s = state()
        a = nw.actions_for({"a": "activate", "ids": nw.to_uuid(3)}, s)
        self.assertEqual(a, [[nw.NIRI, "msg", "action", "move-window-to-workspace", "--window-id", "3",
                              "--focus", "false", nw.HIDDEN]])

    def test_activate_minimised_restores(self):
        s = state()
        a = nw.actions_for({"a": "activate", "ids": nw.to_uuid(7)}, s)
        self.assertEqual(a[0][-1], "1")
        self.assertEqual(a[1], [nw.NIRI, "msg", "action", "focus-window", "--id", "7"])

    def test_activate_background_focuses(self):
        a = nw.actions_for({"a": "activate", "ids": nw.to_uuid(8)}, state())
        self.assertEqual(a, [[nw.NIRI, "msg", "action", "focus-window", "--id", "8"]])

    def test_close_and_closeall(self):
        s = state()
        ids = ",".join(nw.to_uuid(i) for i in (3, 8))
        self.assertEqual(nw.actions_for({"a": "close", "ids": ids}, s),
                         [[nw.NIRI, "msg", "action", "close-window", "--id", "8"]])
        self.assertEqual(len(nw.actions_for({"a": "closeall", "ids": ids}, s)), 2)

    def test_unknown_and_foreign_ids_do_nothing(self):
        s = state()
        self.assertEqual(nw.actions_for({"a": "closeall", "ids": nw.to_uuid(555)}, s), [])
        self.assertEqual(nw.actions_for({"a": "closeall", "ids": "{12345678-1234-1234-1234-123456789012}"}, s), [])
        self.assertEqual(nw.actions_for({"a": "peek", "ids": nw.to_uuid(3)}, s), [])
        self.assertEqual(nw.actions_for({"a": "rm", "ids": nw.to_uuid(3)}, s), [])


if __name__ == "__main__":
    unittest.main(verbosity=1)
