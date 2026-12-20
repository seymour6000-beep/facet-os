#!/usr/bin/env python3
"""3.2.0: Christmas (Dec 24-26) and New Year (Dec 30 - Jan 2) themes switch on by
themselves, can be turned off or tried now, and agree everywhere."""
import os
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SF = os.path.join(HERE, "..", "system_files")
QS = os.path.join(SF, "usr/share/vertex/quickshell/facet")


def read(p):
    return open(os.path.join(SF, p)).read()


def season_for(m, day):
    """The rule, as written in Theme.qml."""
    if m == 12 and 24 <= day <= 26:
        return "christmas"
    if (m == 12 and day >= 30) or (m == 1 and day <= 2):
        return "newyear"
    return ""


class T(unittest.TestCase):
    def test_dates(self):
        self.assertEqual(season_for(12, 23), "")
        self.assertEqual(season_for(12, 24), "christmas")
        self.assertEqual(season_for(12, 26), "christmas")
        self.assertEqual(season_for(12, 27), "")
        self.assertEqual(season_for(12, 29), "")
        self.assertEqual(season_for(12, 30), "newyear")
        self.assertEqual(season_for(1, 2), "newyear")
        self.assertEqual(season_for(1, 3), "")

    def test_rule_is_the_same_everywhere(self):
        theme = read("usr/share/vertex/quickshell/facet/Theme.qml")
        self.assertIn("if (m === 12 && day >= 24 && day <= 26) return \"christmas\";", theme)
        self.assertIn("if ((m === 12 && day >= 30) || (m === 1 && day <= 2)) return \"newyear\";", theme)
        deco = open(os.path.join(HERE, "..", "build_files/vertex-qtdeco/vertexdeco.cpp")).read()
        self.assertIn("d.month() == 12 && d.day() >= 24 && d.day() <= 26", deco)
        self.assertIn("(d.month() == 12 && d.day() >= 30) || (d.month() == 1 && d.day() <= 2)", deco)
        br = read("usr/bin/vertex-browser")
        self.assertIn('"$md" -ge 1224 ] && [ "$md" -le 1226', br)
        self.assertIn('"$md" -ge 1230 ] || [ "$md" -le 0102', br)

    def test_browser_dates(self):
        script = read("usr/bin/vertex-browser")
        block = script[script.index("# 3.2.0"):script.index('[ -n "$season" ] && export VERTEX_ACCENT=$season')]
        for md, want in (("1223", ""), ("1224", "christmas"), ("1226", "christmas"), ("1227", ""),
                         ("1230", "newyear"), ("1231", "newyear"), ("0101", "newyear"), ("0102", "newyear"), ("0103", "")):
            tmp = tempfile.mkdtemp()
            code = "date() { echo %s; }; state=%s\n%s\necho \"[$season]\"" % (md, tmp, block)
            out = subprocess.run(["bash", "-c", code], capture_output=True, text=True).stdout.strip()
            self.assertEqual(out, "[%s]" % want, md)

    def test_effects_and_greeting(self):
        fx = read("usr/share/vertex/quickshell/facet/Seasonal.qml")
        self.assertIn('snow: season === "christmas"', fx)
        self.assertIn('fireworks: season === "newyear"', fx)
        self.assertIn("paused: !fx.running || Theme.reduceMotion", fx)
        self.assertIn("Seasonal {", read("usr/share/vertex/quickshell/facet/Wallpaper.qml"))
        self.assertIn("Theme.seasonGreeting", read("usr/share/vertex/quickshell/facet/SignInView.qml"))
        self.assertIn("SignInView Seasonal", open(os.path.join(HERE, "..", "build_files/build.sh")).read())

    def test_facet_look_switches(self):
        tmp = tempfile.mkdtemp()
        env = dict(os.environ, XDG_STATE_HOME=tmp, FACET_STATE=os.path.join(tmp, "facet"))
        look = os.path.join(SF, "usr/bin/facet-look")
        src = open(look).read().replace("source /usr/libexec/facet/common.sh", 'FACET_STATE="$XDG_STATE_HOME/facet"; mkdir -p "$FACET_STATE"')

        def run(*a):
            return subprocess.run(["bash", "-c", src, "facet-look"] + list(a), env=env, capture_output=True, text=True)
        self.assertEqual(run("holidays", "status").stdout.strip(), "on")
        run("holidays", "off")
        self.assertEqual(run("holidays", "status").stdout.strip(), "off")
        run("holidays", "on")
        self.assertEqual(run("holidays", "status").stdout.strip(), "on")
        run("preview", "christmas")
        self.assertEqual(open(os.path.join(tmp, "facet", "season-preview")).read().strip(), "christmas")
        run("preview", "off")
        self.assertFalse(os.path.exists(os.path.join(tmp, "facet", "season-preview")))
        self.assertNotEqual(run("preview", "easter").returncode, 0)


if __name__ == "__main__":
    unittest.main(verbosity=1)
