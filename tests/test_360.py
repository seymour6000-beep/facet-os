"""Vertex 3.6.0: file search in Start, accent on the sign-in screen, Storage,
screen recording, and night light."""
import json, os, subprocess, sys, tempfile, time, unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SF = os.path.join(ROOT, "system_files")
QML = os.path.join(SF, "usr/share/vertex/quickshell/facet")


def read(*p):
    with open(os.path.join(*p)) as f:
        return f.read()


class FindFiles(unittest.TestCase):
    def test_search(self):
        home = tempfile.mkdtemp()
        for p in ("Documents/Budget 2026.xlsx", "Documents/sub/old budget.txt", "Downloads/budget.pdf",
                  "Pictures/cat.png", "Documents/.hidden/budget-secret.txt", "Videos/steamapps/budget.bin"):
            full = os.path.join(home, p)
            os.makedirs(os.path.dirname(full), exist_ok=True)
            open(full, "w").close()
        os.utime(os.path.join(home, "Downloads/budget.pdf"), (time.time() - 100, time.time() - 100))
        env = dict(os.environ, HOME=home, PATH="/usr/bin:/bin")
        out = subprocess.run([sys.executable, os.path.join(SF, "usr/bin/facet-find-files"), "budget"], capture_output=True, text=True, env=env).stdout
        names = [r["name"] for r in json.loads(out)]
        self.assertEqual(set(names), {"Budget 2026.xlsx", "old budget.txt", "budget.pdf"})
        self.assertEqual(names[-1], "old budget.txt")          # starts-with first
        rows = json.loads(out)
        self.assertEqual(rows[0]["kind"] in ("document",), True)
        out = subprocess.run([sys.executable, os.path.join(SF, "usr/bin/facet-find-files"), "b"], capture_output=True, text=True, env=env).stdout
        self.assertEqual(json.loads(out), [])
        l = read(QML, "Launcher.qml")
        self.assertIn('"facet-find-files"', l)
        self.assertIn("win.home ? win.files : win.found", l)


class Accent(unittest.TestCase):
    def test_share(self):
        tmp = tempfile.mkdtemp()
        share = os.path.join(tmp, "share")
        os.makedirs(share)
        env = dict(os.environ, XDG_STATE_HOME=os.path.join(tmp, "state"), VERTEX_ACCENT_SHARE=share, PATH="/usr/bin:/bin",
                   HOME=tmp)
        src = read(SF, "usr/bin/facet-look").replace("source /usr/libexec/facet/common.sh", 'FACET_STATE="$XDG_STATE_HOME/facet"')
        script = os.path.join(tmp, "facet-look")
        open(script, "w").write(src)
        subprocess.run(["bash", script, "accent", "ember"], env=env, check=True, capture_output=True)
        me = subprocess.run(["id", "-un"], capture_output=True, text=True).stdout.strip()
        self.assertEqual(read(share, me).strip(), "ember")
        os.remove(os.path.join(share, me))
        subprocess.run(["bash", script, "share"], env=env, check=True)
        self.assertEqual(read(share, me).strip(), "ember")
        self.assertIn("1733", read(SF, "usr/lib/tmpfiles.d/vertex-accent.conf"))
        g = read(SF, "usr/share/vertex/greeter/greeter.qml")
        self.assertIn("Theme.accentOverride", g)
        self.assertIn("accentOrder.indexOf(n) >= 0", g)        # only real accent names
        self.assertIn("accentOverride || accentName", read(QML, "Theme.qml"))


class Storage(unittest.TestCase):
    def test_storage(self):
        home = tempfile.mkdtemp()
        tool = os.path.join(SF, "usr/bin/facet-system")
        os.makedirs(os.path.join(home, ".cache/mesa_shader_cache"))
        os.makedirs(os.path.join(home, ".cache/someapp"))
        os.makedirs(os.path.join(home, ".cache/thumbnails/large"))
        open(os.path.join(home, ".cache/mesa_shader_cache/x"), "w").write("x" * 10000)
        open(os.path.join(home, ".cache/someapp/y"), "w").write("y" * 10000)
        os.makedirs(os.path.join(home, "Downloads"))
        old = os.path.join(home, "Downloads/old.zip")
        new = os.path.join(home, "Downloads/new.zip")
        open(old, "w").write("z" * 10000)
        open(new, "w").write("z" * 10000)
        t = time.time() - 200 * 86400
        os.utime(old, (t, t))
        env = dict(os.environ, HOME=home, XDG_STATE_HOME=os.path.join(home, "s"), PATH="/usr/bin:/bin")
        d = json.loads(subprocess.run([sys.executable, tool, "storage"], capture_output=True, text=True, env=env).stdout)
        clean = {c["id"]: c for c in d["clean"]}
        self.assertGreater(clean["cache"]["bytes"], 0)
        self.assertGreater(clean["downloads"]["bytes"], 0)
        subprocess.run([sys.executable, tool, "storage", "clean", "cache"], env=env, check=True)
        self.assertTrue(os.path.exists(os.path.join(home, ".cache/mesa_shader_cache/x")))   # game shaders kept
        self.assertFalse(os.path.exists(os.path.join(home, ".cache/someapp")))
        subprocess.run([sys.executable, tool, "storage", "clean", "thumbnails"], env=env, check=True)
        self.assertFalse(os.path.exists(os.path.join(home, ".cache/thumbnails")))
        self.assertTrue(os.path.exists(new))
        self.assertIn('id: "storage"', read(QML, "SettingsWindow.qml"))


class Record(unittest.TestCase):
    def test_wired(self):
        r = read(SF, "usr/bin/facet-record")
        self.assertIn("-w portal", r)
        self.assertIn("--signal=SIGINT", r)
        subprocess.run(["bash", "-n", os.path.join(SF, "usr/bin/facet-record")], check=True)
        self.assertIn('"facet-record" "toggle"', read(SF, "usr/share/vertex/niri/config.kdl"))
        t = read(QML, "Taskbar.qml")
        self.assertIn("/facet/recording", t)
        self.assertIn('["facet-record", "stop"]', t)


class Night(unittest.TestCase):
    def args(self, mode=None, warm=None):
        tmp = tempfile.mkdtemp()
        os.makedirs(os.path.join(tmp, "facet"))
        if mode:
            open(os.path.join(tmp, "facet", "night-mode"), "w").write(mode + "\n")
        if warm:
            open(os.path.join(tmp, "facet", "night-warmth"), "w").write(warm + "\n")
        p = subprocess.run(["bash", os.path.join(SF, "usr/libexec/facet/nightlight"), "args"], capture_output=True, text=True,
                           env=dict(os.environ, XDG_STATE_HOME=tmp, FACET_WEATHER="false"))
        return p.stdout.split()

    def test_modes(self):
        self.assertEqual(self.args(), [])
        self.assertEqual(self.args("sunset"), ["-l", "45.8334", "-L", "-64.2130", "-t", "3500", "-T", "6500"])
        self.assertEqual(self.args("on", "2700"), ["-t", "2700", "-T", "2701"])
        self.assertEqual(self.args("junk", "9999"), [])

    def test_wired(self):
        self.assertIn("start /usr/libexec/facet/nightlight", read(SF, "usr/libexec/facet/niri-startup"))
        self.assertIn("wlsunset", read(ROOT, "build_files/build.sh"))
        self.assertIn("nightmode:sunset", read(SF, "usr/bin/facet-settings"))
        self.assertIn('win.set("nightmode"', read(QML, "SettingsWindow.qml"))


if __name__ == "__main__":
    unittest.main()
