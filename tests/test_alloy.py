#!/usr/bin/env python3
"""Alloy 0.0.1: its own look, kept apart from Vertex, with no holidays and no accent lighting."""
import json
import os
import re
import subprocess
import tempfile
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SYS = os.path.join(ROOT, "system_files")
QML = "system_files/usr/share/vertex/quickshell/facet/"


def read(*p):
    return open(os.path.join(ROOT, *p), encoding="utf-8").read()


def look(state, *args):
    env = dict(os.environ, XDG_STATE_HOME=state, HOME=state, VERTEX_COMPOSITOR="", VERTEX_ACCENT_SHARE="/nonexistent")
    env["PATH"] = os.path.join(SYS, "usr/bin") + ":" + env["PATH"]
    src = read("system_files/usr/bin/facet-look")
    lib = os.path.join(SYS, "usr/libexec/facet/common.sh")
    return subprocess.run(["bash", "-c", src.replace("/usr/libexec/facet/common.sh", lib).replace('"$0"', '"%s"' % self_path(state, src, lib)), "facet-look", *args],
                          env=env, capture_output=True, text=True)


def self_path(state, src, lib):      # facet-look calls itself: give it a copy that finds common.sh
    p = os.path.join(state, "facet-look")
    if not os.path.exists(p):
        open(p, "w").write(src.replace("/usr/libexec/facet/common.sh", lib))
        os.chmod(p, 0o755)
    return p


class Apart(unittest.TestCase):
    """Nothing built from this branch may ever reach a PC that runs Vertex."""

    def test_images_have_alloys_name(self):
        for f in os.listdir(os.path.join(ROOT, ".github", "workflows")):
            code = "\n".join(l for l in read(".github", "workflows", f).splitlines() if not l.lstrip().startswith("#"))
            self.assertNotRegex(code, r"/facet-os|name: facet-os|facet-os-live", f)

    def test_only_the_alloy_branch_builds(self):
        wf = read(".github/workflows/build.yml")
        self.assertIn("branches: [alloy]", wf)
        self.assertNotIn("branches: [main]", wf)
        self.assertLess(wf.index("Check this is Alloy"), wf.index("Push to GitHub Container Registry"))


class Look(unittest.TestCase):
    def test_starts_as_sunholm(self):
        t = read(QML + "Theme.qml")
        self.assertIn('property string themeName: "farsun"', t)
        self.assertIn('property string accentName: "farsun"', t)
        self.assertIn('themeOrder: ["farsun", "alloy", "night"', t)

    def test_helper_and_shell_know_the_same_themes(self):
        order = re.findall(r'"([a-z]+)"', re.search(r"themeOrder: \[(.*?)\]", read(QML + "Theme.qml")).group(1))
        sh = read("system_files/usr/bin/facet-look")
        self.assertEqual(sorted(re.search(r'themes="([^"]*)"', sh).group(1).split()), sorted(order))
        for n in order:
            self.assertIn("theme:%s" % n, sh)

    def test_backgrounds_can_be_picked(self):
        for n in ("alloy", "alloynight", "alloycopper", "alloysteel"):
            self.assertIn("wallpaper:" + n, read("system_files/usr/bin/facet-settings"))
            self.assertIn('id: "%s"' % n, read(QML + "Theme.qml"))
        for d in ("AlloyMetal", "AlloyNight", "AlloyCopper", "AlloySteel"):
            self.assertEqual(len(os.listdir(os.path.join(SYS, "usr/share/wallpapers", d, "contents/images"))), 8)

    def test_coming_from_vertex(self):
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(d + "/facet")
            for k, v in (("theme", "halo"), ("accent", "ember"), ("corner-style", "gem"), ("taskbar-style", "glow"), ("wallpaper", "own")):
                open(d + "/facet/" + k, "w").write(v + "\n")
            r = look(d, "upgrade")
            self.assertEqual(r.returncode, 0, r.stderr)
            got = {k: open(d + "/facet/" + k).read().strip() for k in ("theme", "accent", "wallpaper")}
            self.assertEqual(got, {"theme": "farsun", "accent": "farsun", "wallpaper": "own"})
            self.assertFalse(os.path.exists(d + "/facet/taskbar-style"))
            self.assertIn("accent=ember", open(d + "/facet/look-vertex").read())
            # only once: what you pick afterwards stays
            look(d, "theme", "night")
            look(d, "upgrade")
            self.assertEqual(open(d + "/facet/theme").read().strip(), "night")

    def test_coming_from_alloy(self):
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(d + "/facet")
            for k, v in (("theme", "night"), ("accent", "ember"), ("icon-style", "crystal"), ("wallpaper", "nighthaul"), ("look-alloy", ""), ("accent-animated", ""), ("look-vertex", "accent=rose")):
                open(d + "/facet/" + k, "w").write(v + "\n")
            self.assertEqual(look(d, "upgrade").returncode, 0)
            got = {k: open(d + "/facet/" + k).read().strip() for k in ("theme", "accent", "wallpaper", "icon-style")}
            self.assertEqual(got, {"theme": "farsun", "accent": "farsun", "wallpaper": "farsun", "icon-style": "lines"})
            before = open(d + "/facet/look-before").read()
            for l in ("theme=night", "accent=ember", "wallpaper=nighthaul"):
                self.assertIn(l, before)
            self.assertIn("accent=rose", open(d + "/facet/look-vertex").read())      # Vertex's own is still there for going back to Vertex
            self.assertEqual(look(d, "accent-animate", "status").stdout.strip(), "off")
            look(d, "accent", "gold"); look(d, "accent-animate", "on"); look(d, "upgrade")
            self.assertEqual(look(d, "accent-animate", "status").stdout.strip(), "on")
            self.assertEqual(open(d + "/facet/accent").read().strip(), "gold")       # only once


