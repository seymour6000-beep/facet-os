#!/usr/bin/env python3
"""Alloy offers Sunholm in Updates, and Sunholm offers Alloy: optional, and only when that one is online."""
import json, os, sys, unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_alloy_370 as e
from test_alloy_370 import A, B, LIB, Q, ROOT, text


def Base():
    return e.Engine("test_available_asks_only_when_old")


class Sister(unittest.TestCase):
    def setUp(self):
        self.b = b = Base(); b.setUp(); self.t = b.t
        self.other("0.0.1")

    def tearDown(self):
        self.b.tearDown()

    def other(self, version, err=""):
        """the server: this system is at 3.7.0 (nothing new); the sister has `version`, or isn't there"""
        self.b.server("3.7.0")
        self.b.put("sister", json.dumps({"Digest": "sha256:s", "Labels": {"org.opencontainers.image.version": version},
                                         "LayersData": [{"Digest": "sha256:" + A, "Size": 4 * 10 ** 9}, {"Digest": "sha256:" + B, "Size": 900 * 10 ** 6}]}))
        self.b.tool("skopeo", 'echo "$*" >> "$T/asked"; case "$*" in *sunholm-os*|*other*) %s ;; *) cat "$T/server" ;; esac' % ('echo "%s" >&2; exit 1' % err if err else 'cat "$T/sister"'))

    def test_offered(self):
        self.b.engine("look")
        self.assertEqual(self.b.fu("status")["other"], {"name": "Sunholm", "version": "0.0.1", "size": 900 * 10 ** 6})
        self.assertEqual(self.b.fu("status")["available"], "")         # not an ordinary update: no arrow, no pop-up
        self.assertFalse(self.b.fu("status")["popup"])

    def test_not_online(self):
        self.other("", "denied: requested access to the resource is denied")
        self.b.engine("look")
        self.assertEqual(self.b.fu("status")["other"], {})
        self.b.engine("watch")
        self.assertEqual(self.b.log(), [])

    def test_gone_again_and_no_internet(self):
        self.b.engine("look")
        self.other("", "dial tcp: lookup ghcr.io: no such host"); self.b.engine("look")
        self.assertEqual(self.b.fu("status")["other"]["name"], "Sunholm")       # only no internet: still there
        self.other("", "manifest unknown"); self.b.engine("look")
        self.assertEqual(self.b.fu("status")["other"], {})

    def test_seldom_asked(self):
        self.b.engine("watch"); self.b.engine("watch"); self.b.engine("watch")
        self.assertEqual(sum("sunholm-os" in l for l in self.b.log("asked")), 1)

    def test_switch(self):
        self.b.engine("look")
        r = json.loads(self.b.run_(LIB + "update", "other").stdout)
        self.assertTrue(r["ok"], r)
        self.assertIn("Sunholm is downloaded", r["message"])
        self.assertEqual(self.b.log()[-1], "switch --progress-fd 3 x.io/me/sunholm-os:stable")

    def test_switch_back(self):
        self.b.put("root/usr/share/facet/image-ref", "x.io/me/sunholm-os:stable\n")
        r = json.loads(self.b.run_(LIB + "update", "other").stdout)
        self.assertIn("Alloy is downloaded", r["message"])
        self.assertEqual(self.b.log()[-1], "switch --progress-fd 3 x.io/me/alloy-os:stable")

    def test_room(self):
        self.b.engine("look")
        r = self.b.run_(LIB + "update", "other", FACET_FAKE_FREE=str(10 ** 9))
        self.assertIn("enough free space", r.stdout); self.assertEqual(self.b.log(), [])

    def test_elsewhere(self):
        """a PC that gets its updates from another place isn't moved anywhere"""
        self.b.put("root/usr/share/facet/image-ref", "x.io/me/alloy-os:review\n")
        self.b.engine("look")
        self.assertEqual(self.b.fu("status")["other"], {})
        self.assertEqual(json.loads(self.b.run_(LIB + "update", "other").stdout)["ok"], False); self.assertEqual(self.b.log(), [])

    def test_screen(self):
        w = text(Q + "UpdatesWindow.qml")
        self.assertIn('Updates.act("other")', w); self.assertIn("Updates.other.name !== undefined", w)
        self.assertIn("/sunholm-os", text(ROOT + "/build_files/build.sh"))

    def test_sunholm_only_writes_its_own(self):
        """Sunholm's build and release can't put anything in Alloy's or Vertex's place, and its notes are its own"""
        for n in ("build", "release"):
            w = text(ROOT + "/.github/workflows/sunholm-%s.yml" % n)
            self.assertIn("branches: [sunholm]", w)
            self.assertIn("packages: write", w)
            for l in w.splitlines():
                if ("podman push" in l and "localhost" not in l) or ("skopeo copy" in l and "localhost" not in l):
                    self.assertTrue("sunholm-os" in l or "$n:" in l, l); self.assertNotIn("alloy-os", l); self.assertNotIn("facet-os", l)
        for n in ("build", "pcs"):          # a step that waits for one in another job never runs, and the job is green
            import yaml
            for name, j in yaml.safe_load(text(ROOT + "/.github/workflows/sunholm-%s.yml" % n))["jobs"].items():
                ids = [s.get("id") for s in j["steps"]]
                for s in j["steps"]:
                    for want in __import__("re").findall(r"steps\.(\w+)\.", str(s.get("if", "")) + s.get("run", "")):
                        self.assertIn(want, ids, name)
        self.assertIn("facet-os/sunholm/CHANGELOG.md", text(ROOT + "/system_files/usr/bin/facet-update"))


if __name__ == "__main__":
    unittest.main()
