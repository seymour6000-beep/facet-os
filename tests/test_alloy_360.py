"""Alloy 3.6: lighter. The things that ran all the time, and the base that came with every update."""
import json
import os
import re
import subprocess
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
QML = "system_files/usr/share/vertex/quickshell/facet/"
OPEN = os.path.join(ROOT, "system_files/usr/bin/facet-open")


def text(p):
    with open(os.path.join(ROOT, p), encoding="utf-8") as f:
        return f.read()


class Light(unittest.TestCase):
    def look(self, procs):
        with tempfile.TemporaryDirectory() as t:
            for i, (comm, cmd) in enumerate(procs, 100):
                d = os.path.join(t, str(i))
                os.mkdir(d)
                with open(d + "/comm", "w") as f:
                    f.write(comm + "\n")
                with open(d + "/cmdline", "w") as f:
                    f.write("".join(a + "\0" for a in cmd))
            r = subprocess.run(["bash", OPEN, "--running"], env=dict(os.environ, FACET_PROC=t), capture_output=True, text=True, timeout=20)
            self.assertEqual(r.stderr, "")
            return {k for k, v in json.loads(r.stdout).items() if v}

    def test_running(self):
        self.assertEqual(self.look([]), set())
        self.assertEqual(self.look([("chrome", ["chrome"]), ("steam", ["steam"]), ("konsole", ["konsole"])]), {"browser", "steam", "terminal"})
        self.assertEqual(self.look([("qs", ["qs", "-p", "/usr/share/vertex/quickshell/facet-files/shell.qml"])]), {"files"})
        self.assertEqual(self.look([("quickshell", ["/usr/bin/quickshell", "-p", "/usr/share/vertex/quickshell/facet-store/shell.qml"])]), {"store"})
        # the desktop itself, and something that only has the name in it
        self.assertEqual(self.look([("qs", ["qs", "-p", "/usr/share/vertex/quickshell/facet/shell.qml"]), ("steamwebhelper", ["x"]), ("chrome_crashpad", ["x"])]), set())

    def test_one_program(self):
        part = text("system_files/usr/bin/facet-open").split("running_json() {")[1].split("\n}\n")[0]
        for w in ("pgrep", "$(", "`", " | "):
            self.assertNotIn(w, part)

    def test_nothing_every_few_seconds(self):
        """a timer that always runs and starts programs: not more than once a minute"""
        for f in sorted(os.listdir(os.path.join(ROOT, QML))):
            if not f.endswith(".qml"):
                continue
            for body in re.findall(r"Timer \{(.*?)\n    \}", text(QML + f), re.S):
                every = re.search(r"interval: (\d+)\s*$", body, re.M)
                if every and re.search(r"running: true\s*$", body, re.M) and re.search(r"repeat: true", body):
                    self.assertGreaterEqual(int(every.group(1)), 30000, f + body[:120])

    def test_base_is_kept(self):
        b = text(".github/workflows/build.yml")
        self.assertIn(':base-$key"', b)
        self.assertIn("date -u +%G-%V", b)                 # Fedora's fixes, every week


if __name__ == "__main__":
    unittest.main()