class SignIn(unittest.TestCase):
    def test_the_greeter_gets_every_part_it_draws_with(self):
        line = next(l for l in read("build_files/build.sh").splitlines() if "SignInView Osk" in l)
        for part in ("Theme", "SlantBox", "Grain", "FacetLogo", "Icon", "Osk", "Prism", "LightLine", "FacePic"):
            self.assertIn(part, line)
        for w in re.search(r"for w in (SunholmFarSun AlloyMetal [^;]*);", read("build_files/build.sh")).group(1).split():
            self.assertTrue(os.path.isdir(os.path.join(SYS, "usr/share/wallpapers", w)), w)


class Build(unittest.TestCase):
    def test_cleaning_up_never_removes_our_own_backgrounds(self):
        b = read("build_files/build.sh")
        keep = re.search(r'case "\$n" in ([^)]*)\) continue', b).group(1).split("|")
        for w in re.search(r"for w in (SunholmFarSun AlloyMetal [^;]*);", b).group(1).split():
            self.assertTrue(any(k.endswith("*") and w.startswith(k[:-1]) for k in keep), w)


class NothingLost(unittest.TestCase):
    """What a PC had in Vertex is still there in Alloy."""

    def test_browser_data_stays_where_it_was(self):
        c = read("build_files/vertex-browser/main.cpp")
        self.assertIn('setApplicationName("Vertex Browser")', c)
        self.assertIn('setOrganizationName("Vertex")', c)
        self.assertIn('storageName: \\"Vertex\\"', read("system_files/usr/share/vertex/browser/Browser.qml"))

    def test_vertex_backups_are_found(self):
        b = read("system_files/usr/libexec/facet/backup.py")
        self.assertEqual(b.count("VERTEX_FOLDER)"), 2)
        self.assertIn('EXT = ".vertexbackup"', b)
        self.assertIn('("theme", "halo"): "alloy"', b)


class LeftOut(unittest.TestCase):
    def files(self):
        for top in ("system_files/usr/share/vertex", "system_files/usr/bin", "system_files/usr/libexec", "build_files"):
            for dp, _, fs in os.walk(os.path.join(ROOT, top)):
                for f in fs:
                    if f.endswith((".qml", ".js", ".py", ".sh", ".cpp")) or "." not in f:
                        try:
                            yield os.path.join(dp, f), open(os.path.join(dp, f), encoding="utf-8").read()
                        except UnicodeDecodeError:
                            pass

    def test_no_holidays(self):
        for p, s in self.files():
            code = "\n".join(re.sub(r"(//|#).*", "", l) for l in s.splitlines())
            self.assertNotRegex(code, r"christmas|newyear|seasonPreview|season-preview|SnowPile|Seasonal", p)

    def test_no_accent_lighting(self):
        line = read(QML + "HaloLine.qml")
        self.assertNotIn("Gradient", line)
        self.assertIn("Theme.edge", line)
        self.assertNotIn("Gradient", read(QML + "HaloStroke.qml"))
        self.assertFalse(os.path.exists(os.path.join(ROOT, QML, "BarGlass.qml")))
        self.assertIn("property bool accentAnimate: false", read(QML + "Theme.qml"))        # back in Sunholm, as a choice
        self.assertNotIn("glow", read("build_files/vertex-qtdeco/vertexdeco.cpp").lower())


