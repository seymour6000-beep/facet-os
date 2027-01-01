#!/usr/bin/env python3
"""3.9.3: the Alloy boot screen is on, and the rebuilt boot image is checked
against Bazzite's (nothing missing, NVIDIA driver kept) before the build passes."""
import os
import subprocess
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")


def read(*p):
    return open(os.path.join(ROOT, *p), encoding="utf-8").read()


class T(unittest.TestCase):
    def test_on_by_default(self):
        self.assertIn("ARG ENABLE_PLYMOUTH=1", read("Containerfile"))
        self.assertIn("vars.FACET_PLYMOUTH || '1'", read(".github", "workflows", "build.yml"))

    def test_checked_against_bazzite(self):
        b = read("build_files", "build.sh")
        step = b.split("boot splash (3.9.3: on)")[1].split("Facet Photos + Player")[0]
        for must in ("plymouth-set-default-theme facet", "/tmp/initrd-before.txt", "comm -23",
                     "exit 1", "facet.script", "NVIDIA driver not in the boot image", "--add ostree",
                     "[ -s /tmp/initrd-before.txt ]"):
            self.assertIn(must, step)
        # the "before" list is taken before dracut runs
        self.assertLess(step.index("initrd-before.txt"), step.index("dracut "))
        subprocess.run(["bash", "-n", os.path.join(ROOT, "build_files", "build.sh")], check=True)

    def test_theme_files(self):
        d = os.path.join(ROOT, "system_files/usr/share/plymouth/themes/facet")
        for f in ("facet.plymouth", "facet.script", "mark-0.png", "mark-15.png", "mark-35.png", "back.png", "band.png", "block.png", "light.png", "light-on.png", "light-at.png"):
            self.assertTrue(os.path.isfile(os.path.join(d, f)), f)
        self.assertIn("Name=Alloy", read("system_files/usr/share/plymouth/themes/facet/facet.plymouth"))

    def test_name_without_bazzite(self):
        self.assertIn('PRETTY_NAME=\\"Alloy 27 OS ${FACET_VERSION}\\"', read("build_files", "build.sh"))
        self.assertNotIn("(Bazzite)\\\"/\" /usr/lib/os-release", read("build_files", "build.sh"))


if __name__ == "__main__":
    unittest.main(verbosity=1)
