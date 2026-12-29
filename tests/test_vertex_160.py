"""1.6.0 checks that need no PC: the Alloy OS rename (nothing on screen still
says "Facet", internals untouched so updates keep working), the new logo, the
welcome splash, the folder icons, the taskbar clock/weather wiring and Alloy
Write's start-menu entry.
"""
import json
import os
import re
import subprocess
import unittest
from xml.etree import ElementTree as ET

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SF = os.path.join(ROOT, "system_files")
QS = os.path.join(SF, "usr/share/vertex/quickshell")


def read(p):
    with open(os.path.join(ROOT, p), encoding="utf-8") as f:
        return f.read()


def files(top, exts=None):
    for d, _, fs in os.walk(os.path.join(ROOT, top)):
        for f in fs:
            if exts is None or f.endswith(exts):
                yield os.path.join(d, f)


# "Facet" as a word, outside comments, in something a person sees.
WORD = re.compile(r'(?<![/\w=.-])Facet(?![/\w-])')


class Rename(unittest.TestCase):
    def test_no_facet_on_screen_in_qml(self):
        bad = []
        props = re.compile(r'^\s*(text|title|label|detail|body|blurb|placeholder|action|value|tip|name)\s*:|"label":|label:|blurb:|body:')
        for p in files("system_files/usr/share/vertex/quickshell", (".qml",)):
            for n, line in enumerate(open(p, encoding="utf-8"), 1):
                code = line.split("//")[0] if "://" not in line else line
                if props.search(code) and WORD.search(code):
                    bad.append("%s:%d: %s" % (os.path.relpath(p, ROOT), n, line.strip()))
        self.assertEqual(bad, [])

    def test_no_facet_in_menus_notifications_installer(self):
        bad = []
        targets = list(files("system_files/usr/share/applications", (".desktop",))) + \
            list(files("system_files/etc/xdg/autostart", (".desktop",))) + \
            list(files("system_files/usr/share/polkit-1", (".policy",))) + \
            [os.path.join(ROOT, p) for p in ("installer/iso.yaml", "installer/system_files/shared/usr/bin/on_gui_login.sh",
                                             "installer/titanoboa_hook_postrootfs.sh", "Containerfile")]
        for p in targets:
            for n, line in enumerate(open(p, encoding="utf-8"), 1):
                if line.lstrip().startswith("#") or "CDLABEL" in line or line.startswith("label:"):
                    continue
                if WORD.search(line) or "Name=Facet" in line:
                    bad.append("%s:%d: %s" % (os.path.relpath(p, ROOT), n, line.strip()))
        for p in list(files("system_files/usr/bin")) + list(files("system_files/usr/libexec/facet")):
            for n, line in enumerate(open(p, encoding="utf-8", errors="replace"), 1):
                if re.search(r'notify(-send|_notify)?\b.*\bFacet\b', line) and not line.lstrip().startswith("#"):
                    bad.append("%s:%d: %s" % (os.path.relpath(p, ROOT), n, line.strip()))
        self.assertEqual(bad, [])

    def test_os_name_and_boot_menu(self):
        self.assertIn('PRETTY_NAME=\\"Alloy OS ${FACET_VERSION}\\"', read("build_files/build.sh"))
        self.assertIn('NAME="Alloy OS"', read("installer/titanoboa_hook_postrootfs.sh"))

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_internals_unchanged(self):
        """Updates keep coming from the same place, with the same names."""
        wf = read(".github/workflows/build.yml")
        self.assertIn("- name: facet-os\n", wf)
        self.assertIn("- name: facet-os-live\n", wf)
        self.assertIn("Theme Facet", read("system_files/usr/bin/facet-files-look"))
        self.assertTrue(os.path.isfile(os.path.join(SF, "usr/share/icons/Facet/index.theme")))
        self.assertIn("Name=Vertex", read("system_files/usr/share/icons/Facet/index.theme"))
        self.assertIn('grep -q "Facet OS" "$GRUBDIR/custom.cfg"', read("system_files/usr/libexec/facet/boot-setup"))
        for p in ("usr/bin/facet-update", "usr/bin/facet-session", "usr/libexec/facet/firstlogin", "usr/share/facet/mimeapps-facet.list"):
            self.assertTrue(os.path.isfile(os.path.join(SF, p)), p)
        self.assertTrue(os.path.isdir(os.path.join(QS, "facet")))

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_changelog_history_kept(self):
        log = read("CHANGELOG.md")
        self.assertIn("## 1.5.0", log)
        self.assertIn("Facet Mail", log)     # old entries keep their old name