class Readable(unittest.TestCase):
    def test_desktop_names_are_on_plates(self):
        w = read(QML + "Wallpaper.qml")
        self.assertIn("plateInk", w)
        self.assertIn("desktop-strip.json", w)          # Vertex's own places for them are left alone

    def test_progress_can_be_seen(self):       # Vertex drew it with the line of light, which is a faint edge here
        for f in ("facet-store/AppCard.qml", "facet-store/Store.qml"):
            for line in read("system_files/usr/share/vertex/quickshell", f).splitlines():
                if "pct / 100" in line:
                    self.assertNotIn("HaloLine", line, f)
        self.assertNotIn("haloAt", read("system_files/usr/share/vertex/quickshell/facet-tasks/LoadTile.qml"))


class Drawer(unittest.TestCase):
    def test_every_app_once_the_width_is_known(self):
        self.assertIn("onBoxChanged: if (visible) Qt.callLater(takeOver)", read(QML + "Launcher.qml"))      # not onSheetChanged: box is still the old one then


class Own(unittest.TestCase):
    """Greg, Dec 27: nothing that looks like Windows 11 or Vertex."""
    def test_lettering(self):
        self.assertIn('font: "Barlow"', read(QML + "Theme.qml"))
        d = os.path.join(ROOT, "system_files/usr/share/fonts/barlow")
        for w in ("Regular", "Medium", "SemiBold", "Bold"):
            self.assertTrue(os.path.getsize(os.path.join(d, "Barlow-%s.ttf" % w)) > 50000)
        self.assertIn("SIL Open Font License", open(os.path.join(d, "LICENSE.txt")).read())

    def test_every_app_gets_the_shapes(self):
        b = read("build_files/build.sh")
        self.assertIn("{Shapes.js,grain.frag.qsb} /usr/share/vertex/quickshell/facet/{SlantBox,MenuStrip,Grain}.qml", b)
        self.assertIn("facet/{Shapes.js,grain.frag.qsb,mark.png,boot-back.png} /usr/share/vertex/greeter/", b)

    def test_apps_start_from_the_left(self):
        self.assertIn('apps: ["left", "center", "right"]', read(QML + "Theme.qml"))

    def test_window_buttons_at_the_right(self):
        d = read("build_files/vertex-qtdeco/vertexdeco.cpp")
        self.assertIn("fr.right() + 1 - (Close - t + 1) * ButtonW", d)


class Alerts(unittest.TestCase):
    def test_kinds_and_quiet(self):
        n = read(QML + "Notifications.qml")
        self.assertIn('n.urgency === NotificationUrgency.Critical || n.appName === "Weather" ? "warning"', read(QML + "NoteCard.qml"))
        self.assertIn("readonly property bool shown: cards.length > 0 && !quiet && !waiting", n)
        self.assertIn("mask: Region { item: stack }", n)      # clicks beside it reach the desktop
        self.assertIn("root.full ? Theme.gap", n)             # over a full-screen video there's no taskbar


class Motion(unittest.TestCase):
    """Alloy moves in its own way, along the taskbar's slant."""
    def test_windows_open_and_close_with_our_sweep(self):
        k = read("system_files/usr/share/vertex/niri/config.kdl")
        import re
        sh = re.findall(r'custom-shader r"(.*?)"', k, re.S)
        self.assertEqual(len(sh), 2)
        self.assertIn("vec4 open_color(vec3 coords_geo, vec3 size_geo)", sh[0])
        self.assertIn("vec4 close_color(vec3 coords_geo, vec3 size_geo)", sh[1])
        for s in sh:
            self.assertEqual(s.count("{"), s.count("}"))
            self.assertIn("float along = size_geo.y - px.y;", s)

    def test_reduce_motion_reaches_app_windows(self):
        import subprocess, tempfile, shutil
        with tempfile.TemporaryDirectory() as t:
            src = read("system_files/usr/libexec/facet/niri-config").replace("/usr/share/vertex/niri/config.kdl", os.path.join(ROOT, "system_files/usr/share/vertex/niri/config.kdl"))
            f = os.path.join(t, "nc"); open(f, "w").write(src)
            env = dict(os.environ, HOME=t, XDG_CONFIG_HOME=t + "/c", XDG_STATE_HOME=t + "/s", VERTEX_NIRI="true")
            out = os.path.join(t, "c/vertex/niri.kdl")
            subprocess.run(["bash", f], env=env, check=True)
            self.assertNotIn("animations {\n    off", open(out).read())
            open(t + "/s/facet/reduce-motion", "w").close()
            subprocess.run(["bash", f], env=env, check=True)
            self.assertIn("animations {\n    off", open(out).read())

    def test_panels_lean_as_they_arrive(self):
        for n in ("Prism", "Glass", "LiftCard", "BarPopup", "VolumeOsd", "NoteCard"):
            self.assertIn("Theme.leanBy", read("system_files/usr/share/vertex/quickshell/facet/%s.qml" % n), n)


