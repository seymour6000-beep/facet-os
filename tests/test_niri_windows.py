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
        self.assertEqual(set(lst[0]), {"id", "app", "cls", "min", "active", "title", "desk", "here"})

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


def state4():
    """4.0: a "vertex-hidden" workspace (minimised windows) and two desktops."""
    s = nw.State()
    s.apply({"WorkspacesChanged": {"workspaces": [
        {"id": 5, "idx": 1, "name": "vertex-hidden", "output": "DP-1", "is_focused": False, "is_active": False},
        {"id": 1, "idx": 2, "name": None, "output": "DP-1", "is_focused": True, "is_active": True},
        {"id": 2, "idx": 3, "name": None, "output": "DP-1", "is_focused": False, "is_active": False},
        {"id": 3, "idx": 4, "name": None, "output": "DP-1", "is_focused": False, "is_active": False}]}})
    s.apply({"WindowsChanged": {"windows": [
        {"id": 3, "app_id": "google-chrome", "title": "YouTube\x07 - Chrome", "workspace_id": 1, "is_focused": True,
         "layout": {"tile_pos_in_workspace_view": [100.4, 50], "window_offset_in_tile": [0, 0], "window_size": [1200, 800]}},
        {"id": 7, "app_id": "steam", "title": "Steam", "workspace_id": 5, "is_focused": False},
        {"id": 8, "app_id": "org.kde.dolphin", "title": "Home", "workspace_id": 1, "is_focused": False},
        {"id": 9, "app_id": "org.gnome.Ptyxis", "title": "greg@vertex", "workspace_id": 2, "is_focused": False}]}})
    return s