class Logo(unittest.TestCase):
    FACETS = [("#a48dfb", "4,10 18,10 32,36"), ("#8b5cf6", "4,10 32,36 32,58"), ("#8fb0ff", "60,10 46,10 32,36"),
              ("#5b8cff", "60,10 32,36 32,58"), ("#6d95ff", "23,10 41,10 32,26")]

    @unittest.skip("Vertex's own mark; Alloy's is in test_640.py")
    def test_app_icon_is_the_chevron(self):
        svg = ET.parse(os.path.join(SF, "usr/share/icons/hicolor/scalable/apps/facet.svg")).getroot()
        got = [(p.get("fill"), p.get("points")) for p in svg]
        self.assertEqual(got, self.FACETS)

    @unittest.skip("Vertex's own look; Alloy's is in test_alloy.py")
    def test_shell_logo_builds_the_same_five_facets(self):
        q = read("system_files/usr/share/vertex/quickshell/facet/FacetLogo.qml")
        # 3.1.0: same shape; the colours follow the accent (Alloy blue-violet by default)
        tokens = {"#a48dfb": "accentLight2", "#8b5cf6": "accent2", "#8fb0ff": "accentLight",
                  "#5b8cff": "accent", "#6d95ff": "accentMid"}
        theme = read("system_files/usr/share/vertex/quickshell/facet/Theme.qml")
        for col, pts in self.FACETS:
            self.assertIn('[Theme.%s.toString(), %s]' % (tokens[col], ", ".join(pts.replace(",", " ").split())), q)
            self.assertIn(col, theme)
        self.assertIn("progress * n - i", q)
        self.assertNotIn("60 * i - 90", q)     # the old hexagon is gone

    @unittest.skip("Vertex's own mark; Alloy's is in test_640.py")
    def test_tools_make_the_same_logo(self):
        src = read("tools/make_assets.py")
        self.assertIn('("#6d95ff", [(23, 10), (41, 10), (32, 26)])', src)
        self.assertTrue(os.path.getsize(os.path.join(SF, "usr/share/plymouth/themes/facet/logo.png")) > 500)


class Splash(unittest.TestCase):
    def test_no_splash_no_sound(self):
        """3.0.1 (Greg): no "Welcome, Greg" splash and no start-up sound. 4.5: the code for it is gone too."""
        self.assertFalse(os.path.exists(os.path.join(SF, "usr/share/vertex/quickshell/facet/Splash.qml")))
        self.assertNotIn("Splash", read("system_files/usr/share/vertex/quickshell/facet/shell.qml"))
        sess = read("system_files/usr/bin/facet-session")
        self.assertNotIn("splash", sess.lower())
        self.assertNotIn("pw-play", sess)


class Folders(unittest.TestCase):
    PLACES = os.path.join(SF, "usr/share/icons/Facet/scalable/places")

    @unittest.skip("Vertex's folders; Alloy has its own (tools/make_alloy_icons.py)")
    def test_vertex_folders(self):
        for name in ("folder", "folder-open", "user-home", "user-desktop", "folder-download", "folder-documents",
                     "folder-pictures", "folder-videos", "folder-music", "folder-games", "inode-directory"):
            src = open(os.path.join(self.PLACES, name + ".svg")).read()
            ET.fromstring(src)                              # valid SVG
            self.assertNotIn("#1a2546", src, name)          # not the 1.3.4 folder
            self.assertNotIn("linearGradient", src, name)   # flat facets
            for c in ("#a48dfb", "#6d95ff", "#5b8cff", "#8b5cf6"):
                self.assertIn(c, src, name)
            if name not in ("folder", "folder-open", "inode-directory"):
                self.assertIn('stroke="#ffffff"', src, name)    # its white symbol
        # the generator makes exactly what's committed
        out = subprocess.run(["python3", "-c", "import runpy,sys; sys.argv=['x','/nonexistent']; g=runpy.run_path('tools/make_folders.py', run_name='lib'); "
                              "import json; print(json.dumps({n: g['icon'](n) for n in g['GLYPHS']}))"],
                             cwd=ROOT, capture_output=True, text=True, check=True).stdout
        for n, svg in json.loads(out).items():
            self.assertEqual(open(os.path.join(self.PLACES, n + ".svg")).read(), svg, n)
        theme = read("system_files/usr/share/icons/Facet/index.theme")
        self.assertIn("MinSize=16", theme)
        self.assertIn("Inherits=breeze-dark", theme)