class Brushed(unittest.TestCase):
    """1.1: the metal is brushed (Grain.qml), and copper and steel are themes."""
    # grain.frag.qsb is made from grain.frag (its first lines say how); then put its new sha256 here
    MADE_FROM = "ea6f8d0ad1e07613995b1af7084d58eb59e145890060e5101f72b39e0e18af8d"

    def test_the_shader_is_the_one_in_the_source(self):
        import hashlib
        with open(os.path.join(ROOT, QML, "grain.frag"), "rb") as f:
            self.assertEqual(hashlib.sha256(f.read()).hexdigest(), self.MADE_FROM)
        self.assertGreater(os.path.getsize(os.path.join(ROOT, QML, "grain.frag.qsb")), 2000)

    def test_everyone_who_draws_plates_gets_the_brushing(self):
        b = read("build_files/build.sh")
        for line in ("{Shapes.js,grain.frag.qsb} /usr/share/vertex/quickshell/facet/{SlantBox,MenuStrip,Grain}.qml",
                     "{Shapes.js,grain.frag.qsb,SlantBox.qml,Grain.qml} /usr/share/vertex/browser/",
                     "{Shapes.js,grain.frag.qsb,mark.png,boot-back.png} /usr/share/vertex/greeter/", "SlantBox Grain Curtain LightLine; do"):
            self.assertIn(line, b)

    def test_copper_and_steel(self):
        t = read(QML + "Theme.qml")
        for n, wall in (("copper", "alloycopper"), ("steel", "alloysteel")):
            row = re.search(r"\n        %s: \{ label.*?\}," % n, t, re.S).group(0)
            self.assertIn('wall: "%s"' % wall, row)
            for part in ("metalTop", "plateTop", "plateLight", "paper", "band", "sheetTop", "deepTop"):
                self.assertIn(part + ":", row)
            self.assertIn('QLatin1String("%s")' % n, read("build_files/vertex-qtdeco/vertexdeco.cpp"))
        # copper is a light theme: other apps go light with it
        self.assertEqual(read("system_files/usr/bin/facet-look").count("alloy|copper|light|cream)"), 3)


