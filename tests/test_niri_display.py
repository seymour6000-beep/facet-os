#!/usr/bin/env python3
"""3.0 (Niri): each screen at its largest size and highest refresh rate."""
import importlib.machinery
import importlib.util
import os
import sys
import unittest

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "system_files", "usr", "bin", "vertex-niri-display")
loader = importlib.machinery.SourceFileLoader("nd", SRC)
spec = importlib.util.spec_from_loader("nd", loader)
nd = importlib.util.module_from_spec(spec)
loader.exec_module(nd)

ULTRAWIDE = {"modes": [
    {"width": 3440, "height": 1440, "refresh_rate": 59973},
    {"width": 3440, "height": 1440, "refresh_rate": 164900},
    {"width": 3440, "height": 1440, "refresh_rate": 143923},
    {"width": 2560, "height": 1440, "refresh_rate": 165000},
    {"width": 1920, "height": 1080, "refresh_rate": 240000}]}


class T(unittest.TestCase):
    def test_greg_monitor(self):
        m = nd.best_mode(ULTRAWIDE["modes"])
        self.assertEqual(nd.mode_text(m), "3440x1440@164.900")

    def test_kdl(self):
        k = nd.kdl_for({"DP-1": ULTRAWIDE, "bad\"name": ULTRAWIDE, "HDMI-A-1": {"modes": []}})
        self.assertIn('output "DP-1"', k)
        self.assertIn('mode "3440x1440@164.900"', k)
        self.assertNotIn("bad", k)
        self.assertNotIn("HDMI", k)

    def test_a_built_in_screen_keeps_its_own_size(self):
        modes = [{"width": 1800, "height": 1200, "refresh_rate": 60000, "is_preferred": True},
                 {"width": 1800, "height": 1200, "refresh_rate": 120000},
                 {"width": 5120, "height": 2160, "refresh_rate": 60000}]
        self.assertEqual(nd.mode_text(nd.best_mode(modes, "eDP-1")), "1800x1200@120.000")
        self.assertIn("5120x2160", nd.kdl_for({"DP-1": {"modes": modes}}))
        self.assertIn("1800x1200", nd.kdl_for({"eDP-1": {"modes": modes}}))

    def test_nothing(self):
        self.assertIsNone(nd.best_mode([]))
        self.assertIsNone(nd.best_mode([{"width": 0}]))
        self.assertEqual(nd.kdl_for({}), "")



class FacetDisplayOnNiri(unittest.TestCase):
    """facet-display (Settings > Display) talks to Niri instead of kscreen-doctor."""

    def setUp(self):
        import json
        import tempfile
        self.tmp = tempfile.mkdtemp()
        self.log = os.path.join(self.tmp, "log")
        outs = {"DP-1": {"modes": ULTRAWIDE["modes"], "current_mode": 0, "physical_size": [800, 335],
                         "logical": {"scale": 1.0}}}
        fake = os.path.join(self.tmp, "niri")
        with open(fake, "w") as f:
            f.write("#!/bin/sh\necho \"$@\" >> %s\n" % self.log)
            f.write("case \"$*\" in *--json*) cat <<'J'\n%s\nJ\n;; esac\n" % json.dumps(outs))
        os.chmod(fake, 0o755)
        os.environ.update(VERTEX_COMPOSITOR="niri", VERTEX_NIRI=fake, XDG_CONFIG_HOME=self.tmp,
                          XDG_STATE_HOME=self.tmp)
        src = os.path.join(HERE, "..", "system_files", "usr", "bin", "facet-display")
        ld = importlib.machinery.SourceFileLoader("fdn", src)
        self.fd = importlib.util.module_from_spec(importlib.util.spec_from_loader("fdn", ld))
        ld.exec_module(self.fd)

    def tearDown(self):
        for k in ("VERTEX_COMPOSITOR", "VERTEX_NIRI"):
            os.environ.pop(k, None)

    def test_list_and_best(self):
        outs, err = self.fd.outputs()
        self.assertEqual(err, "")
        o = outs[0]
        self.assertEqual(o["name"], "DP-1")
        self.assertEqual((o["best"]["w"], o["best"]["h"], round(o["best"]["hz"])), (3440, 1440, 165))
        self.assertIsNone(o["hdr"])          # no HDR switch shown on Niri

    def test_mode_and_scale_go_to_niri_and_are_saved(self):
        ok, _ = self.fd.apply(["output.DP-1.mode.1"])
        self.assertTrue(ok)
        ok, _ = self.fd.apply(["output.DP-1.scale.1.25"])
        self.assertTrue(ok)
        log = open(self.log).read()
        self.assertIn("msg output DP-1 mode 3440x1440@164.900", log)
        self.assertIn("msg output DP-1 scale 1.25", log)
        saved = open(os.path.join(self.tmp, "vertex", "niri-outputs.kdl")).read()
        self.assertIn('output "DP-1"', saved)

    def test_refuses_bad_input(self):
        self.assertFalse(self.fd.apply(["output.HDMI-9.mode.0"])[0])
        self.assertFalse(self.fd.apply(["output.DP-1.mode.99"])[0])
        self.assertFalse(self.fd.apply(["output.DP-1.scale.9"])[0])
        self.assertFalse(self.fd.apply(["output.DP-1.hdr.enable"])[0])


if __name__ == "__main__":
    unittest.main(verbosity=1)
