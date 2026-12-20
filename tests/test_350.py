"""Vertex 3.5.0: the new Settings pages (facet-system) and what they change."""
import json, os, subprocess, sys, tempfile, unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SF = os.path.join(ROOT, "system_files")
TOOL = os.path.join(SF, "usr/bin/facet-system")
QML = os.path.join(SF, "usr/share/vertex/quickshell/facet")


def read(*p):
    with open(os.path.join(*p)) as f:
        return f.read()


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.bin = os.path.join(self.tmp, "bin")
        os.makedirs(self.bin)
        self.log = os.path.join(self.tmp, "calls.log")
        self.env = dict(os.environ, HOME=self.tmp, XDG_STATE_HOME=os.path.join(self.tmp, "state"),
                        XDG_CONFIG_HOME=os.path.join(self.tmp, "config"), XDG_DATA_DIRS=os.path.join(self.tmp, "share"),
                        PATH=self.bin + ":" + os.environ["PATH"], FACET_SYSTEM_TEST="1",
                        FACET_NIRI_CONFIG=os.path.join(self.bin, "niri-config"))
        self.fake("niri-config", "")

    def fake(self, name, body):
        p = os.path.join(self.bin, name)
        with open(p, "w") as f:
            f.write('#!/bin/sh\necho "%s $*" >> "%s"\n%s\n' % (name, self.log, body))
        os.chmod(p, 0o755)

    def run_tool(self, *args):
        p = subprocess.run([sys.executable, TOOL, *args], capture_output=True, text=True, env=self.env)
        return p.returncode, p.stdout

    def calls(self):
        try:
            return open(self.log).read()
        except OSError:
            return ""

    def state(self, name):
        return open(os.path.join(self.tmp, "state", "facet", name)).read().strip()


class Bluetooth(Base):
    def test_devices(self):
        self.fake("bluetoothctl", r'''case "$1" in
show) echo "Controller AA:AA:AA:AA:AA:AA"; echo "	Powered: yes" ;;
devices) if [ "$2" = Paired ]; then echo "Device 11:22:33:44:55:66 Buds"; echo "Device 11:22:33:44:55:77 Pad"; else echo "Device 11:22:33:44:55:66 Buds"; echo "Device 99:88:77:66:55:44 Speaker"; echo "Device 12:34:56:78:9A:BC 12-34-56-78-9A-BC"; fi ;;
info) if [ "$2" = 11:22:33:44:55:77 ]; then echo "	Alias: Xbox Controller"; echo "	Connected: yes"; echo "	Battery Percentage: 0x50 (80)"; else echo "	Alias: Buds"; echo "	Connected: no"; echo "	Paired: yes"; fi ;;
esac''')
        code, out = self.run_tool("bluetooth")
        d = json.loads(out)
        self.assertTrue(d["available"] and d["powered"])
        self.assertEqual(d["devices"][0]["name"], "Xbox Controller")      # connected first
        self.assertEqual(d["devices"][0]["battery"], "80")
        code, out = self.run_tool("bluetooth", "scan")
        self.assertEqual([x["name"] for x in json.loads(out)], ["Speaker"])
        self.assertEqual(self.run_tool("bluetooth", "pair", "11:22:33:44:55:66")[0], 0)
        self.assertIn("bluetoothctl trust 11:22:33:44:55:66", self.calls())
        self.assertEqual(self.run_tool("bluetooth", "forget", "x; rm -rf ~")[0], 2)

    def test_no_bluetooth(self):
        self.fake("bluetoothctl", "exit 1")
        self.assertFalse(json.loads(self.run_tool("bluetooth")[1])["available"])


