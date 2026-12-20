#!/usr/bin/env python3
"""3.6.1: apps' own minimise buttons work on Niri (they used to freeze the window)."""
import os
import re
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")


def read(*p):
    return open(os.path.join(ROOT, *p), encoding="utf-8").read()


class T(unittest.TestCase):
    def test_patch_handles_minimise(self):
        p = read("build_files", "niri-minimize.patch")
        self.assertIn("+++ b/src/handlers/xdg_shell.rs", p)
        self.assertIn("+    fn minimize_request(&mut self, toplevel: ToplevelSurface) {", p)
        # same place the taskbar hides windows: the clamped last workspace, no focus
        self.assertIn(".move_to_workspace(Some(&window), 98, ActivateWindow::No);", p)
        # only adds code, never removes any of niri's
        self.assertFalse([l for l in p.splitlines() if l.startswith("-") and not l.startswith("---")])
        self.assertEqual(read("system_files", "usr", "libexec", "facet", "niri-windows.py").count('HIDDEN = "99"'), 1)

    def test_built_in_throwaway_stage(self):
        c = read("Containerfile")
        self.assertIn("FROM ${BASE_IMAGE} AS niri", c)
        stage = c[c.index("FROM ${BASE_IMAGE} AS niri"):c.index("FROM ${BASE_IMAGE}\n")]
        self.assertIn('--branch "v$v" https://github.com/YaLTeR/niri', stage)   # the packaged version
        self.assertIn("git -C /tmp/niri apply /src/niri-minimize.patch", stage)
        self.assertIn("cargo build --release --locked", stage)
        final = c[c.index("FROM ${BASE_IMAGE}\n"):]
        self.assertNotIn("cargo", final.replace("# ", ""))  # no compilers in Vertex OS
        self.assertIn("COPY --from=niri /out/niri /usr/bin/niri", final)
        # copied after build.sh (which installs the package), then checked
        self.assertLess(final.index("bash /ctx/build_files/build.sh"), final.index("COPY --from=niri"))
        self.assertRegex(final, r"COPY --from=niri /out/niri /usr/bin/niri\nRUN niri --version && niri validate -c /usr/share/vertex/niri/config.kdl")


if __name__ == "__main__":
    unittest.main(verbosity=1)