class WayIn(unittest.TestCase):
    """1.1.1: the start-up bar fills, and no black screen after your password."""
    LIB = "system_files/usr/libexec/facet/"
    GREETER = "system_files/usr/share/vertex/greeter/"

    def test_the_bar_goes_by_time_and_fills(self):
        s = read("system_files/usr/share/plymouth/themes/facet/facet.script")
        self.assertNotIn("progress > goal", s)              # Plymouth's guess is a minute
        self.assertIn('status == "alloy-full"', s)
        self.assertIn("ExecStartPre=-/usr/libexec/facet/boot-full", read("system_files/usr/lib/systemd/system/plymouth-quit.service.d/50-alloy-full.conf"))

    def boot_full(self, answers):
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "ply")
            with open(p, "w") as f:
                f.write('#!/bin/sh\necho "$@" >> %s/log\nexit %d\n' % (d, answers))
            os.chmod(p, 0o755)
            r = subprocess.run(["bash", os.path.join(ROOT, self.LIB, "boot-full")], timeout=10,
                               env=dict(os.environ, FACET_PLYMOUTH_CMD=p, FACET_BOOT_FULL_WAIT="0"))
            with open(os.path.join(d, "log")) as f:
                return r.returncode, f.read().split("\n")[:-1]

    def test_boot_full_never_stops_the_start(self):
        self.assertEqual(self.boot_full(0), (0, ["--ping", "update --status=alloy-full"]))
        self.assertEqual(self.boot_full(1), (0, ["--ping"]))

    def test_the_sheet_is_first_and_always_goes(self):
        k = read("system_files/usr/share/vertex/niri/config.kdl")
        self.assertLess(k.index("libexec/facet/curtain"), k.index("\"/usr/bin/facet-session"))
        c = read(self.GREETER + "curtain.qml")
        self.assertIn("interval: 12000", c)
        self.assertIn("WlrKeyboardFocus.None", c)
        self.assertIn("mask: Region {}", c)
        self.assertIn("timeout -k 2 20", read(self.LIB + "curtain"))
        self.assertIn("facet/shell-ready", read(QML + "Wallpaper.qml"))
        self.assertIn('rm -f "$RUN/shell-ready"', read("system_files/usr/bin/vertex-niri-session"))

    def test_ready_is_said_once_and_timed(self):
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(d + "/facet")
            open(d + "/facet/signed-in", "w").close()
            with open(d + "/times", "w") as f:
                f.write("#!/bin/sh\necho session'>'niri 1.0 total 3.0\n")
            os.chmod(d + "/times", 0o755)
            s = read(self.LIB + "shell-ready").replace("/usr/libexec/facet/common.sh", os.path.join(ROOT, self.LIB, "common.sh"))
            for _ in (1, 2):
                subprocess.run(["bash", "-c", s], check=True, stderr=subprocess.DEVNULL,
                               env=dict(os.environ, HOME=d, XDG_RUNTIME_DIR=d, XDG_STATE_HOME=d + "/state", FACET_READY_WAIT="0", FACET_SIGNIN_TIMES=d + "/times"))
            self.assertTrue(os.path.exists(d + "/facet/shell-ready"))
            with open(d + "/state/facet/signin-times") as f:
                rows = f.read().split("\n")[:-1]
            self.assertEqual(len(rows), 1)
            self.assertTrue(rows[0].endswith("total 3.0"), rows)

    def times(self, *steps):
        log = "".join("%.6f pc alloy-signin[%d]: %s\n" % (t, 100 + i, s) for i, (t, s) in enumerate(steps))
        return subprocess.run(["python3", "-I", os.path.join(ROOT, self.LIB, "signin-times.py"), "-"], input=log, capture_output=True, text=True, check=True).stdout.strip()

    def test_each_part_of_signing_in(self):
        one = [(10, "password"), (10.6, "closing"), (12.1, "session"), (14, "niri"), (14.5, "sheet"), (16.5, "desktop")]
        want = "password>closing 0.6 closing>session 1.5 session>niri 1.9 niri>sheet 0.5 sheet>desktop 2.0 total 6.5"
        self.assertEqual(self.times(*one), want)
        self.assertEqual(self.times(*([(t - 9, s) for t, s in one] + one)), want)      # only the last sign-in
        self.assertEqual(self.times(*one[2:]), "session>niri 1.9 niri>sheet 0.5 sheet>desktop 2.0 total 4.4")
        self.assertEqual(self.times(), "")

    def greeter(self, d, screens, valid=True):
        os.makedirs(d + "/share", exist_ok=True)
        os.makedirs(d + "/state", exist_ok=True)
        for p, text in (("/state/last-user", "greg\n"), ("/share/greg.screens", screens), ("/base.kdl", "binds { }\n")):
            with open(d + p, "w") as f:
                f.write(text)
        with open(d + "/niri", "w") as f:
            f.write('#!/bin/sh\n[ "$1" = validate ] && exit %d\ncat "$2"\n' % (0 if valid else 1))
        os.chmod(d + "/niri", 0o755)
        return subprocess.run(["bash", os.path.join(ROOT, self.LIB, "greeter-start")], capture_output=True, text=True, check=True,
                              env=dict(os.environ, ALLOY_GREETER_CONF=d + "/base.kdl", VERTEX_GREETER_STATE=d + "/state", VERTEX_ACCENT_SHARE=d + "/share", VERTEX_NIRI=d + "/niri")).stdout

    def test_the_sign_in_screen_runs_the_monitor_like_the_desktop(self):
        self.assertIn('command = "/usr/libexec/facet/greeter-start"', read("system_files/etc/greetd/vertex.toml"))
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(self.greeter(d, "DP-2 3440x1440@165.000\n"), 'binds { }\noutput "DP-2" { mode "3440x1440@165.000"; }\n')
            # nothing else gets through from an account's file, and trouble means the plain settings
            for bad in ("", 'x" { } spawn-at-startup "sh" 1x1@60\n', "DP-2 $(id)\n", 'DP-2 3440x1440@165"; }\n'):
                self.assertEqual(self.greeter(d, bad), "binds { }\n", bad)
            self.assertEqual(self.greeter(d, "DP-2 3440x1440@165.000\n", valid=False), "binds { }\n")

    def test_the_desktop_shares_its_screens(self):
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(d + "/conf/vertex")
            os.makedirs(d + "/share")
            with open(d + "/conf/vertex/niri-outputs.kdl", "w") as f:
                f.write('output "DP-2" {\n    mode "3440x1440@164.999"\n    variable-refresh-rate on-demand=true\n}\noutput "HDMI-A-1" {\n    off\n}\n')
            s = read(self.LIB + "niri-config").replace("/usr/share/vertex/niri/config.kdl", os.path.join(ROOT, "system_files/usr/share/vertex/niri/config.kdl"))
            subprocess.run(["bash", "-c", s], check=True, env=dict(os.environ, HOME=d, XDG_CONFIG_HOME=d + "/conf", XDG_STATE_HOME=d + "/state", VERTEX_NIRI="true", VERTEX_ACCENT_SHARE=d + "/share"))
            files = os.listdir(d + "/share")
            self.assertEqual(len(files), 1)
            with open(os.path.join(d, "share", files[0])) as f:
                self.assertEqual(f.read(), "DP-2 3440x1440@164.999\n")

    def test_the_colour_behind_is_the_sheets(self):
        t = read(QML + "Theme.qml")
        c = read(self.LIB + "niri-config")
        for n in ("copper", "steel"):
            colour = re.search(r"\n        %s: \{.*?plateBottom: \"#(\w+)\"" % n, t, re.S).group(1)
            self.assertIn("%s) echo %s" % (n, colour), c)
        light, dark = re.search(r'plateBottom: look.plateBottom \|\| \(light \? "#(\w+)" : "#(\w+)"\)', t).groups()
        self.assertIn('""|alloy|light|cream) echo %s' % light, c)
        self.assertIn("*) echo %s" % dark, c)
        self.assertIn('background-color "#1a2126"', read("system_files/usr/share/vertex/niri/config.kdl"))


