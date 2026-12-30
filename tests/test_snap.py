"""Window snapping (3.3.0, all new in Alloy 2.4): vertex-snap against a stand-in for Niri."""
import importlib.machinery
import importlib.util
import json
import os
import re
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest

sys.dont_write_bytecode = True
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOOL = os.path.join(ROOT, "system_files/usr/bin/vertex-snap")
QS = os.path.join(ROOT, "system_files/usr/share/vertex/quickshell/facet/")
loader = importlib.machinery.SourceFileLoader("vsnap", TOOL)
V = importlib.util.module_from_spec(importlib.util.spec_from_loader("vsnap", loader))
loader.exec_module(V)


def read(p):
    with open(p, encoding="utf-8") as f:
        return f.read()


class Niri(threading.Thread):
    """Answers like Niri's socket and does what it's asked to the windows it has."""

    def __init__(self, path):
        super().__init__(daemon=True)
        self.path, self.did, self.listeners, self.lock = path, [], [], threading.Lock()
        self.windows = {i: {"id": i, "app_id": "app%d" % i, "title": "t", "workspace_id": 1, "is_focused": i == 1, "is_floating": True,
                            "layout": {"tile_pos_in_workspace_view": [500.0, 300.0], "window_size": [900, 600]}} for i in (1, 2, 3)}
        self.spaces = [{"id": 1, "idx": 1, "name": None, "output": "DP-2", "is_active": True, "is_focused": True},
                       {"id": 9, "idx": 2, "name": "vertex-hidden", "output": "DP-2", "is_active": False, "is_focused": False}]
        self.s = socket.socket(socket.AF_UNIX)
        self.s.bind(path)
        self.s.listen(16)

    def run(self):
        while True:
            c, _ = self.s.accept()
            threading.Thread(target=self.serve, args=(c,), daemon=True).start()

    def tell(self, ev):
        for c in self.listeners:
            c.sendall(json.dumps(ev).encode() + b"\n")

    def serve(self, c):
        q = json.loads(c.makefile().readline())
        if q == "EventStream":
            c.sendall(b'{"Ok": "Handled"}\n')
            self.listeners.append(c)
            self.tell({"WorkspacesChanged": {"workspaces": self.spaces}})
            self.tell({"WindowsChanged": {"windows": list(self.windows.values())}})
            return
        if isinstance(q, str):
            a = {"Windows": list(self.windows.values()), "Workspaces": self.spaces,
                 "Outputs": {"DP-2": {"name": "DP-2", "logical": {"x": 0, "y": 0, "width": 3440, "height": 1440}}}}[q]
            c.sendall(json.dumps({"Ok": {q: a}}).encode() + b"\n")
        else:
            with self.lock:
                self.act(*next(iter(q["Action"].items())))
            c.sendall(b'{"Ok": "Handled"}\n')
        c.close()

    def act(self, name, a):
        self.did.append((name, a))
        w = self.windows.get(a.get("id") or a.get("window_id"))
        if not w:
            return
        lay = w["layout"]
        if name == "SetWindowWidth":
            lay["window_size"] = [a["change"]["SetFixed"], lay["window_size"][1]]
        elif name == "SetWindowHeight":
            lay["window_size"] = [lay["window_size"][0], a["change"]["SetFixed"]]
        elif name == "MoveFloatingWindow":
            lay["tile_pos_in_workspace_view"] = [a["x"]["SetFixed"], a["y"]["SetFixed"]]
        elif name == "MaximizeWindowToEdges":
            w["is_floating"] = not w["is_floating"]
            self.tell({"WindowOpenedOrChanged": {"window": w}})
        elif name == "MoveWindowToFloating":
            w["is_floating"] = True
            self.tell({"WindowOpenedOrChanged": {"window": w}})
        elif name == "FocusWindow":
            for x in self.windows.values():
                x["is_focused"] = x is w
            self.tell({"WindowFocusChanged": {"id": w["id"]}})
        elif name == "MoveWindowToWorkspace":
            w["workspace_id"] = 9 if a["reference"].get("Name") == "vertex-hidden" else a["reference"].get("Id")
            self.tell({"WindowOpenedOrChanged": {"window": w}})
        self.tell({"WindowLayoutsChanged": {"changes": [[w["id"], lay]]}})

    def rect(self, i):
        lay = self.windows[i]["layout"]
        return [round(v) for v in lay["tile_pos_in_workspace_view"] + lay["window_size"]]


