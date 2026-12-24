#!/usr/bin/env python3
"""1.7.1 taskbar windows service: only fixed actions and real window ids pass."""
import importlib.machinery
import importlib.util
import os
import sys
import unittest

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "system_files", "usr", "libexec", "facet", "windows.py")

try:
    import dbus  # noqa: F401
    from gi.repository import GLib  # noqa: F401
    HAVE = True
except Exception:  # the build machine may not have them; the image does
    HAVE = False
    import types
    for name in ("dbus", "dbus.mainloop", "dbus.mainloop.glib", "dbus.service", "gi", "gi.repository"):
        sys.modules.setdefault(name, types.ModuleType(name))
    sys.modules["dbus.service"].Object = object
    sys.modules["dbus.service"].method = lambda *a, **k: (lambda f: f)
    sys.modules["dbus"].service = sys.modules["dbus.service"]
    sys.modules["dbus"].mainloop = sys.modules["dbus.mainloop"]
    sys.modules["dbus.mainloop"].glib = sys.modules["dbus.mainloop.glib"]
    sys.modules["gi.repository"].GLib = types.SimpleNamespace(source_remove=lambda s: None,
                                                            timeout_add_seconds=lambda s, f: 1)

loader = importlib.machinery.SourceFileLoader("winsvc", SRC)
spec = importlib.util.spec_from_loader("winsvc", loader)
ws = importlib.util.module_from_spec(spec)
loader.exec_module(ws)

ID = "{0a1b2c3d-1111-2222-3333-444455556666}"
ID2 = "{0a1b2c3d-1111-2222-3333-444455556667}"


class Commands(unittest.TestCase):
    def test_fixed_actions_only(self):
        self.assertIsNone(ws.clean_command("kill", ID, 0, 0))
        self.assertIsNone(ws.clean_command("close;rm", ID, 0, 0))
        self.assertEqual(ws.clean_command("close", ID, 1, 2)["a"], "close")

    def test_ids_must_be_window_ids(self):
        self.assertIsNone(ws.clean_command("close", "not-a-window", 0, 0))
        self.assertIsNone(ws.clean_command("close", ID + ",$(reboot)", 0, 0))
        self.assertIsNone(ws.clean_command("closeall", "", 0, 0))
        self.assertEqual(ws.clean_command("closeall", ID + "," + ID2, 0, 0)["ids"], ID + "," + ID2)
        self.assertIsNone(ws.clean_command("closeall", ",".join([ID] * 40), 0, 0))
        self.assertIsNotNone(ws.clean_command("unpeek", "", 0, 0))

    def test_position_clamped(self):
        c = ws.clean_command("peek", ID, 10 ** 9, -10 ** 9)
        self.assertEqual((c["x"], c["y"]), (100000, -100000))


class List(unittest.TestCase):
    def test_only_known_keys(self):
        # 4.0: titles come through for the hover previews (control characters
        # dropped, cut to 160); unknown keys still don't. The file is private (0700 dir).
        out = ws.clean_list('[{"id":"%s","app":"org.kde.konsole","cls":"konsole","min":true,'
                            '"active":false,"title":"Inbox\\u0007 (3)","x":1,"desk":2,"here":false,'
                            '"g":[10,20,800,600],"z":3},{"id":"bad","app":"x"}]' % ID)
        self.assertEqual(out, [{"id": ID, "app": "org.kde.konsole", "cls": "konsole", "min": True, "active": False,
                                "title": "Inbox (3)", "desk": 2, "here": False, "g": [10, 20, 800, 600], "z": 3}])
        out = ws.clean_list('[{"id":"%s","title":"%s","desk":"9","g":[1,2,0,5]}]' % (ID, "x" * 500))
        self.assertEqual(len(out[0]["title"]), 160)
        self.assertEqual(out[0]["desk"], 0)
        self.assertNotIn("g", out[0])

    def test_desktops(self):
        out = ws.clean_desktops('[{"n":1,"active":true,"count":2},{"n":"2"},{"n":12},"x",{"n":2,"count":-1}]')
        self.assertEqual(out, [{"n": 1, "active": True, "count": 2}, {"n": 2, "active": False, "count": 0}])
        with self.assertRaises(ValueError):
            ws.clean_desktops('{"n":1}')

    def test_new_actions(self):
        self.assertIsNotNone(ws.clean_command("showdesktop", "", 0, 0))
        self.assertEqual(ws.clean_command("desk", "", 3, 0)["x"], 3)
        self.assertIsNotNone(ws.clean_command("movestep", "", -1, 0))
        self.assertIsNone(ws.clean_command("movedesk", "", 2, 0))       # needs a window
        self.assertIsNone(ws.clean_command("minimize", "", 0, 0))

    def test_odd_names_dropped(self):
        out = ws.clean_list('[{"id":"%s","app":"a/../../b","cls":"<x>"}]' % ID)
        self.assertEqual((out[0]["app"], out[0]["cls"]), ("", ""))

    def test_not_a_list(self):
        with self.assertRaises(ValueError):
            ws.clean_list('{"id":1}')


class Queue(unittest.TestCase):
    def test_newest_peek_wins_and_long_poll(self):
        s = ws.Service.__new__(ws.Service)
        s.queue, s.waiter, s.out = [], None, "/dev/null"
        ws.Service.Command(s, "peek", ID, 1, 1)
        ws.Service.Command(s, "peek", ID2, 2, 2)
        ws.Service.Command(s, "close", ID, 0, 0)
        self.assertEqual([c["a"] for c in s.queue], ["peek", "close"])
        got = []
        ws.Service.Next(s, got.append, None)
        self.assertIn(ID2, got[0])


if __name__ == "__main__":
    unittest.main()
