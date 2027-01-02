#!/usr/bin/env python3
"""Switching between Vertex and Alloy, and back, with a pretend bootc and rpm-ostree."""
import json, os, subprocess, tempfile, unittest

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SF = os.path.join(HERE, "system_files")
ALLOY = os.path.exists(os.path.join(HERE, "tests/test_alloy.py"))
ME, OTHER, ACT = ("Alloy", "Vertex", "vertex") if ALLOY else ("Vertex", "Alloy", "alloy")
SAYS = "Sunholm" if ALLOY else ME          # what people read
REPO = {"Vertex": "x.io/me/facet-os", "Alloy": "x.io/me/alloy-os"}
MINE, THEIRS = ("1.0.0", "6.5.0") if ALLOY else ("6.4.0", "1.0.0")


class Switch(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.mkdtemp()
        self.bin = self.t + "/bin"; os.makedirs(self.bin); os.makedirs(self.t + "/home")
        self.root = self.t + "/root"
        self.system(self.root, REPO[ME], MINE)
        for d in ("/usr/etc/greetd", "/etc/greetd"):              # the system's own sign-in file, and the one in use
            os.makedirs(self.root + d)
            with open(self.root + d + "/config.toml", "w") as f:
                f.write("[terminal]\nvt = 1\n" + ("" if d.startswith("/usr") else "# changed here\n"))
        self.env = dict(os.environ, PATH=self.bin + ":" + os.environ["PATH"], HOME=self.t + "/home", XDG_STATE_HOME=self.t + "/state",
                        FACET_ROOT=self.root, FACET_PROGRESS_DIR=self.t + "/run", FACET_FAKE_RPMOSTREE=self.t + "/dep.json", LOG=self.t + "/log", LABEL="1.0.0",
                        FACET_LIVE_UPDATE=SF + "/usr/libexec/facet/live-update.py", FACET_FAKE_GAMING="0", FACET_FAKE_BUSY="0", FACET_RETRY_WAITS="0",
                        FACET_UPDATE_CMD=SF + "/usr/bin/facet-update", FACET_UPDATE_HELPER=SF + "/usr/libexec/facet/update")
        self.fake("pgrep", "exit 1"); self.fake("systemctl", '[ "$1" = is-enabled ]')
        self.fake("skopeo", '[ -n "$LABEL" ] && printf \'{"Labels":{"org.opencontainers.image.version":"%s"}}\' "$LABEL"')
        self.fake("bootc", 'case "$*" in *--help*) echo "--progress-fd"; exit 0 ;; esac; echo "bootc $*" >> "$LOG"; [ -z "${BOOTC_SAYS:-}" ] || { echo "$BOOTC_SAYS" >&2; exit 1; }')
        self.fake("rpm-ostree", 'echo "rpm-ostree $*" >> "$LOG"')
        self.deps(None)

    def fake(self, name, body):
        with open(self.bin + "/" + name, "w") as f:
            f.write("#!/bin/bash\n" + body + "\n")
        os.chmod(self.bin + "/" + name, 0o755)

    def system(self, root, repo, version):
        d = root + "/usr/share/facet"; os.makedirs(d, exist_ok=True)
        for n, v in (("image-ref", repo + ":stable"), ("version", version), ("live-files", "/usr/share/facet/version"), ("live-env", "recipe=r\nquickshell=q"), ("restart-after", "true"),
                     ("CHANGELOG.md", "## %s — today\n- notes of %s\n" % (version, repo))):
            with open(d + "/" + n, "w") as f:
                f.write(v + "\n")

    def deps(self, staged):
        l = [{"booted": True, "staged": False, "osname": "default", "checksum": "b", "serial": 0, "version": MINE}]
        if staged:
            self.system(self.root + "/sysroot/ostree/deploy/default/deploy/s.0", *staged)
            l.insert(0, {"staged": True, "osname": "default", "checksum": "s", "serial": 0, "version": staged[1]})
        with open(self.t + "/dep.json", "w") as f:
            json.dump({"deployments": l}, f)

    def run_(self, *a, **env):
        r = subprocess.run(a, capture_output=True, text=True, env=dict(self.env, **env), stdin=subprocess.DEVNULL)
        return r.stdout.strip()

    def fu(self, *a, **env):
        return json.loads(self.run_(SF + "/usr/bin/facet-update", *a, **env))

    def helper(self, *a, **env):
        return json.loads(self.run_(SF + "/usr/libexec/facet/update", *a, **env))

    def log(self):
        return open(self.t + "/log").read() if os.path.exists(self.t + "/log") else ""

    def test_download(self):
        r = self.helper(ACT)
        self.assertTrue(r["ok"], r)
        self.assertIn("Restart your PC to switch", r["message"])
        self.assertEqual(self.log().strip(), "bootc switch --progress-fd 3 %s:stable" % REPO[OTHER])

    def test_failed_download_changes_nothing(self):
        r = self.helper(ACT, BOOTC_SAYS="error: something odd")
        self.assertFalse(r["ok"]); self.assertIn("still on " + SAYS, r["message"])
        self.assertIn("free space", self.helper(ACT, BOOTC_SAYS="No space left on device")["message"])
        self.assertIn("internet", self.helper(ACT, BOOTC_SAYS="failed to connect")["message"])

    def test_an_unknown_address_is_refused(self):
        with open(self.root + "/usr/share/facet/image-ref", "w") as f:
            f.write("x.io/me/other:stable\n")
        self.assertFalse(self.helper(ACT)["ok"]); self.assertEqual(self.log(), "")

    def test_waits_for_the_restart(self):
        self.deps((REPO[OTHER], THEIRS))
        s = self.fu("status")
        self.assertEqual((s["staged"], s["moving"], s["popup"]), (THEIRS, OTHER, True))      # whichever number is bigger
        self.assertFalse(self.fu("restart-wanted")["want"])                                   # never by itself
        live = json.loads(self.run_(SF + "/usr/libexec/facet/live-update.py", "check"))
        self.assertFalse(live["live"]); self.assertFalse(live["restart"])
        subprocess.run([SF + "/usr/libexec/facet/update-watch"], env=self.env, capture_output=True)
        self.assertNotIn("upgrade", self.log())                                               # the 5-minute look leaves it alone
        self.assertIn("notes of " + REPO[OTHER], self.run_(SF + "/usr/bin/facet-update", "whatsnew", THEIRS))

    def test_stay(self):
        self.assertIn("staying on " + SAYS, self.helper("stay")["message"])
        self.assertEqual(self.log().strip(), "rpm-ostree cleanup --pending")

    def test_ordinary_updates_as_before(self):
        n = "1.0.1" if ALLOY else "6.5.1"
        self.deps((REPO[ME], n))
        s = self.fu("status")
        self.assertEqual((s["staged"], s["moving"], s["popup"]), (n, "", True))
        self.assertTrue(self.fu("restart-wanted")["want"])
        self.deps((REPO[ME], "0.9.0"))
        self.assertEqual(self.fu("status")["staged"], "")

    @unittest.skipIf(ALLOY, "Vertex only")
    def test_offer(self):
        self.assertEqual(self.fu("offer"), {"ok": True, "offer": True, "version": "1.0.0", "popup": True})
        for v in ("0.0.1", "0.9.9", "", "stable-45"):                # test builds and nonsense
            self.assertFalse(self.fu("offer", LABEL=v)["offer"], v)
            self.assertFalse(self.helper("alloy", LABEL=v)["ok"], v)
        self.assertEqual(self.log(), "")
        self.run_(SF + "/usr/bin/facet-update", "offer-later", "1.0.0")
        o = self.fu("offer"); self.assertTrue(o["offer"]); self.assertFalse(o["popup"])
        self.deps((REPO["Alloy"], "1.0.0"))
        self.assertFalse(self.fu("offer")["offer"])                  # already downloaded

    @unittest.skipIf(ALLOY, "Vertex only")
    def test_words(self):
        q = SF + "/usr/share/vertex/quickshell/facet/"
        for f in ("UpdatePopup.qml", "UpdatesWindow.qml"):
            self.assertIn('"Upgrade to Alloy " + Updates.offerVersion', open(q + f).read())

    def test_look_there_and_back(self):
        """Vertex's look is kept by Alloy, and is back after returning."""
        st = self.t + "/state/facet"; os.makedirs(st)
        look = {"theme": "plum", "corner-style": "gem", "taskbar-style": "dock", "icon-style": "crystal", "wallpaper": "prism", "accent": "rose"}
        if ALLOY:
            for k, v in look.items():
                open(st + "/" + k, "w").write(v + "\n")
        else:
            for k in look:
                open(st + "/" + k, "w").write("alloy\n")
            open(st + "/look-vertex", "w").write("".join("%s=%s\n" % i for i in look.items())); open(st + "/look-alloy", "w").close(); open(st + "/look-5", "w").close()
        src = open(SF + "/usr/bin/facet-look").read().replace("/usr/libexec/facet/common.sh", SF + "/usr/libexec/facet/common.sh")
        self.fake("facet-look", src.split("\n", 1)[1]); self.fake("kwriteconfig6", "true"); self.fake("busctl", "true"); self.fake("gsettings", 'echo "$*" >> "$LOG"')
        self.run_(self.bin + "/facet-look", "upgrade")
        if ALLOY:
            kept = dict(l.strip().split("=") for l in open(st + "/look-vertex"))
            self.assertEqual(kept, look)
            self.assertEqual(open(st + "/theme").read().strip(), "farsun")
        else:
            self.assertEqual({k: open(st + "/" + k).read().strip() for k in look}, look)
            self.assertFalse(os.path.exists(st + "/look-alloy")); self.assertFalse(os.path.exists(st + "/look-vertex"))
            self.assertIn("prefer-dark", self.log())


if __name__ == "__main__":
    unittest.main()