class Live(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory()
        d = self.t.name
        self.niri = Niri(d + "/niri.sock")
        self.niri.start()
        self.env = dict(os.environ, XDG_RUNTIME_DIR=d, XDG_STATE_HOME=d + "/state", NIRI_SOCKET=d + "/niri.sock")
        os.makedirs(d + "/state/facet")
        self.p = subprocess.Popen([sys.executable, TOOL, "watch"], env=self.env, stderr=subprocess.PIPE)
        self.until(lambda: self.niri.listeners)
        self.shell = socket.socket(socket.AF_UNIX)
        self.shell.connect(d + "/facet/snap.sock")
        self.shell.sendall(b'{"do": "shell"}\n{"do": "area", "output": "DP-2", "area": [0, 0, 3440, 1378]}\n')
        self.shell.settimeout(0.4)
        self.air = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
        time.sleep(0.15)

    def tearDown(self):
        self.p.terminate()
        err = self.p.communicate(timeout=5)[1]
        self.shell.close()
        self.air.close()
        self.t.cleanup()
        self.assertEqual(err, b"")

    def until(self, ok, long=4):
        end = time.time() + long
        while not ok():
            self.assertLess(time.time(), end, "took too long")
            time.sleep(0.02)

    def said(self):
        got = b""
        try:
            while True:
                more = self.shell.recv(65536)
                if not more:
                    break
                got += more
        except TimeoutError:
            pass
        return [json.loads(x) for x in got.splitlines()]

    def key(self, *a):
        self.assertEqual(subprocess.run([sys.executable, TOOL, *a], env=self.env, timeout=10).returncode, 0)

    def options(self, **o):
        with open(self.t.name + "/state/facet/snap-options", "w") as f:
            f.write("".join("%s=%s\n" % i for i in o.items()))

    def drag(self, wid, *points, drop=True):
        for i, (x, y) in enumerate(points):
            self.air.sendto(b"move\t%d\t%.1f\t%.1f\tDP-2" % (wid, x, y), self.t.name + "/facet/drag.sock")
        if drop:
            self.air.sendto(b"drop\t%d\t%.1f\t%.1f\tDP-2" % (wid, *points[-1]), self.t.name + "/facet/drag.sock")

    def at(self, wid, rect):
        try:
            self.until(lambda: self.niri.rect(wid) == rect)
        except AssertionError:
            self.fail("window %d is at %s, not %s" % (wid, self.niri.rect(wid), rect))

    def test_keys(self):
        self.options(assist="off")
        for k, want in (("left", [0, 0, 1720, 1378]), ("up", [0, 0, 1720, 689]), ("right", [1720, 0, 1720, 689]), ("down", [1720, 0, 1720, 1378]),
                        ("down", [1720, 689, 1720, 689]), ("down", [500, 300, 900, 600])):
            self.key(k)
            self.at(1, want)
        self.key("down")                                   # nothing left to undo: out of the way
        self.until(lambda: self.niri.windows[1]["workspace_id"] == 9)

    def test_full_and_back(self):
        self.key("up")
        self.until(lambda: self.niri.windows[1]["is_floating"] is False)
        self.key("down")
        self.at(1, [500, 300, 900, 600])
        self.assertTrue(self.niri.windows[1]["is_floating"])

    def test_dragging(self):
        self.drag(1, (900, 320), (300, 500), (4, 700), drop=False)
        said = self.said()
        self.assertEqual([m["t"] for m in said], ["drag", "drag"])                  # only when something changes
        self.assertEqual(said[-1]["ghost"], [0, 0, 1720, 1378])
        self.assertEqual(self.niri.did, [])                                        # nothing moves until you let go
        self.drag(1, (3, 700))
        self.at(1, [0, 0, 1720, 1378])
        beside = self.said()[-1]
        self.assertEqual((beside["t"], beside["places"][0]["rect"]), ("assist", [1720, 0, 1720, 1378]))
        # picked: it goes there, and there's nothing more to ask
        self.shell.sendall(json.dumps({"do": "put", "id": 2, "zone": beside["places"][0]["zone"]}).encode() + b"\n")
        self.at(2, [1720, 0, 1720, 1378])
        self.assertEqual([m for m in self.said() if m["t"] == "assist"], [])
        # dragged away: its own size, under the pointer
        self.niri.windows[1]["layout"]["tile_pos_in_workspace_view"] = [1000.0, 200.0]
        self.drag(1, (1300, 210), (1860, 210))
        self.until(lambda: self.niri.rect(1)[2:] == [900, 600])
        x = self.niri.rect(1)[0]
        self.assertTrue(x < 1860 < x + 900)

    def test_corners_and_the_top(self):
        self.options(assist="off")
        for p, want in (((2, 90), [0, 0, 1720, 689]), ((3437, 1400), [1720, 689, 1720, 689])):
            self.drag(1, (900, 320), p)
            self.at(1, want)
        self.drag(1, (900, 320), (300, 2))
        self.until(lambda: self.niri.windows[1]["is_floating"] is False)

    def test_layouts_at_the_top(self):
        self.options(assist="off")
        self.drag(1, (1720, 320), (1720, 30), drop=False)
        row = self.said()[-1]["row"]
        self.assertEqual(len(row["cards"]), 6)
        z = row["cards"][3]["zones"][1]                    # the wide one in the middle
        self.drag(1, (z[0] + z[2] / 2, z[1] + 30))
        self.at(1, [860, 0, 1720, 1378])
        self.said()
        # it doesn't come down for a window that only passes
        self.drag(1, (1720, 320), (1720, 200), (1500, 160), drop=False)
        self.assertTrue(all(m.get("row") is None for m in self.said()))

    def test_switches(self):
        self.options(edges="off", top="off", assist="off", gap="16")
        self.drag(1, (900, 320), (2, 700))
        self.drag(1, (1720, 30), (1720, 60))
        self.assertTrue(all(m.get("ghost") is None and m.get("row") is None for m in self.said()))
        self.assertEqual(self.niri.did, [])
        self.key("left")
        self.at(1, [16, 16, 1696, 1346])
        self.key("put", "0", "1", "2")
        self.at(2, [1728, 16, 1696, 1346])                 # as much between them as around them
        self.options(hover="off")
        self.key("hover")
        self.assertEqual([m for m in self.said() if m["t"] == "menu"], [])
        self.key("menu")
        self.assertEqual([m["id"] for m in self.said() if m["t"] == "menu"], [2])

    def test_neighbours_make_room(self):
        self.options(assist="off")
        self.key("put", "4", "0", "1")
        self.key("put", "4", "1", "2")
        self.key("put", "4", "2", "3")
        self.at(3, [1720, 689, 1720, 689])
        time.sleep(0.8)                                    # they've landed
        lay = self.niri.windows[1]["layout"]
        lay["window_size"] = [2000, 1378]
        self.niri.tell({"WindowLayoutsChanged": {"changes": [[1, lay]]}})
        self.at(2, [2000, 0, 1440, 689])
        self.at(3, [2000, 689, 1440, 689])
        time.sleep(0.8)
        lay = self.niri.windows[2]["layout"]
        lay["window_size"] = [1440, 400]
        self.niri.tell({"WindowLayoutsChanged": {"changes": [[2, lay]]}})
        self.at(3, [2000, 400, 1440, 978])
        self.at(1, [0, 0, 2000, 1378])

    def test_nonsense(self):
        for line in (b"rubbish", b"move\tx\ty\tz\tw", b"\xff\xfe"):
            self.air.sendto(line, self.t.name + "/facet/drag.sock")
        self.shell.sendall(b'nope\n[]\n3\n{"do": "put", "id": 1, "zone": [0, 0, 9, "a"]}\n{"do": "put", "id": 77, "layout": 0, "zone": 0}\n{"do": "put", "id": 1, "layout": 99, "zone": 0}\n')
        self.drag(77, (2, 700))
        time.sleep(0.3)
        self.assertEqual([d for d in self.niri.did if d[0] != "FocusWindow"], [])
        self.assertIsNone(self.p.poll())


class Alone(unittest.TestCase):
    def test_works_without_the_helper(self):
        with tempfile.TemporaryDirectory() as d:
            n = Niri(d + "/n")
            n.start()
            env = dict(os.environ, XDG_RUNTIME_DIR=d, XDG_STATE_HOME=d, NIRI_SOCKET=d + "/n")
            for k, want in (("left", [0, 0, 1720, 1378]), ("restore", [500, 300, 900, 600])):
                subprocess.run([sys.executable, TOOL, k], env=env, timeout=10, check=True)
                self.assertEqual(n.rect(1), want)

    def test_bad_words(self):
        for a in ([], ["sideways"], ["put", "a", "b"], ["put", "1"]):
            self.assertEqual(subprocess.run([sys.executable, TOOL, *a], capture_output=True).returncode, 2)


class Layouts(unittest.TestCase):
    def test_every_layout_covers_the_screen_once(self):
        for w, h in ((3440, 1440), (1920, 1080), (1366, 768), (1080, 1920), (5120, 1440)):
            for zones in V.layouts(w, h):
                self.assertAlmostEqual(sum(z[2] * z[3] for z in zones), 1, 6)
                for gap in (0, 8, 16):
                    rs = [V.rect_of(z, [0, 0, w, h - 62], gap) for z in zones]
                    for i, a in enumerate(rs):
                        self.assertTrue(a[0] >= 0 and a[1] >= 0 and a[0] + a[2] <= w and a[1] + a[3] <= h - 62)
                        for b in rs[i + 1:]:
                            self.assertTrue(a[0] + a[2] <= b[0] or b[0] + b[2] <= a[0] or a[1] + a[3] <= b[1] or b[1] + b[3] <= a[1])

    def test_the_row_fits(self):
        for w, h in ((3440, 1440), (1366, 768), (800, 1280)):
            r = V.strip_of([w, h])["rect"]
            self.assertTrue(r[0] >= 0 and r[0] + r[2] <= w, (w, h, r))


class Wired(unittest.TestCase):
    def test_choices_are_the_same_everywhere(self):
        look, page = read(os.path.join(ROOT, "system_files/usr/bin/facet-look")), read(QS + "SnapSection.qml")
        for k, vs in V.CHOICES.items():
            self.assertIn('sec.set("%s"' % k, page)
            for v in vs:
                self.assertIn("%s=%s" % (k, v), look)

    def test_niri_says_where(self):
        p = read(os.path.join(ROOT, "build_files/niri-snap.patch"))
        self.assertIn('join("facet/drag.sock")', p)
        self.assertIn("set_nonblocking(true)", p)           # Niri never waits for anyone
        self.assertIn("/src/niri-minimize.patch /src/niri-snap.patch", read(os.path.join(ROOT, "Containerfile")))

    def test_keys(self):
        k = read(os.path.join(ROOT, "system_files/usr/share/vertex/niri/config.kdl"))
        for key, what in (("Left", "left"), ("Right", "right"), ("Up", "up"), ("Down", "down"), ("Z", "menu")):
            self.assertRegex(k, r'Mod\+%s +(hotkey-overlay-title="[^"]+" )?\{ spawn "vertex-snap" "%s"; \}' % (key, what))

    def test_the_picture_never_takes_a_click_while_you_drag(self):
        s = read(QS + "SnapLayer.qml")
        air = s[s.index('"vertex-snap"'):s.index("id: ghost")]
        self.assertIn("mask: Region {}", air)
        self.assertIn("WlrKeyboardFocus.None", air)


if __name__ == "__main__":
    unittest.main()
