"""Alloy 2.6: the engine is Alloy Core, and what Vertex Core kept comes along."""
import os, re, subprocess, sys, tempfile, unittest
sys.dont_write_bytecode = True
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MOVE = os.path.join(ROOT, "system_files/usr/libexec/facet/core-move")


class Move(unittest.TestCase):
    def setUp(self):
        self.d = tempfile.TemporaryDirectory(); self.h = self.d.name
        self.addCleanup(self.d.cleanup)
    def put(self, p, t):
        p = os.path.join(self.h, p); os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, "w") as f: f.write(t)
    def get(self, p):
        with open(os.path.join(self.h, p)) as f: return f.read()
    def go(self):
        env = {k: v for k, v in os.environ.items() if not k.startswith("XDG_")}
        r = subprocess.run(["bash", MOVE], env=dict(env, HOME=self.h), capture_output=True, text=True)
        self.assertEqual((r.returncode, r.stderr), (0, ""))
    def test_everything_moves_and_the_old_version_still_finds_it(self):
        self.put(".local/share/vertex/saves/270880/202612290101/0.tar.gz", "save")
        self.put(".local/state/vertex-core/undo/202612290101.x", "undo")
        self.put(".local/state/vertex-core/put-back.json", "[]")
        self.go(); self.go()                                         # twice is the same as once
        for old, new, f, t in ((".local/share/vertex/saves", ".local/share/alloy/saves", "270880/202612290101/0.tar.gz", "save"),
                               (".local/state/vertex-core", ".local/state/alloy-core", "undo/202612290101.x", "undo")):
            self.assertFalse(os.path.islink(os.path.join(self.h, new)))
            self.assertEqual(self.get(new + "/" + f), t)
            self.assertEqual(self.get(old + "/" + f), t)             # through the link
        self.put(".local/share/vertex/saves/270880/202612300101/0.tar.gz", "later")     # the old version, after going back
        self.go()
        self.assertEqual(self.get(".local/share/alloy/saves/270880/202612300101/0.tar.gz"), "later")
    def test_nothing_to_move(self):
        self.go(); self.assertEqual(os.listdir(self.h), [])
    def test_both_there_loses_nothing(self):
        self.put(".local/share/vertex/saves/1/a", "old"); self.put(".local/share/vertex/saves/1/b", "only old")
        self.put(".local/share/alloy/saves/1/a", "new")
        self.go()
        self.assertEqual([self.get(".local/share/alloy/saves/1/" + x) for x in "ab"], ["new", "only old"])
        self.assertEqual(self.get(".local/share/vertex/saves/1/a"), "old")


class Names(unittest.TestCase):
    def test_no_vertex_core_left(self):
        allowed = {"system_files/usr/libexec/facet/core-move", "Containerfile", "build_files/alloy-core/src/util.rs"}
        for base in ("system_files", "build_files/alloy-core/src", "Containerfile"):
            b = os.path.join(ROOT, base)
            for d, _, fs in ([(os.path.dirname(b), 0, [os.path.basename(b)])] if os.path.isfile(b) else os.walk(b)):
                for n in fs:
                    p = os.path.join(d, n)
                    if os.path.islink(p) or os.path.relpath(p, ROOT) in allowed: continue
                    with open(p, "rb") as f: t = f.read()
                    self.assertIsNone(re.search(rb"vertex-core|VERTEX_CORE|Vertex Core|vertex/core\.sock|vertex/saves", t), p)
    def test_moves_before_core_starts(self):
        with open(os.path.join(ROOT, "system_files/usr/lib/systemd/user/alloy-core.service")) as f: s = f.read()
        self.assertLess(s.index("core-move"), s.index("ExecStart=/usr/bin/alloy-core run"))
        with open(os.path.join(ROOT, "system_files/usr/libexec/facet/niri-startup")) as f: s = f.read()
        self.assertLess(s.index("core-move"), s.index("core-off"))


if __name__ == "__main__":
    unittest.main()
