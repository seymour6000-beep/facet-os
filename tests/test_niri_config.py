#!/usr/bin/env python3
"""3.0.1: Niri settings: no mouse acceleration and no hot corner by default;
Settings > Mouse can turn acceleration back on; screens are added."""
import os
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SF = os.path.join(HERE, "..", "system_files")
CFG = open(os.path.join(SF, "usr/share/vertex/niri/config.kdl")).read()


class T(unittest.TestCase):
    def test_defaults(self):
        self.assertIn('accel-profile "flat"', CFG)
        self.assertRegex(CFG, r"hot-corners\s*\{\s*off\s*\}")
        self.assertIn('QT_QPA_PLATFORMTHEME "kde"', CFG)

    def run_cfg(self, accel=None, validate_ok=True, accent=None):
        tmp = tempfile.mkdtemp()
        st = os.path.join(tmp, "state", "facet")
        os.makedirs(st)
        if accel:
            open(os.path.join(st, "mouse-accel"), "w").write(accel + "\n")
        if accent:
            open(os.path.join(st, "accent"), "w").write(accent + "\n")
        os.makedirs(os.path.join(tmp, "conf", "vertex"))
        open(os.path.join(tmp, "conf", "vertex", "niri-outputs.kdl"), "w").write('output "DP-1" { mode "3440x1440@164.900"; }\n')
        fake = os.path.join(tmp, "niri")
        open(fake, "w").write("#!/bin/sh\nexit %d\n" % (0 if validate_ok else 1))
        os.chmod(fake, 0o755)
        script = os.path.join(SF, "usr/libexec/facet/niri-config")
        env = dict(os.environ, XDG_STATE_HOME=os.path.join(tmp, "state"), XDG_CONFIG_HOME=os.path.join(tmp, "conf"),
                   VERTEX_NIRI=fake)
        src = open(script).read().replace("SYS=/usr/share/vertex/niri/config.kdl",
                                          "SYS=" + os.path.join(SF, "usr/share/vertex/niri/config.kdl"))
        subprocess.run(["bash", "-c", src], env=env, check=True)
        return open(os.path.join(tmp, "conf", "vertex", "niri.kdl")).read()

    def test_flat_by_default(self):
        out = self.run_cfg()
        self.assertIn('accel-profile "flat"', out)
        self.assertIn('output "DP-1"', out)

    def test_adaptive_when_chosen(self):
        out = self.run_cfg("adaptive")
        self.assertIn('accel-profile "adaptive"', out)
        self.assertNotIn('accel-profile "flat"', out)

    def test_alt_tab_highlight_follows_accent(self):
        self.assertIn('active-color "#8fb0ffcc"', self.run_cfg())
        out = self.run_cfg(accent="ember")
        self.assertIn('active-color "#fdba74cc"', out)
        self.assertNotIn("Alt+Tab", CFG.split("binds {", 1)[1].split("recent-windows")[0].replace("// Alt+Tab", ""))

    def test_bad_saved_file_falls_back(self):
        out = self.run_cfg("adaptive", validate_ok=False)
        self.assertNotIn('output "DP-1"', out)
        self.assertIn('accel-profile "adaptive"', out)


if __name__ == "__main__":
    unittest.main(verbosity=1)