class V4(unittest.TestCase):
    def test_minimised_means_on_hidden_workspace(self):
        s = state4()
        lst = {w["app"]: w for w in s.taskbar_list()}
        self.assertTrue(lst["steam"]["min"])
        self.assertFalse(lst["org.gnome.Ptyxis"]["min"])       # on desktop 2: not minimised
        self.assertEqual(lst["org.gnome.Ptyxis"]["desk"], 2)
        self.assertFalse(lst["org.gnome.Ptyxis"]["here"])
        self.assertEqual(lst["google-chrome"]["desk"], 1)
        self.assertEqual(lst["steam"]["desk"], 0)
        self.assertEqual(lst["google-chrome"]["title"], "YouTube - Chrome")   # control characters dropped
        self.assertEqual(lst["google-chrome"]["g"], [100, 50, 1200, 800])
        self.assertNotIn("g", lst["org.gnome.Ptyxis"])

    def test_minimise_and_restore_use_the_hidden_workspace(self):
        s = state4()
        self.assertEqual(nw.actions_for({"a": "activate", "ids": nw.to_uuid(3)}, s),
                         [nw._move(3, "vertex-hidden")])
        a = nw.actions_for({"a": "activate", "ids": nw.to_uuid(7)}, s)
        self.assertEqual(a[0], nw._move(7, "2"))                        # back to the desktop you're on
        self.assertEqual(a[1][-2:], ["--id", "7"])
        self.assertEqual(nw.actions_for({"a": "minimize", "ids": nw.to_uuid(8)}, s), [nw._move(8, "vertex-hidden")])

    def test_window_on_other_desktop_takes_you_there(self):
        a = nw.actions_for({"a": "activate", "ids": nw.to_uuid(9)}, state4())
        self.assertEqual(a, [[nw.NIRI, "msg", "action", "focus-workspace", "3"],
                             [nw.NIRI, "msg", "action", "focus-window", "--id", "9"]])

    def test_show_desktop_toggles(self):
        s = state4()
        a = nw.actions_for({"a": "showdesktop", "ids": ""}, s)
        self.assertEqual(a, [nw._move(8, "vertex-hidden"), nw._move(3, "vertex-hidden")])  # focused one last
        for wid in (3, 8):
            s.apply({"WindowOpenedOrChanged": {"window": dict(s.windows[wid], workspace_id=5)}})
        a = nw.actions_for({"a": "showdesktop", "ids": ""}, s)
        self.assertEqual(a[:2], [nw._move(8, "2"), nw._move(3, "2")])
        self.assertEqual(a[2], [nw.NIRI, "msg", "action", "focus-window", "--id", "3"])
        self.assertNotIn(nw._move(7, "2"), a)                          # Steam was minimised before: stays
        self.assertEqual(s.desk_hidden, [])

    def test_desktops(self):
        s = state4()
        self.assertEqual(s.desktop_list(), [{"n": 1, "active": True, "count": 2}, {"n": 2, "active": False, "count": 1}])
        self.assertEqual(nw.actions_for({"a": "desk", "x": 2}, s), [[nw.NIRI, "msg", "action", "focus-workspace", "3"]])
        # one past the end: the empty workspace Niri keeps (a new desktop)
        self.assertEqual(nw.actions_for({"a": "desk", "x": 3}, s), [[nw.NIRI, "msg", "action", "focus-workspace", "4"]])
        self.assertEqual(nw.actions_for({"a": "desk", "x": 7}, s), [])
        self.assertEqual(nw.actions_for({"a": "deskstep", "x": 1}, s), [[nw.NIRI, "msg", "action", "focus-workspace", "3"]])
        self.assertEqual(nw.actions_for({"a": "deskstep", "x": -1}, s), [])     # no desktop before the first
        self.assertEqual(nw.actions_for({"a": "deskstep", "x": "junk"}, s), [])
        # Super+Ctrl+Shift+Right: the focused window moves and you go with it
        self.assertEqual(nw.actions_for({"a": "movestep", "x": 1}, s), [nw._move(3, "3", focus=True)])
        s.windows[3]["workspace_id"] = s.hidden_id()      # minimised since: the keys leave it where it is
        self.assertEqual(nw.actions_for({"a": "movestep", "x": 1}, s), [])
        self.assertEqual(nw.actions_for({"a": "movedesk", "ids": nw.to_uuid(8), "x": 3}, s), [nw._move(8, "4")])

    def test_one_bad_event_or_request_never_stops_the_bridge(self):
        b = object.__new__(nw.Bridge)
        b.state, b.buf, b.iface, asked = state4(), b"", None, []
        b.ask = lambda: asked.append(1)
        b.bounce = lambda: None
        r, w = os.pipe()
        os.write(w, b'{"WindowsChanged": {"windows": 5}}\nnot json\n{"WindowClosed": {"id": 3}}\n')
        self.assertTrue(b.on_events(r, None))           # True keeps listening
        self.assertNotIn(3, b.state.windows)
        os.close(r)
        os.close(w)
        b.run_actions = lambda _a: 1 / 0
        b.on_request('{"a": "showdesktop", "ids": ""}')
        self.assertEqual(asked, [1])

    def test_never_stay_on_hidden_workspace(self):
        s = state4()
        self.assertEqual(nw.bounce_for(s), [])
        s.apply({"WorkspaceActivated": {"id": 5, "focused": True}})
        self.assertEqual(nw.bounce_for(s), [[nw.NIRI, "msg", "action", "focus-workspace", "2"]])
        s.apply({"WindowFocusChanged": {"id": 7}})                       # picked a minimised window there
        self.assertEqual(nw.bounce_for(s), [nw._move(7, "2", focus=True)])
        # while there, the taskbar still counts your desktop as the one you're on
        self.assertEqual(s.desktop_id(), 1)

    def test_old_config_falls_back(self):
        s = state()
        self.assertIsNone(s.hidden_id())
        self.assertEqual(s.hide_ref(), nw.HIDDEN)
        self.assertEqual(nw.bounce_for(s), [])

    def test_config_and_patch_agree_on_the_name(self):
        root = os.path.join(HERE, "..")
        cfg = open(os.path.join(root, "system_files/usr/share/vertex/niri/config.kdl")).read()
        patch = open(os.path.join(root, "build_files/niri-minimize.patch")).read()
        self.assertIn('\nworkspace "%s"\n' % nw.HIDDEN_NAME, cfg)
        self.assertIn('"%s"' % nw.HIDDEN_NAME, patch)
        self.assertIn('spawn "facet-windows" "showdesktop" "-"', cfg)
        self.assertIn('Mod+Ctrl+Left', cfg)
        self.assertNotIn("hot-corners {\n        on", cfg)
        start = open(os.path.join(root, "system_files/usr/libexec/facet/niri-startup")).read()
        self.assertLess(start.index("focus-workspace 2"), start.index("start vertex-core.service"))


if __name__ == "__main__":
    unittest.main(verbosity=1)