class TaskbarAndSettings(unittest.TestCase):
    def test_wiring(self):
        tb = read("system_files/usr/share/vertex/quickshell/facet/Taskbar.qml")
        self.assertIn("Ui.toggleWeather()", tb)
        self.assertIn("Ui.toggleCalendar()", tb)
        self.assertIn('"tnum": 1', tb)                 # digits that don't jiggle
        self.assertIn('"h:mm AP"', read("system_files/usr/share/vertex/quickshell/facet/Theme.qml"))  # 12-hour clock by default (3.5.0: Theme.timeFormat)
        self.assertIn("Weather.enabled && (Weather.storm !== null || (Weather.has", tb)
        shell = read("system_files/usr/share/vertex/quickshell/facet/shell.qml")
        self.assertIn("WeatherFlyout {}", shell)
        self.assertIn("CalendarFlyout {}", shell)
        menus = read("system_files/usr/share/vertex/quickshell/facet/Menus.qml")
        self.assertIn('label: "Show weather"', menus)
        self.assertIn('label: "Open calendar"', menus)
        sw = read("system_files/usr/share/vertex/quickshell/facet/SettingsWindow.qml")
        self.assertIn('id: "weather"', sw)
        smoke = read("tests/smoke-shell.sh")
        self.assertIn("weather", smoke)
        self.assertIn("calendar", smoke)
        self.assertIn("facet-write", smoke)
        for line in smoke.splitlines():
            if line.strip().startswith("for pg in"):
                self.assertIn("weather", line)


class Write(unittest.TestCase):
    def test_start_menu_entry(self):
        d = read("system_files/usr/share/applications/facet-write.desktop")
        self.assertIn("Name=Alloy Write", d)
        self.assertNotIn("WordPad", d.split("Keywords=")[0])     # not Microsoft's name as ours
        kw = d.split("Keywords=")[1].splitlines()[0].lower().split(";")
        for k in ("wordpad", "write", "word"):
            self.assertIn(k, kw)
        for m in ("application/rtf", "text/plain", "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
                  "application/vnd.oasis.opendocument.text"):
            self.assertIn(m, d)
        apps = read("system_files/usr/share/facet/mimeapps-facet.list")
        self.assertIn("application/rtf=facet-write.desktop", apps)
        self.assertIn("text/plain=facet-write.desktop", apps)
        self.assertNotIn("wordprocessingml.document=facet-write", apps)    # .docx stays your choice

    def test_search_finds_it(self):
        logic = os.path.join(QS, "facet/lib/logic.js")
        js = ("const fs=require('fs');const src=fs.readFileSync(%r,'utf8').replace('.pragma library','');"
              "eval(src+';globalThis.rank=rank;');"
              "const apps=[{name:'Alloy Write',generic:'Word processor',keywords:['wordpad','write','word','document'],comment:'Write letters'},"
              "{name:'Alloy Mail',generic:'Email',keywords:['mail'],comment:''},{name:'Konsole',generic:'Terminal',keywords:['terminal','shell'],comment:''},"
              "{name:'Steam',generic:'Games',keywords:['games'],comment:''}];"
              "console.log(JSON.stringify(['wordpad','word','write'].map(q=>rank(apps,q)[0].name)));") % logic
        out = subprocess.run(["node", "-e", js], capture_output=True, text=True, check=True).stdout
        self.assertEqual(json.loads(out), ["Alloy Write"] * 3)

    def test_app_files(self):
        for p in ("usr/share/vertex/quickshell/facet-write/shell.qml", "usr/share/vertex/quickshell/facet-write/Write.qml",
                  "usr/bin/facet-write", "usr/libexec/facet/write.py", "usr/share/icons/hicolor/scalable/apps/facet-write.svg"):
            self.assertTrue(os.path.isfile(os.path.join(SF, p)), p)
        q = read("system_files/usr/share/vertex/quickshell/facet-write/Write.qml")
        for key in ("Ctrl+B", "Ctrl+I", "Ctrl+U", "Ctrl+S", "Ctrl+O", "Ctrl+P", "Ctrl+F", "Ctrl+H", "Ctrl+E", "F5"):
            self.assertIn('sequence: "%s"' % key, q)
        self.assertIn('"autosave", "save"', q)
        self.assertNotIn("Ui.", q)     # not in the shell, so no shell singletons
        b = read("build_files/build.sh")
        self.assertIn("/usr/share/vertex/quickshell/facet-write/$f.qml", b)


if __name__ == "__main__":
    unittest.main()
