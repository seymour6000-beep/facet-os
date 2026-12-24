#!/usr/bin/env python3
"""Vertex OS 4.2.0: Settings > Mouse, Startup apps and Backup; the emoji picker;
copy, paste and drag between Files windows; USB sticks and Eject."""
import importlib.machinery
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SF = os.path.join(ROOT, "system_files")
LIB = os.path.join(SF, "usr/libexec/facet")
BIN = os.path.join(SF, "usr/bin")
QS = os.path.join(SF, "usr/share/vertex/quickshell")


def read(*p):
    with open(os.path.join(*p), encoding="utf-8") as f:
        return f.read()


def load(name, path):
    loader = importlib.machinery.SourceFileLoader(name, path)
    m = importlib.util.module_from_spec(importlib.util.spec_from_loader(name, loader))
    loader.exec_module(m)
    return m


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = os.path.realpath(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.bin = os.path.join(self.tmp, "bin")
        self.log = os.path.join(self.tmp, "calls.log")
        self.st = os.path.join(self.tmp, "state/facet")
        for d in (self.bin, self.st, os.path.join(self.tmp, "run"), os.path.join(self.tmp, "share/applications"), os.path.join(self.tmp, "xdg/autostart")):
            os.makedirs(d)
        self.env = dict(os.environ, HOME=self.tmp, XDG_STATE_HOME=os.path.join(self.tmp, "state"), XDG_CONFIG_HOME=os.path.join(self.tmp, "config"),
                        XDG_CONFIG_DIRS=os.path.join(self.tmp, "xdg"), XDG_DATA_DIRS=os.path.join(self.tmp, "share"), XDG_RUNTIME_DIR=os.path.join(self.tmp, "run"),
                        PATH=self.bin + ":" + os.environ["PATH"], FACET_SYSTEM_TEST="1", FACET_NIRI_CONFIG=os.path.join(self.bin, "niri-config"), USER="greg")
        self.fake("niri-config", "")
        self.fake("systemctl", "")

    def fake(self, name, body):
        p = os.path.join(self.bin, name)
        with open(p, "w") as f:
            f.write('#!/bin/bash\necho "%s $*" >> "%s"\n%s\n' % (name, self.log, body))
        os.chmod(p, 0o755)

    def calls(self):
        return read(self.log) if os.path.exists(self.log) else ""

    def py(self, tool, *args):
        r = subprocess.run([sys.executable, "-I", tool, *args], capture_output=True, text=True, env=self.env)
        return (json.loads(r.stdout) if r.stdout.strip() else None), r.returncode

    def system(self, *a):
        return self.py(os.path.join(BIN, "facet-system"), *a)

    def app(self, name, title, cmd, extra=""):
        with open(os.path.join(self.tmp, "share/applications", name), "w") as f:
            f.write("[Desktop Entry]\nType=Application\nName=%s\nExec=%s\nIcon=x\n%s\n[Desktop Action a]\nExec=other\n" % (title, cmd, extra))


class Mouse(Base):
    def test_values(self):
        self.assertEqual(self.system("mouse")[0], {"speed": 0, "scroll": 100, "left": False})
        for a in (("speed", "35"), ("scroll", "150"), ("buttons", "left")):
            self.assertEqual(self.system("mouse", *a)[1], 0)
        self.assertEqual(self.system("mouse")[0], {"speed": 35, "scroll": 150, "left": True})
        for a in (("speed", "101"), ("speed", "-101"), ("scroll", "0"), ("scroll", "24"), ("scroll", "500"), ("buttons", "both"), ("speed", "5; rm")):
            self.assertEqual(self.system("mouse", *a)[1], 2, a)
        self.assertEqual(self.system("mouse")[0]["speed"], 35)

    def config(self, speed=None, scroll=None, buttons=None, kb=None):
        for n, v in (("mouse-speed", speed), ("mouse-scroll", scroll), ("mouse-buttons", buttons), ("kb-repeat", kb)):
            p = os.path.join(self.st, n)
            if v is None:
                if os.path.exists(p):
                    os.remove(p)
            else:
                with open(p, "w") as f:
                    f.write(v + "\n")
        self.fake("niri", "exit 0")
        sh = read(LIB, "niri-config").replace("/usr/share/vertex/niri/config.kdl", os.path.join(SF, "usr/share/vertex/niri/config.kdl"))
        r = subprocess.run(["bash", "-c", sh], env=self.env, capture_output=True, text=True)
        self.assertEqual(r.stderr, "")
        return re.search(r"^    mouse \{\n(.*?)^    \}", read(self.tmp, "config/vertex/niri.kdl"), re.S | re.M).group(1)

    def test_niri_settings(self):
        plain = '        accel-profile "flat"\n'
        self.assertEqual(self.config(), plain)                         # nothing changes unless you change it
        self.assertEqual(self.config("0", "100", "right"), plain)
        self.assertEqual(self.config("35", "250", "left"), "        accel-speed 0.35\n        scroll-factor 2.50\n        left-handed\n" + plain)
        self.assertEqual(self.config("-7", "25"), "        accel-speed -0.07\n        scroll-factor 0.25\n" + plain)
        self.assertEqual(self.config("-100", "400"), "        accel-speed -1.00\n        scroll-factor 4.00\n" + plain)
        self.assertEqual(self.config("-08"), "        accel-speed -0.08\n" + plain)
        for bad in ("x", "999", "1e5", '0.5"; spawn "x'):
            self.assertEqual(self.config(bad, bad, bad), plain, bad)
        # together with key repeat, each in its own place
        self.assertIn("accel-speed 0.10", self.config("10", kb="400 40"))
        self.assertIn("repeat-delay 400", read(self.tmp, "config/vertex/niri.kdl"))


class Startup(Base):
    def setUp(self):
        super().setUp()
        self.app("steam.desktop", "Steam", "/usr/bin/steam %U")
        self.app("com.discordapp.Discord.desktop", "Discord", "/usr/bin/flatpak run --file-forwarding com.discordapp.Discord @@u %U @@")
        self.app("google-chrome.desktop", "Google Chrome", "/usr/bin/google-chrome %U")
        self.app("hidden.desktop", "Hidden", "x", "NoDisplay=true")
        self.mine = os.path.join(self.tmp, "config/autostart")

    def entry(self, name):
        return read(self.mine, name)

    def test_add_and_turn_off(self):
        d = self.system("startup")[0]
        self.assertEqual(d["apps"], [])
        self.assertEqual([a["name"] for a in d["more"]], ["Discord", "Steam"])         # never Chrome, never helpers
        self.assertEqual(self.system("startup", "steam.desktop", "on")[1], 0)
        self.assertIn("Exec=/usr/bin/steam -silent\n", self.entry("steam.desktop"))
        self.system("startup", "com.discordapp.Discord.desktop", "on")
        self.assertIn("Exec=/usr/bin/flatpak run --file-forwarding com.discordapp.Discord --start-minimized\n", self.entry("com.discordapp.Discord.desktop"))
        self.assertIn("systemctl --user daemon-reload", self.calls())
        d = self.system("startup")[0]
        self.assertEqual([(a["name"], a["on"]) for a in d["apps"]], [("Discord", True), ("Steam", True)])
        self.assertEqual(d["more"], [])
        self.system("startup", "steam.desktop", "off")
        self.assertIn("Hidden=true", self.entry("steam.desktop"))
        self.assertEqual([a["on"] for a in self.system("startup")[0]["apps"]], [True, False])
        self.system("startup", "steam.desktop", "on")
        self.assertNotIn("Hidden", self.entry("steam.desktop"))
        self.assertEqual(self.entry("steam.desktop").count("Exec="), 1)

    def test_an_apps_own_entry_is_kept(self):
        os.makedirs(self.mine)
        text = "[Desktop Entry]\nName=My script\nExec=/home/greg/x.sh --a \"b c\"\nType=Application\n\n[Other]\nHidden=keep\n"
        with open(os.path.join(self.mine, "mine.desktop"), "w") as f:
            f.write(text)
        self.system("startup", "mine.desktop", "off")
        self.system("startup", "mine.desktop", "on")
        self.assertEqual(self.entry("mine.desktop"), text)

    def test_the_systems_apps(self):
        for n in ("steam.desktop", "portal-helper.desktop"):
            with open(os.path.join(self.tmp, "xdg/autostart", n), "w") as f:
                f.write("[Desktop Entry]\nType=Application\nName=%s\nExec=x\n" % n)
        d = self.system("startup")[0]
        self.assertEqual([(a["id"], a["on"]) for a in d["apps"]], [("steam.desktop", True)])        # helpers aren't shown
        self.system("startup", "steam.desktop", "off")
        self.assertEqual([a["on"] for a in self.system("startup")[0]["apps"]], [False])
        self.system("startup", "steam.desktop", "on")
        self.assertFalse(os.path.exists(os.path.join(self.mine, "steam.desktop")))
        self.assertEqual([a["on"] for a in self.system("startup")[0]["apps"]], [True])

    def test_refused(self):
        for bad in ("google-chrome.desktop", "chrome-abc-Default.desktop", "../../x.desktop", "nothere.desktop", "hidden", ""):
            self.assertNotEqual(self.system("startup", bad, "on")[1], 0, bad)
        self.assertFalse(os.path.exists(self.mine))

    def test_only_other_desktops(self):
        os.makedirs(self.mine)
        with open(os.path.join(self.mine, "kdeonly.desktop"), "w") as f:
            f.write("[Desktop Entry]\nType=Application\nName=K\nExec=k\nOnlyShowIn=KDE;\n")
        self.assertEqual(self.system("startup")[0]["apps"], [])

    def test_chrome_under_another_name(self):
        self.app("MyWebApp.desktop", "My web app", "/usr/bin/google-chrome --app=https://example.com")
        self.app("facet-shell.desktop", "Vertex Shell", "facet-session")
        self.assertEqual([a["id"] for a in self.system("startup")[0]["more"] if a["id"] in ("MyWebApp.desktop", "facet-shell.desktop")], [])
        self.assertNotEqual(self.system("startup", "MyWebApp.desktop", "on")[1], 0)
        self.assertFalse(os.path.exists(os.path.join(self.mine, "MyWebApp.desktop")))

    def test_chrome_still_held_back(self):
        s = read(LIB, "niri-startup")
        self.assertIn('/autostart/*hrome*.desktop; do', s)
        self.assertLess(s.index("*hrome*"), s.index("start vertex-session.target"))


class Backup(Base):
    """With the real helpers, in a made-up home."""
    def setUp(self):
        super().setUp()
        for n in ("facet-look", "facet-taskbar", "facet-settings", "facet-wallpaper", "facet-mouse", "facet-weather", "facet-system"):
            # the helpers source common.sh and call niri-config by full path: point both here
            t = read(BIN, n).replace("/usr/libexec/facet/common.sh", os.path.join(LIB, "common.sh")).replace("/usr/libexec/facet/niri-config", os.path.join(self.bin, "niri-config"))
            with open(os.path.join(self.bin, n), "w") as f:
                f.write(t)
            os.chmod(os.path.join(self.bin, n), 0o755)
        for n in ("facet-clips", "facet-overlay", "kwriteconfig6", "kreadconfig6", "gsettings", "nmcli", "balooctl6", "busctl", "xdg-mime", "sync"):
            self.fake(n, "true")
        self.app("steam.desktop", "Steam", "steam %U")
        self.env.update(FACET_LIB=self.bin, VERTEX_COMPOSITOR="niri", VERTEX_ACCENT_SHARE=os.path.join(self.tmp, "none"))
        self.usb = os.path.join(self.tmp, "usb/GREG")
        os.makedirs(self.usb)
        self.fake("files.py", "echo '%s'" % json.dumps([{"name": "This PC", "path": self.tmp, "eject": False}, {"name": "GREG", "path": self.usb, "eject": True, "readonly": False}]))
        self.fake("xdg-user-dir", "echo %s/Documents" % self.tmp)
        os.makedirs(os.path.join(self.tmp, "Documents"))

    def back(self, *a):
        return self.py(os.path.join(LIB, "backup.py"), *a)

    def tool(self, *a):
        r = subprocess.run([os.path.join(self.bin, a[0]), *a[1:]], env=self.env, capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, (a, r.stderr))
        return r.stdout.strip()

    PNG = bytes.fromhex("89504e470d0a1a0a0000000d4948445200000001000000010802000000907753de0000000c49444154789c63606060000000040001f61738550000000049454e44ae426082")

    def setup_mine(self):
        self.tool("facet-look", "accent", "ember")
        self.tool("facet-look", "corners", "gem")
        self.tool("facet-look", "taskbar", "islands")
        self.tool("facet-taskbar", "autohide", "on")
        self.tool("facet-settings", "set", "pins", "steam,browser")
        self.tool("facet-settings", "set", "screenoff", "30")
        self.tool("facet-settings", "set", "motion", "reduced")
        pic = os.path.join(self.tmp, "cabin.png")
        with open(pic, "wb") as f:
            f.write(self.PNG)
        self.tool("facet-wallpaper", "picture", pic)
        self.tool("facet-system", "keyboard", "layout", "ca")
        self.tool("facet-system", "mouse", "speed", "-20")
        self.tool("facet-system", "time", "clock24", "on")
        self.tool("facet-system", "notify", "Chrome news", "off")
        self.tool("facet-system", "startup", "steam.desktop", "on")
        self.tool("facet-weather", "set", "place", "Moncton", "New Brunswick", "Canada", "46.1", "-64.8")
        with open(os.path.join(self.st, "desktop-spots.json"), "w") as f:
            f.write('{"steam.desktop": [3, 2]}')
        # things that must never travel
        for n in ("github-token", "reports.json", "emoji-recent.json"):
            with open(os.path.join(self.st, n), "w") as f:
                f.write("TOPSECRET")

    def wipe(self):
        shutil.rmtree(self.st)
        shutil.rmtree(os.path.join(self.tmp, "config"), True)
        os.makedirs(self.st)

    def test_a_damaged_backup_hides_nothing_and_stops_nothing(self):
        import zipfile
        self.setup_mine()
        good = self.back("save")[0]["path"]
        raw = bytearray(open(good, "rb").read())
        with zipfile.ZipFile(good) as z:
            names = {i.filename: i for i in z.infolist()}
        def broken(name, member):
            b, i = bytearray(raw), names[member]
            at = i.header_offset + 30 + len(i.filename) + 4
            for k in range(at, min(at + 24, len(b))):
                b[k] ^= 0xFF
            p = os.path.join(os.path.dirname(good), name)
            open(p, "wb").write(b)
            return p
        settings = next(n for n in names if n.endswith(".json"))
        picture = next(n for n in names if not n.endswith(".json"))
        bad = broken("Bad" + os.path.splitext(good)[1], settings)
        found = self.back("list")
        self.assertEqual(found[1], 0)
        self.assertIn(good, [b["path"] for b in found[0]])
        self.assertIn("damaged", json.dumps(self.back("restore", bad)[0]))
        half = broken("Half" + os.path.splitext(good)[1], picture)
        self.wipe()
        r = self.back("restore", half)[0]
        self.assertTrue(r["ok"], r)
        self.assertEqual(r["skipped"], ["Your background picture"])
        self.assertEqual(self.system("mouse")[0]["speed"], -20)          # what comes after the picture is back too

    def test_round_trip_after_a_reinstall(self):
        self.setup_mine()
        self.assertEqual([p["name"] for p in self.back("places")[0]], ["Documents", "GREG"])
        r, _ = self.back("save", os.path.join(self.usb, "Vertex backups"))
        self.assertTrue(r["ok"], r)
        with zipfile.ZipFile(r["path"]) as z:
            self.assertEqual(sorted(z.namelist()), ["background.png", "settings.json"])
            raw = z.read("settings.json").decode()
        self.assertNotIn("TOPSECRET", raw)
        self.assertNotIn("Exec", raw)
        self.wipe()
        l = self.back("list")[0]
        self.assertEqual([(b["where"], b["path"]) for b in l], [("GREG", r["path"])])
        res, _ = self.back("restore", r["path"])
        self.assertTrue(res["ok"], res)
        self.assertEqual(res["skipped"], [])
        self.assertEqual(res["now"], {"corners": "gem", "motion": "reduced", "autohide": True})
        self.assertEqual(self.tool("facet-look", "accent", "status"), "ember")
        self.assertEqual(self.tool("facet-look", "taskbar", "status"), "islands")
        self.assertEqual(self.tool("facet-wallpaper", "current"), "own")
        self.assertEqual(open(read(self.st, "own-picture").strip(), "rb").read(), self.PNG)
        self.assertEqual(read(self.st, "pins").strip(), "steam,browser")
        self.assertEqual(read(self.st, "idle-screen").strip(), "30")
        self.assertEqual(json.loads(read(self.st, "desktop-spots.json")), {"steam.desktop": [3, 2]})
        self.assertEqual(self.system("keyboard")[0]["layout"], "ca")
        self.assertEqual(self.system("mouse")[0]["speed"], -20)
        self.assertTrue(json.loads(self.tool("facet-system", "time"))["clock24"])
        self.assertEqual(read(self.st, "notify-muted").strip(), "Chrome news")
        self.assertTrue(self.system("startup")[0]["apps"][0]["on"])
        self.assertEqual(json.loads(self.tool("facet-weather", "config"))["place"], "Moncton")
        # the settings from just before are kept, and bring the old look back
        undo = [b for b in self.back("list")[0] if b["name"] == res["undo"]][0]
        self.assertTrue(self.back("restore", undo["path"])[0]["ok"])
        self.assertEqual(self.tool("facet-look", "accent", "status"), "vertex")
        self.assertEqual(self.tool("facet-look", "corners", "status"), "halo")

    def craft(self, settings, extra=(), fmt=1):
        p = os.path.join(self.tmp, "Documents", "x.vertexbackup")
        with zipfile.ZipFile(p, "w") as z:
            z.writestr("settings.json", json.dumps({"format": fmt, "made": 1, "settings": settings}))
            for n, d in extra:
                z.writestr(n, d)
        return p

    def test_a_bad_file_can_do_nothing(self):
        evil = "x; touch %s/pwned" % self.tmp
        p = self.craft({"look": {"accent": evil, "corners": "--help", "taskbar": ["a"]}, "pins": evil, "background": "picture", "autohide": evil,
                        "switches": {"mouse": evil, "clips": 5, "nonsense": "on"}, "spots": {"../../x": [1, 1], "ok.txt": [1, 2], "b": ["a", 1], "c": [True, 1]},
                        "keyboard": {"layout": evil, "delay": 9999999, "rate": "a"}, "mouse": {"speed": 5000, "left": "yes"}, "muted": [evil * 9, 5, None],
                        "apps": {"browser": evil, "zzz": "a.desktop", "video": "gone.desktop"}, "startup": [{"id": "../evil.desktop", "name": "E"}, {"id": "gone.desktop", "name": "Gone"}, 7],
                        "weather": {"place": "A", "lat": 999, "lon": 0}, "access": 7, "clock24": "on"},
                       [("../../evil.txt", "x"), ("background.png", "not a picture"), ("background.sh", "x")])
        r, _ = self.back("restore", p)
        self.assertTrue(r["ok"], r)
        self.assertFalse(os.path.exists(os.path.join(self.tmp, "pwned")))
        self.assertFalse(os.path.exists(os.path.join(os.path.dirname(self.tmp), "evil.txt")))
        self.assertFalse(os.path.exists(os.path.join(self.tmp, "config/autostart")))
        self.assertEqual(json.loads(read(self.st, "desktop-spots.json")), {"ok.txt": [1, 2]})
        self.assertEqual(self.tool("facet-look", "accent", "status"), "vertex")
        self.assertEqual(self.tool("facet-wallpaper", "current"), "on")
        self.assertIn("Gone isn't installed, so it won't open at sign-in", r["skipped"])
        self.assertIn("Your background picture", r["skipped"])

    def test_not_a_backup(self):
        p = os.path.join(self.tmp, "Documents", "bad.vertexbackup")
        with open(p, "w") as f:
            f.write("hello")
        for q in (p, "/nowhere", self.craft({}, fmt=2), self.craft([])):
            r, code = self.back("restore", q)
            self.assertEqual((r["ok"], code), (False, 1))
        self.assertEqual(self.back("list")[0], [])
        self.assertEqual(os.listdir(self.st), [])                                    # nothing was changed

    def test_only_offered_places(self):
        self.assertFalse(self.back("save", "/etc")[0]["ok"])

    def test_two_in_one_minute(self):
        a, b = self.back("save")[0], self.back("save")[0]
        self.assertNotEqual(a["path"], b["path"])


class Emoji(Base):
    def setUp(self):
        super().setUp()
        self.env["FACET_EMOJI"] = os.path.join(SF, "usr/share/vertex/emoji.json")
        self.board = os.path.join(self.tmp, "board")
        self.fake("wl-copy", 'cat > "%s"' % self.board)
        self.fake("wl-paste", 'if [ "$1" = --list-types ]; then cat "%s/types"; else cat "%s"; fi' % (self.tmp, self.board))
        self.fake("wtype", 'cp "%s" "%s/pasted"' % (self.board, self.tmp))
        self.fake("niri", 'echo "{\\"app_id\\": \\"$(cat %s/app)\\"}"' % self.tmp)
        self.set("app", "org.kde.dolphin")
        self.set("types", "text/plain\nUTF8_STRING\n")
        self.set("board", "what I copied")

    def set(self, name, text):
        with open(os.path.join(self.tmp, name), "w") as f:
            f.write(text)

    def emoji(self, *a):
        return self.py(os.path.join(LIB, "emoji.py"), *a)

    def test_list(self):
        groups = json.load(open(self.env["FACET_EMOJI"], encoding="utf-8"))
        self.assertEqual(len(groups), 9)
        every = [i for g in groups for i in g["items"]]
        self.assertGreater(len(every), 1800)
        self.assertTrue(all(len(i) == 3 and i[0] and i[1] for i in every))
        self.assertEqual(len({i[0] for i in every}), len(every))

    def test_pastes_and_puts_your_clipboard_back(self):
        self.assertEqual(self.emoji("type", "🚚")[1], 0)
        self.assertEqual(read(self.tmp, "pasted"), "🚚")
        self.assertEqual(read(self.board), "what I copied")
        self.assertIn("wtype -M ctrl v -m ctrl\n", self.calls())
        self.emoji("type", "😂")
        self.emoji("type", "🚚")
        self.assertEqual(self.emoji("recent")[0], ["🚚", "😂"])

    def test_terminal(self):
        self.set("app", "org.gnome.Ptyxis")
        self.emoji("type", "🚚")
        self.assertIn("wtype -M ctrl -M shift v -m shift -m ctrl", self.calls())

    def test_a_password_isnt_read(self):
        self.set("types", "text/plain\nx-kde-passwordManagerHint\n")
        self.emoji("type", "🚚")
        self.assertEqual(self.calls().count("wl-paste"), 1)          # only asked what kind of thing it is

    def test_only_emoji(self):
        self.assertEqual(self.emoji("type", "rm -rf ~")[1], 2)
        self.assertNotIn("wtype", self.calls())

    def test_stays_out_of_the_clipboard_history(self):
        def store(t):
            subprocess.run([sys.executable, "-I", os.path.join(LIB, "clipboard.py"), "store", "text"], input=t.encode(), env=self.env, check=True)
        self.emoji("type", "🚚")
        store("🚚")
        self.assertEqual(self.py(os.path.join(LIB, "clipboard.py"), "list")[0], [])
        note = os.path.join(self.tmp, "run/facet/emoji-pasting")
        os.utime(note, (1, 1))
        store("later")
        self.assertEqual(len(self.py(os.path.join(LIB, "clipboard.py"), "list")[0]), 1)

    def test_key(self):
        self.assertIn('Mod+Period       hotkey-overlay-title="Emoji"', read(SF, "usr/share/vertex/niri/config.kdl"))
        self.assertIn("EmojiPanel {}", read(QS, "facet/shell.qml"))


def part(name, disk, tran=None, rm=False, mp=None, fs="exfat", label=None):
    return {"name": name, "path": "/dev/" + name, "pkname": disk, "type": "part", "tran": None, "fstype": fs, "label": label, "rm": rm, "size": 64 * 10**9, "mountpoints": [mp]}


def disk(name, tran, rm=False):
    return {"name": name, "path": "/dev/" + name, "pkname": None, "type": "disk", "tran": tran, "fstype": None, "label": None, "rm": rm, "size": 64 * 10**9, "mountpoints": [None]}


class Drives(unittest.TestCase):
    def setUp(self):
        self.f = load("files420", os.path.join(LIB, "files.py"))
        self.devs = [
            disk("nvme0n1", "nvme"), part("nvme0n1p3", "nvme0n1", fs="btrfs", mp="/sysroot"),
            disk("sda", "sata"), part("sda1", "sda", fs="ntfs", mp="/run/media/greg/Games", label="Games"),
            disk("sdb", "usb", True), part("sdb1", "sdb", rm=True, mp="/run/media/greg/MY STICK", label="MY STICK"), part("sdb2", "sdb", rm=True, mp="/run/media/greg/two", label="two"),
            disk("sdc", "usb"), part("sdc1", "sdc", mp="/run/media/greg/Big", label="Big"),
            disk("sdd", "usb", True), part("sdd1", "sdd", rm=True, label="CAMERA"),
            disk("sde", "usb"), part("sde1", "sde", fs="ext4", mp="/"), part("sde2", "sde", fs="ext4", mp="/run/media/greg/live")]
        self.f.block_devices = lambda: self.devs
        self.ran = []
        self.rc, self.err = 0, ""

        def udisks(*a):
            self.ran.append(" ".join(a))
            if a[0] == "unmount" and self.rc == 0:
                for d in self.devs:
                    if d["path"] == a[2]:
                        d["mountpoints"] = d["mountpoints"][1:] or [None]
            return subprocess.CompletedProcess(a, self.rc, "", self.err)
        self.f.udisks = udisks

    def eject(self, p):
        return self.f.eject(p)

    def refuses(self, p):
        import contextlib, io
        o = io.StringIO()
        with contextlib.redirect_stdout(o), self.assertRaises(SystemExit):
            self.f.eject(p)
        return json.loads(o.getvalue())["error"]

    def test_only_drives_you_can_unplug(self):
        self.assertEqual(sorted(self.f.usb_parts(self.devs)), ["/dev/sdb1", "/dev/sdb2", "/dev/sdc1", "/dev/sdd1"])

    def test_an_installer_stick_shows_once(self):
        whole = dict(disk("sdf", "usb", True), fstype="iso9660", label="VERTEX")
        self.assertEqual(list(self.f.usb_parts([whole])), ["/dev/sdf"])
        self.assertEqual(list(self.f.usb_parts([whole, part("sdf1", "sdf", rm=True, fs="iso9660")])), ["/dev/sdf1"])

    def test_built_in_drives_are_never_ejected(self):
        for p in ("/run/media/greg/Games", "/", "/sysroot", "/home/greg", "/run/media/greg/live", "/run/media/greg/MY STICK/folder"):
            self.assertIn("isn't a drive you can eject", self.refuses(p))
        self.assertEqual(self.ran, [])

    def test_a_stick_closes_every_part(self):
        self.assertEqual(self.eject("/run/media/greg/MY STICK"), {"ok": True})
        self.assertEqual(self.ran, ["unmount -b /dev/sdb1", "unmount -b /dev/sdb2"])            # and isn't powered off

    def test_a_usb_hard_drive_also_stops(self):
        self.eject("/run/media/greg/Big")
        self.assertEqual(self.ran, ["unmount -b /dev/sdc1", "power-off -b /dev/sdc"])

    def test_never_safe_while_a_part_is_open(self):
        big = next(d for d in self.devs if d["name"] == "sdc1")
        big["mountpoints"] = ["/run/media/greg/Big", "/run/media/greg/again"]                    # open in two places
        self.assertIn("still open", self.refuses("/run/media/greg/Big"))
        self.assertNotIn("power-off", " ".join(self.ran))
        self.devs += [part("sdb3", "sdb", rm=True, fs="crypto_LUKS"), dict(part("luks-1", "sdb3", mp="/run/media/greg/secret"), type="crypt")]
        self.assertIn("still open", self.refuses("/run/media/greg/MY STICK"))                    # a locked part you opened

    def test_built_in_even_if_it_says_removable(self):
        devs = [disk("sdg", "sata", True), part("sdg1", "sdg", rm=True, mp="/run/media/greg/Old")]
        self.assertEqual(self.f.usb_parts(devs), {})

    def test_still_in_use(self):
        self.rc, self.err = 1, "Error unmounting /dev/sdc1: target is busy"
        self.assertIn("still open", self.refuses("/run/media/greg/Big"))
        self.assertEqual(self.ran, ["unmount -b /dev/sdc1"])                                    # nothing forced, no power-off

    def test_plugged_in_but_not_open(self):
        d = [x for x in self.f.drives() if x.get("dev")]
        self.assertEqual([(x["name"], x["dev"], x["path"], x["eject"]) for x in d], [("CAMERA", "/dev/sdd1", "", False)])

    def test_mount_only_usb(self):
        import contextlib, io
        for dev in ("/dev/sda1", "/dev/nvme0n1p3", "/dev/sdz", "-h"):
            with contextlib.redirect_stdout(io.StringIO()), self.assertRaises(SystemExit):
                self.f.mount(dev)
        self.assertEqual(self.ran, [])

    def test_mount_names(self):
        self.assertEqual(self.f.unescape(r"/run/media/greg/MY\040ÉTÉ\134x"), "/run/media/greg/MY ÉTÉ\\x")


class Drop(Base):
    def test_what_can_be_dropped(self):
        a, b = os.path.join(self.tmp, "a"), os.path.join(self.tmp, "b")
        os.makedirs(os.path.join(a, "in"))
        os.makedirs(b)
        f = os.path.join(a, "x.txt")
        open(f, "w").close()
        drop = lambda *p: self.py(os.path.join(LIB, "files.py"), "drop", *p)[0]
        self.assertEqual(drop(b, f, f, a)["items"], [f, a])
        self.assertEqual(drop(a, f, a)["items"], [])                             # there already; into itself
        self.assertEqual(drop(os.path.join(a, "in"), a)["items"], [])
        self.assertEqual(drop(b, os.path.join(a, "gone"))["items"], [])
        self.assertFalse(drop(f, a)["ok"])                                       # not a folder
        self.assertTrue(os.path.exists(f) and not os.listdir(b))                 # and nothing was touched

    def test_window(self):
        w = read(QS, "facet-files/Files.qml")
        # a cut can be pasted once: off the shared list before the move starts
        self.assertLess(w.index("if (job.cut) setClip([], false);"), w.index("transfer(job.cut, job.paths, into || path);"))
        # a drop only ever asks; moving or copying starts from the answer
        body = w[w.index("function dropped("):w.index("// ---- USB sticks")]
        self.assertNotIn("transfer(", body)
        self.assertIn("win.dropAsk = {", body)
        self.assertIn('( umask 077; echo \'{}\' > "$run/files-clip.json" )', read(BIN, "facet-files"))


class Pages(unittest.TestCase):
    def test_settings(self):
        s = read(QS, "facet/SettingsWindow.qml")
        for page, section in (("mouse", "MouseSection"), ("startup", "StartupSection"), ("backup", "BackupSection")):
            self.assertIn('{ id: "%s",' % page, s)
            self.assertRegex(s, section + r' \{')
            self.assertRegex(s, r'\n        %s: "' % page)          # found by the search
        for i in ("mouse", "eject", "emoji", "startup"):
            self.assertTrue(os.path.isfile(os.path.join(SF, "usr/share/facet/icons", i + ".svg")))


if __name__ == "__main__":
    unittest.main()