class Apps(Base):
    def setUp(self):
        super().setUp()
        apps = os.path.join(self.tmp, "share", "applications")
        os.makedirs(apps)
        for n, name, mime in (("google-chrome.desktop", "Google Chrome", "text/html;x-scheme-handler/http;x-scheme-handler/https;"),
                              ("vertex-browser.desktop", "Vertex Browser", "x-scheme-handler/http;"),
                              ("vlc.desktop", "VLC", "video/mp4;audio/mpeg;"),
                              ("hidden.desktop", "Hidden", "x-scheme-handler/http;")):
            with open(os.path.join(apps, n), "w") as f:
                f.write("[Desktop Entry]\nType=Application\nName=%s\nMimeType=%s\n%s" % (name, mime, "NoDisplay=true\n" if n == "hidden.desktop" else ""))
        self.fake("xdg-mime", "")
        self.fake("xdg-settings", "")

    def test_list_and_set(self):
        d = {k["kind"]: k for k in json.loads(self.run_tool("apps")[1])}
        self.assertEqual([c["name"] for c in d["browser"]["choices"]], ["Google Chrome", "Vertex Browser"])
        self.assertEqual([c["name"] for c in d["video"]["choices"]], ["VLC"])
        self.assertEqual(self.run_tool("apps", "set", "browser", "google-chrome.desktop")[0], 0)
        ma = read(self.tmp, "config", "mimeapps.list")
        self.assertIn("x-scheme-handler/https=google-chrome.desktop;", ma)
        d = {k["kind"]: k for k in json.loads(self.run_tool("apps")[1])}
        self.assertEqual(d["browser"]["currentName"], "Google Chrome")
        # changing again replaces, keeps other kinds
        self.run_tool("apps", "set", "music", "vlc.desktop")
        self.run_tool("apps", "set", "browser", "vertex-browser.desktop")
        ma = read(self.tmp, "config", "mimeapps.list")
        self.assertEqual(ma.count("x-scheme-handler/http=") , 2)          # Default + Added, once each
        self.assertIn("audio/mpeg=vlc.desktop;", ma)
        self.assertEqual(self.run_tool("apps", "set", "browser", "nope.desktop")[0], 2)


class Keyboard(Base):
    def test_layout_repeat_numlock(self):
        lst = os.path.join(self.tmp, "evdev.lst")
        open(lst, "w").write("! model\n  pc105 Generic\n\n! layout\n  us              English (US)\n  ca              French (Canada)\n  fr              French\n\n! variant\n")
        self.env["FACET_XKB_LIST"] = lst
        self.assertEqual([l["id"] for l in json.loads(self.run_tool("keyboard", "layouts", "french")[1])], ["ca", "fr"])
        self.assertEqual(json.loads(self.run_tool("keyboard")[1]), {"layout": "us", "delay": 600, "rate": 25, "numlock": True})
        self.run_tool("keyboard", "layout", "ca(fr)")
        self.run_tool("keyboard", "repeat", "400", "40")
        self.run_tool("keyboard", "numlock", "off")
        self.assertEqual(json.loads(self.run_tool("keyboard")[1]), {"layout": "ca(fr)", "delay": 400, "rate": 40, "numlock": False})
        self.assertEqual(self.calls().count("niri-config"), 3)
        self.assertEqual(self.run_tool("keyboard", "layout", '"; evil')[0], 2)
        self.assertEqual(self.run_tool("keyboard", "repeat", "10", "999")[0], 2)

    def test_niri_config_uses_them(self):
        st = os.path.join(self.tmp, "state", "facet")
        os.makedirs(st, exist_ok=True)
        for n, v in (("kb-layout", "ca(fr)"), ("kb-repeat", "400 40"), ("kb-numlock", "off"), ("cursor-size", "48")):
            open(os.path.join(st, n), "w").write(v + "\n")
        fake = os.path.join(self.bin, "niri")
        open(fake, "w").write("#!/bin/sh\nexit 0\n")
        os.chmod(fake, 0o755)
        src = read(SF, "usr/libexec/facet/niri-config").replace("SYS=/usr/share/vertex/niri/config.kdl", "SYS=" + os.path.join(SF, "usr/share/vertex/niri/config.kdl"))
        subprocess.run(["bash", "-c", src], env=dict(self.env, VERTEX_NIRI=fake), check=True)
        out = read(self.tmp, "config", "vertex", "niri.kdl")
        self.assertIn('xkb { layout "ca"; variant "fr"; }', out)
        self.assertIn("repeat-delay 400", out)
        self.assertIn("repeat-rate 40", out)
        self.assertNotRegex(out, r"(?m)^\s*numlock$")
        self.assertIn("xcursor-size 48", out)