class LoadedFirst(unittest.TestCase):
    """1.2: the desktop loads while the PC starts, locked behind the sign-in screen."""
    LIB = os.path.join(ROOT, "system_files/usr/libexec/facet/")

    def root(self, d, passwd="greg:x:1000:1000:Greg:/home/greg:/bin/bash\n", last="greg", desktop="vertex"):
        for p, text in (("etc/passwd", "root:x:0:0:root:/root:/bin/bash\ngreetd:x:980:980::/var/lib/greetd:/sbin/nologin\n" + passwd),
                        ("usr/share/vertex/greetd.toml", '[terminal]\nvt = 1\n\n[default_session]\ncommand = "x"\nuser = "greetd"\n'), ("etc/greetd/config.toml", "old\n"),
                        ("var/lib/vertex-greeter/last-user", last + "\n"), ("home/greg/.local/state/facet/desktop", desktop + "\n"), ("var/lib/vertex/accent/greg", "petrol\n")):
            os.makedirs(os.path.dirname(os.path.join(d, p)), exist_ok=True)
            with open(os.path.join(d, p), "w") as f:
                f.write(text)

    def setup(self, d):
        subprocess.run(["bash", self.LIB + "greetd-setup"], check=True, env=dict(os.environ, FACET_ROOT=d))
        with open(d + "/etc/greetd/config.toml") as f:
            c = f.read()
        self.assertIn('[default_session]\ncommand = "x"', c)          # the ordinary sign-in is always there
        m = re.search(r'\[initial_session\]\ncommand = "/usr/libexec/facet/start-session vertex early"\nuser = "(\w+)"\n$', c)
        self.assertEqual("initial_session" in c, bool(m), c)
        return m.group(1) if m else None

    def test_whose_desktop(self):
        two = "greg:x:1000:1000:Greg:/home/greg:/bin/bash\nsam:x:1001:1001::/home/sam:/bin/bash\n"
        for want, how in (("greg", {}), (None, {"passwd": two}), (None, {"last": "sam"}), (None, {"last": ""}), (None, {"desktop": "kde"}), (None, {"passwd": ""})):
            with tempfile.TemporaryDirectory() as d:
                self.root(d, **how)
                self.assertEqual(self.setup(d), want, how)

    def test_switched_off_and_the_usb(self):
        with tempfile.TemporaryDirectory() as d:
            self.root(d)
            with open(d + "/var/lib/vertex/accent/greg.early", "w") as f:
                f.write("off\n")
            self.assertIsNone(self.setup(d))
            os.remove(d + "/var/lib/vertex/accent/greg.early")
            self.assertEqual(self.setup(d), "greg")
            open(d + "/etc/facet-live", "w").close()
            self.assertIsNone(self.setup(d))

    def test_three_starts_without_a_sign_in_go_back_to_the_ordinary_screen(self):
        with tempfile.TemporaryDirectory() as d:
            self.root(d)
            self.assertEqual([self.setup(d) for _ in range(5)], ["greg", "greg", "greg", None, "greg"])
            ok = d + "/var/lib/vertex/accent/greg.early-ok"
            for _ in range(6):          # signing in counts as working
                open(ok, "w").close()
                os.utime(ok, (4e9, 4e9))
                self.assertEqual(self.setup(d), "greg")

    def config(self, d, *flags):
        os.makedirs(d + "/run/facet", exist_ok=True)
        for f in ("early", "early-locked"):
            p = d + "/run/facet/" + f
            if f in flags:
                open(p, "w").close()
            elif os.path.exists(p):
                os.remove(p)
        s = read("system_files/usr/libexec/facet/niri-config").replace("/usr/share/vertex/niri/config.kdl", os.path.join(ROOT, "system_files/usr/share/vertex/niri/config.kdl"))
        subprocess.run(["bash", "-c", s], check=True, env=dict(os.environ, HOME=d, XDG_CONFIG_HOME=d + "/conf", XDG_STATE_HOME=d + "/state", XDG_RUNTIME_DIR=d + "/run", VERTEX_NIRI="true", VERTEX_ACCENT_SHARE=d + "/no"))
        with open(d + "/conf/vertex/niri.kdl") as f:
            return f.read()

    def test_no_keys_until_it_is_locked(self):
        with tempfile.TemporaryDirectory() as d:
            before = self.config(d, "early")
            self.assertEqual(re.findall(r"^binds.*", before, re.M), ["binds { }"])
            self.assertNotIn("Mod+", re.sub(r"//.*", "", before))
            self.assertIn("libexec/facet/curtain", before)
            after = self.config(d, "early", "early-locked")
            self.assertIn("Mod+Space", after)
            self.assertEqual(after, self.config(d))

    def curtain(self, d, qs):
        os.makedirs(d + "/run/facet", exist_ok=True)
        open(d + "/run/facet/early", "w").close()
        for n, body in (("qs", qs), ("niri", 'echo "$@" >> %s/niri.log' % d)):
            with open(d + "/" + n, "w") as f:
                f.write("#!/bin/bash\necho run >> %s/%s.runs\nR=%s/run/facet\n%s\n" % (d, n, d, body))
            os.chmod(d + "/" + n, 0o755)
        subprocess.run(["bash", self.LIB + "curtain"], timeout=30, env=dict(os.environ, HOME=d, XDG_RUNTIME_DIR=d + "/run", FACET_QS=d + "/qs", VERTEX_NIRI=d + "/niri", ALLOY_LOCK_WAIT="5"))
        with open(d + "/qs.runs") as f:
            runs = len(f.read().split())
        return runs, os.path.exists(d + "/niri.log")

    def test_it_never_leaves_the_desktop_open(self):
        for qs, want in (("exit 1", (3, True)), ("exec sleep 20", (3, True)),                         # can't lock: the session ends
                         ('touch "$R/early-locked"; exit 1', (3, True)),                               # keeps stopping
                         ('touch "$R/early-locked"; sleep 0.3; rm "$R/early"', (1, False)),            # signed in
                         ('touch "$R/early-locked"; sleep 0.3; [ $(wc -l < "$R/../../qs.runs") = 2 ] && rm "$R/early"', (2, False))):
            with tempfile.TemporaryDirectory() as d:
                self.assertEqual(self.curtain(d, qs), want, qs)

    def test_only_a_right_password_opens_it(self):
        e = read("system_files/usr/share/vertex/greeter/early.qml")
        self.assertEqual(re.findall(r".*root\.pass\(\).*", e), ["                root.pass();", '        function pass(): void { if (Quickshell.env("FACET_SMOKE") === "1") root.pass(); }'])
        self.assertIn("if (result === PamResult.Success) {\n                root.pass();", e)
        self.assertEqual(e.count("lock.locked = false"), 1)
        self.assertIn('config: "vertex-lock"', e)
        self.assertNotIn("FACET_SMOKE", read("system_files/usr/bin/vertex-niri-session") + read("system_files/usr/libexec/facet/start-session"))
        # what waits for the password
        n = read("system_files/usr/libexec/facet/niri-startup")
        self.assertLess(n.index('while [ -e "$RUN/early" ]'), n.index("pam_kwallet_init"))
        self.assertLess(n.index('while [ -e "$RUN/early" ]'), n.index("start vertex-session.target"))

    def test_the_wallet_gets_the_password_and_the_rest_goes_on(self):
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(d + "/run/facet")
            os.makedirs(d + "/share")
            open(d + "/run/facet/early", "w").close()
            with open(d + "/wallet", "w") as f:
                f.write("#!/bin/sh\ncat > %s/got\nexit 1\n" % d)
            os.chmod(d + "/wallet", 0o755)
            subprocess.run(["bash", self.LIB + "early-unlocked"], input="p w\n", text=True, check=True,
                           env=dict(os.environ, XDG_RUNTIME_DIR=d + "/run", ALLOY_WALLET_OPEN=d + "/wallet", VERTEX_ACCENT_SHARE=d + "/share"))
            with open(d + "/got") as f:
                self.assertEqual(f.read(), "p w\n")
            self.assertFalse(os.path.exists(d + "/run/facet/early"))
            self.assertTrue(os.listdir(d + "/share")[0].endswith(".early-ok"))


