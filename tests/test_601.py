#!/usr/bin/env python3
"""6.0.1: the wallet opens with your sign-in password; leftover KDE bits are gone."""
import importlib.util
import os
import re
import unittest

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
QS = "system_files/usr/share/vertex/quickshell/"


def read(p):
    return open(os.path.join(ROOT, p), encoding="utf-8").read()


spec = importlib.util.spec_from_file_location("greetd_pam", os.path.join(ROOT, "build_files/greetd-pam.py"))
G = importlib.util.module_from_spec(spec)
spec.loader.exec_module(G)

PLAIN = """#%PAM-1.0
auth       include      system-auth
account    required     pam_nologin.so
account    include      system-auth
password   include      system-auth
session    required     pam_loginuid.so
session    include      system-auth
"""
FEDORA = """#%PAM-1.0
auth       substack     system-auth
-auth      optional     pam_gnome_keyring.so
-auth      optional     pam_kwallet5.so
-auth      optional     pam_kwallet.so
auth       include      postlogin
account    include      system-auth
session    include      system-auth
-session   optional     pam_kwallet5.so auto_start
-session   optional     pam_kwallet.so auto_start
"""


class Pam(unittest.TestCase):
    def test_after_the_password_check(self):
        for t in (PLAIN, FEDORA):
            new = G.patch(t).splitlines()
            i = next(n for n, l in enumerate(new) if re.match(r"auth\s+substack\s+system-auth", l))
            self.assertEqual(new[i + 1], G.AUTH)
            self.assertEqual(new[-1], G.SESSION)
            self.assertEqual(sum("pam_kwallet" in l for l in new), 2)
            self.assertEqual(G.patch("\n".join(new)), "\n".join(new) + "\n", "the same a second time")

    def test_everything_else_stays(self):
        keep = [l for l in FEDORA.splitlines() if "kwallet" not in l]
        self.assertEqual([l for l in G.patch(FEDORA).splitlines() if "kwallet" not in l], keep)

    def test_it_can_never_stop_a_sign_in(self):
        for l in (G.AUTH, G.SESSION):
            self.assertRegex(l, r"^-\w+\s+optional\s")

    def test_an_unknown_file_stops_the_build(self):
        with self.assertRaises(SystemExit):
            G.patch("auth required pam_unix.so\n")

    def test_handed_over_inside_the_session_before_apps_start(self):
        s = read("system_files/usr/libexec/facet/niri-startup")
        self.assertLess(s.index("timeout 10 /usr/libexec/pam_kwallet_init"), s.index("vertex-core.service"))
        self.assertLess(s.index("timeout 10 /usr/libexec/pam_kwallet_init"), s.index("start vertex-session.target"))


class LessKde(unittest.TestCase):
    def test_what_you_see_on_vertex_doesnt_say_kde(self):
        """Words on screen may only name KDE for the KDE desktop itself, or the phone app."""
        d = os.path.join(ROOT, QS)
        for base, _, files in os.walk(d):
            for f in files:
                if f.endswith(".qml"):
                    for l in open(os.path.join(base, f), encoding="utf-8"):
                        for m in re.findall(r'"((?:[^"\\]|\\.)*\b(?:KDE|Plasma)\b(?:[^"\\]|\\.)*)"', l.split("//")[0]):
                            self.assertTrue("KDE Connect" in m or "On KDE, use" in m or m in ("KDE Plasma", "Classic Plasma desktop"), f + ": " + m)

    def test_pinned_kde_apps_still_open(self):
        a = read(QS + "facet/Apps.qml")
        self.assertIn("for (var i = 0; i < list.length; i++)\n            if (list[i].id === did", a)
        self.assertNotIn("shownList", read(QS + "facet/Windows.qml"))


if __name__ == "__main__":
    unittest.main()