class TimeAndRest(Base):
    def test_time(self):
        self.fake("timedatectl", '''case "$1" in show) echo Timezone=America/Halifax; echo NTP=yes ;; list-timezones) printf 'America/Halifax\\nAmerica/Toronto\\nEurope/Paris\\n' ;; esac''')
        self.assertEqual(json.loads(self.run_tool("time")[1]), {"zone": "America/Halifax", "auto": True, "clock24": False})
        self.assertEqual([z["name"] for z in json.loads(self.run_tool("time", "zones", "tor")[1])], ["Toronto"])
        self.run_tool("time", "zone", "America/Toronto")
        self.assertIn("timedatectl set-timezone America/Toronto", self.calls())
        self.run_tool("time", "clock24", "on")
        self.assertTrue(json.loads(self.run_tool("time")[1])["clock24"])
        self.run_tool("time", "clock24", "off")
        self.assertFalse(os.path.exists(os.path.join(self.tmp, "state", "facet", "clock24")))
        self.assertEqual(self.run_tool("time", "zone", "../../etc/passwd")[0], 2)

    def test_printers(self):
        self.fake("lpstat", '''echo "printer HP_Envy is idle.  enabled since Sat"; echo "printer Old disabled since Fri -"; echo "system default destination: HP_Envy"''')
        self.fake("lpoptions", "")
        d = json.loads(self.run_tool("printers")[1])
        self.assertEqual(d["printers"], [{"name": "HP_Envy", "default": True, "state": "ready"}, {"name": "Old", "default": False, "state": "off"}])
        self.run_tool("printers", "default", "Old")
        self.assertIn("lpoptions -d Old", self.calls())

    def test_access(self):
        self.fake("kwriteconfig6", "")
        self.fake("gsettings", "")
        self.run_tool("access", "text", "large")
        self.run_tool("access", "cursor", "48")
        self.assertEqual(json.loads(self.run_tool("access")[1]), {"text": "large", "cursor": 48})
        self.assertIn("text-scaling-factor 1.2", self.calls())
        self.assertIn("Noto Sans,12", self.calls())

    def test_notify(self):
        st = os.path.join(self.tmp, "state", "facet")
        os.makedirs(st, exist_ok=True)
        open(os.path.join(st, "notify-apps"), "w").write("Discord\nSteam\n")
        self.run_tool("notify", "Discord", "off")
        d = json.loads(self.run_tool("notify")[1])
        self.assertEqual(d["apps"], [{"name": "Discord", "on": False}, {"name": "Steam", "on": True}])
        self.assertEqual(self.state("notify-muted"), "Discord")
        self.run_tool("notify", "Discord", "on")
        self.assertFalse(os.path.exists(os.path.join(st, "notify-muted")))


class Wiring(unittest.TestCase):
    def test_pages(self):
        w = read(QML, "SettingsWindow.qml")
        for pid, sec in (("bluetooth", "BluetoothSection"), ("keyboard", "KeyboardSection"), ("apps", "AppsSection"),
                         ("notify", "NotifySection"), ("printers", "PrintersSection"), ("time", "TimeSection"), ("access", "AccessSection")):
            self.assertIn('id: "%s"' % pid, w)
            self.assertIn(sec + " {", w)
            self.assertTrue(os.path.exists(os.path.join(QML, sec + ".qml")))
        self.assertIn("Theme.timeFormat", read(QML, "Taskbar.qml"))
        self.assertIn("clock24: Theme.clock24", read(QML, "LockScreen.qml"))
        self.assertIn("notify-muted", read(QML, "Notifications.qml"))


if __name__ == "__main__":
    unittest.main()