class BackToVertex(unittest.TestCase):
    """1.3.2: Alloy's sign-in settings don't go along to Vertex, which hasn't got its programs."""

    def go(self, d, shipped=True):
        for p, text in (("usr/share/facet/image-ref", "ghcr.io/me/alloy-os:stable\n"), ("etc/greetd/config.toml", "greeter-start\n[initial_session]\n")) + ((("usr/etc/greetd/config.toml", "plain\n"),) if shipped else ()):
            os.makedirs(os.path.dirname(os.path.join(d, p)), exist_ok=True)
            with open(os.path.join(d, p), "w") as f:
                f.write(text)
        os.makedirs(d + "/bin")
        for n, body in (("bootc", 'echo "$@" >> %s/log; cat %s/etc/greetd/config.toml >> %s/log' % (d, d, d)), ("systemctl", "exit 1"), ("pgrep", "exit 1")):
            with open(d + "/bin/" + n, "w") as f:
                f.write("#!/bin/sh\n" + body + "\n")
            os.chmod(d + "/bin/" + n, 0o755)
        r = subprocess.run(["bash", os.path.join(ROOT, "system_files/usr/libexec/facet/update"), "vertex"], capture_output=True, text=True,
                           env=dict(os.environ, PATH=d + "/bin:" + os.environ["PATH"], FACET_ROOT=d, FACET_PROGRESS_DIR=d + "/run", FACET_RETRY_WAITS="0"))
        with open(d + "/etc/greetd/config.toml") as f:
            return r.stdout, f.read(), open(d + "/log").read() if os.path.exists(d + "/log") else ""

    def test_the_sign_in_settings_are_plain_before_it_switches(self):
        with tempfile.TemporaryDirectory() as d:
            out, conf, log = self.go(d)
            self.assertIn('"ok": true', out)
            self.assertEqual(conf, "plain\n")
            self.assertTrue(log.rstrip().endswith("switch --progress-fd 3 ghcr.io/me/facet-os:stable\nplain"), log)

    def test_it_does_not_switch_if_that_fails(self):
        with tempfile.TemporaryDirectory() as d:
            out, conf, log = self.go(d, shipped=False)
            self.assertIn('"ok": false', out)
            self.assertEqual(log, "")


class TidyStart(unittest.TestCase):
    """1.4: the technical apps are behind "Tools" in Start."""
    def setUp(self):
        q = os.path.join(ROOT, "system_files/usr/share/vertex/quickshell/facet/")
        self.apps, self.sheet, self.start = (open(q + n).read() for n in ("Apps.qml", "StartSheet.qml", "Launcher.qml"))

    def names(self, prop):
        return json.loads(re.search(prop + r": (\[.*?\])", self.apps, re.S).group(1))

    def test_everyday_apps_are_not_tools(self):
        names, starts = self.names("toolNames"), self.names("toolStarts")
        self.assertEqual(names, [n.lower() for n in names])       # they are compared in lower case
        for n in ("steam", "steam big picture mode", "lutris", "files", "store", "konsole", "task manager", "alloy updates", "alloy browser", "alloy mail", "night drive", "discord"):
            self.assertNotIn(n, names)
            self.assertFalse(any(n.startswith(s) for s in starts), n)
        self.assertIn("bazaar", names)

    def test_typing_still_finds_them(self):
        self.assertNotIn("isTool", re.search(r"function search\(query\).*", self.apps).group(0))

    def test_enter_on_tools_opens_them(self):
        self.assertIn('query === "" && i === view.toolsIndex', self.start)
        self.assertIn("view.tools = false;", self.start)          # Start opens on your apps


if __name__ == "__main__":
    unittest.main()
