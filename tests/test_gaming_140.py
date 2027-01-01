"""Tests for Facet OS 1.4.0 helpers: Needs-Windows check, drives policy, clips, overlay."""
import json
import os
import subprocess
import sys
import tempfile
import unittest
import importlib.machinery
import importlib.util

sys.dont_write_bytecode = True  # never leave __pycache__ inside system_files

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SF = os.path.join(ROOT, "system_files")


def load(path, name):
    loader = importlib.machinery.SourceFileLoader(name, path)
    spec = importlib.util.spec_from_loader(name, loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


class AntiCheatList(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.make = os.path.join(ROOT, "build_files", "make-anticheat-list.py")
        self.builtin = os.path.join(SF, "usr/share/facet/anticheat-builtin.json")

    def run_make(self, games):
        src = os.path.join(self.tmp, "games.json")
        out = os.path.join(self.tmp, "out.json")
        if games is None:
            src = "-"
        else:
            with open(src, "w") as f:
                f.write(games if isinstance(games, str) else json.dumps(games))
        r = subprocess.run([sys.executable, "-I", self.make, src, self.builtin, out], capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        with open(out) as f:
            return json.load(f)["games"]

    def test_builtin_only(self):
        games = self.run_make(None)
        steam = {g["steam"] for g in games}
        self.assertIn("578080", steam)      # PUBG
        self.assertTrue(any(g["name"] == "Valorant" for g in games))

    def test_merges_denied_and_broken_only(self):
        data = [{"name": f"Blocked {i}", "status": "Denied", "storeIds": {"steam": str(1000 + i)}} for i in range(25)]
        data += [{"name": "Works", "status": "Supported", "storeIds": {"steam": "42"}},
                 {"name": "Broken one", "status": "Broken", "storeIds": {}},
                 {"name": "Bad id", "status": "Denied", "storeIds": {"steam": "12; rm -rf /"}},
                 "junk", {"status": "Denied"}]
        games = self.run_make(data)
        names = {g["name"] for g in games}
        self.assertIn("Blocked 3", names)
        self.assertIn("Broken one", names)
        self.assertNotIn("Works", names)
        self.assertEqual([g["steam"] for g in games if g["name"] == "Bad id"], [""])

    def test_tiny_or_broken_download_falls_back(self):
        self.assertEqual(len(self.run_make([{"name": "x", "status": "Denied"}])), len(self.run_make(None)))
        self.assertEqual(len(self.run_make("{not json")), len(self.run_make(None)))


class AntiCheatWatch(unittest.TestCase):
    def setUp(self):
        os.environ["FACET_ANTICHEAT_LIST"] = os.path.join(SF, "usr/share/facet/anticheat-builtin.json")
        self.tmp = tempfile.mkdtemp()
        os.environ["XDG_CONFIG_HOME"] = self.tmp
        self.ac = load(os.path.join(SF, "usr/bin/facet-anticheat"), "facet_anticheat")
        self.idx = self.ac.index(self.ac.load_games())

    def test_matches_steam_reaper_and_exe(self):
        g = self.ac.match(["/home/g/.steam/ubuntu12_32/reaper", "SteamLaunch", "AppId=578080", "--", "x"], *self.idx)
        self.assertEqual(g["key"], "steam:578080")
        g = self.ac.match([r"C:\Riot Games\VALORANT\live\VALORANT.exe"], *self.idx)
        self.assertEqual(g["name"], "Valorant")
        self.assertIsNone(self.ac.match(["reaper", "AppId=730"], *self.idx))    # Counter-Strike works
        self.assertIsNone(self.ac.match(["notAppId=578080"], *self.idx))

    def test_ignore_validates_and_persists(self):
        self.assertEqual(self.ac.main(["x", "ignore", "steam:578080"]), 0)
        self.assertEqual(self.ac.main(["x", "ignore", "steam:abc; rm"]), 2)
        self.assertEqual(self.ac.load_ignored(), {"steam:578080"})

    def test_asks_once_per_launch_and_respects_ignore(self):
        asked = []
        self.ac.ask = lambda g: asked.append(g["key"])
        procs = [[(1, ["reaper", "AppId=578080"])], [(1, ["reaper", "AppId=578080"])], [], [(2, ["reaper", "AppId=578080"])]]
        it = iter(procs)
        self.ac.my_processes = lambda: next(it)
        self.ac.time.sleep = lambda s: None
        self.ac.watch(rounds=4)
        self.assertEqual(asked, ["steam:578080", "steam:578080"])   # once per launch
        self.ac.main(["x", "ignore", "steam:578080"])
        asked.clear()
        self.ac.my_processes = lambda: [(3, ["reaper", "AppId=578080"])]
        self.ac.watch(rounds=1)
        self.assertEqual(asked, [])


ESP = "c12a7328-f81f-11d2-ba4b-00a0c93ec93b"
MSR = "e3c9e316-0b5c-4db8-817d-f92df00215ae"
WINRE = "de94bba4-06d1-4d40-a16a-bfd50179d6ac"
DATA = "ebd0a0a2-b9e5-4433-87c0-68b6b72699c7"
G = 1 << 30


def dev(name, pk, typ="part", fs=None, pt=None, size=100 * G, mps=None, label=None, rm=False):
    return {"name": name, "path": "/dev/" + name, "pkname": pk, "type": typ, "fstype": fs, "label": label,
            "uuid": None, "parttype": pt, "rm": rm, "hotplug": rm, "size": size, "mountpoints": mps or [None]}


class Drives(unittest.TestCase):
    def setUp(self):
        self.d = load(os.path.join(SF, "usr/bin/facet-drives"), "facet_drives")
        # Greg's PC: Facet on nvme0n1, Windows + data on nvme1n1, WD on sda, USB stick sdc
        self.devs = [
            dev("nvme0n1", None, "disk"), dev("nvme0n1p1", "nvme0n1", fs="vfat", pt=ESP, mps=["/boot/efi"]),
            dev("nvme0n1p2", "nvme0n1", fs="ext4", mps=["/boot"]), dev("nvme0n1p3", "nvme0n1", fs="btrfs", mps=["/sysroot", "/var"]),
            dev("nvme1n1", None, "disk"), dev("nvme1n1p1", "nvme1n1", fs="vfat", pt=ESP, size=G // 10),
            dev("nvme1n1p2", "nvme1n1", pt=MSR, size=G // 64), dev("nvme1n1p3", "nvme1n1", fs="ntfs", pt=DATA, label="Windows"),
            dev("nvme1n1p4", "nvme1n1", fs="ntfs", pt=WINRE, size=G),
            dev("sda", None, "disk"), dev("sda1", "sda", fs="ntfs", pt=DATA, label="Games"),
            dev("sdb", None, "disk"), dev("sdb1", "sdb", fs="crypto_LUKS"),
            dev("sdc", None, "disk", rm=True), dev("sdc1", "sdc", fs="exfat", rm=True),
        ]

    def test_policy(self):
        p = {x["path"]: x for x in self.d.plan(self.devs)}
        self.assertEqual({k for k, v in p.items() if v["mount"]}, {"/dev/nvme1n1p3", "/dev/sda1"})
        self.assertEqual(p["/dev/nvme0n1p3"]["skip"], "Aphelion's own drive")
        self.assertEqual(p["/dev/nvme1n1p1"]["skip"], "system partition")
        self.assertEqual(p["/dev/nvme1n1p2"]["skip"], "system partition")
        self.assertEqual(p["/dev/nvme1n1p4"]["skip"], "system partition")
        self.assertEqual(p["/dev/sdb1"]["skip"], "not a data filesystem")
        self.assertEqual(p["/dev/sdc1"]["skip"], "removable")

    def test_ntfs_rules(self):
        mp = tempfile.mkdtemp()
        self.assertFalse(self.d.is_windows_drive(mp))
        self.assertFalse(self.d.hibernated(mp))
        os.makedirs(os.path.join(mp, "Windows", "System32"))
        self.assertTrue(self.d.is_windows_drive(mp))
        with open(os.path.join(mp, "hiberfil.sys"), "wb") as f:
            f.write(b"HIBR" + b"\0" * 100)
        self.assertTrue(self.d.hibernated(mp))
        with open(os.path.join(mp, "hiberfil.sys"), "wb") as f:
            f.write(b"\0" * 104)
        self.assertFalse(self.d.hibernated(mp))

    def test_mount_order_never_rw_for_windows_or_hibernated(self):
        calls = []
        mps = {"/dev/nvme1n1p3": tempfile.mkdtemp(), "/dev/sda1": tempfile.mkdtemp()}
        os.makedirs(os.path.join(mps["/dev/nvme1n1p3"], "Windows", "System32"))
        with open(os.path.join(mps["/dev/sda1"], "hiberfil.sys"), "wb") as f:
            f.write(b"hibr")

        class R:
            returncode, stderr = 0, ""
        self.d.lsblk = lambda: self.devs
        self.d.udisks = lambda *a: (calls.append(a), R())[1]
        self.d.mountpoint_of = lambda p: mps[p]
        from unittest import mock
        with mock.patch.object(self.d.subprocess, "run", lambda *a, **k: None):
            self.d.mount_all()
        self.assertIn(("mount", "-b", "/dev/nvme1n1p3", "-o", "ro"), calls)
        self.assertNotIn(("mount", "-b", "/dev/nvme1n1p3"), calls)
        self.assertNotIn(("mount", "-b", "/dev/sda1"), calls)
        for c in calls:
            self.assertNotIn(c[0], ("format", "repair", "check"))

    def test_polkit_rule_is_mount_only(self):
        rule = open(os.path.join(SF, "usr/share/polkit-1/rules.d/50-facet-drives.rules")).read()
        ids = set(__import__("re").findall(r'"(org\.freedesktop\.[\w.-]+)"', rule))
        self.assertEqual(ids, {"org.freedesktop.udisks2.filesystem-mount-system", "org.freedesktop.udisks2.filesystem-mount"})
        self.assertIn('isInGroup("wheel")', rule)
        self.assertIn("subject.active", rule)


class ClipsAndOverlay(unittest.TestCase):
    def sh(self, *args, home):
        env = dict(os.environ, HOME=home, XDG_CONFIG_HOME=os.path.join(home, ".config"), PATH="/nonexistent:" + os.environ["PATH"])
        return subprocess.run(["bash", *args], capture_output=True, text=True, env=env)

    def test_overlay_writes_managed_config_and_respects_own(self):
        home = tempfile.mkdtemp()
        tool = os.path.join(SF, "usr/bin/facet-overlay")
        self.assertEqual(self.sh(tool, "status", home=home).stdout.strip(), "off")
        self.assertEqual(self.sh(tool, "on", home=home).returncode, 0)
        conf = os.path.join(home, ".config/MangoHud/MangoHud.conf")
        txt = open(conf).read()
        self.assertIn("toggle_hud=Shift_L+F12", txt)
        self.assertEqual(self.sh(tool, "status", home=home).stdout.strip(), "on")
        self.sh(tool, "off", home=home)
        self.assertIn("\nno_display\n", open(conf).read())
        with open(conf, "w") as f:
            f.write("fps\n")
        self.assertEqual(self.sh(tool, "on", home=home).returncode, 3)
        self.assertEqual(open(conf).read(), "fps\n")
        env = open(os.path.join(SF, "usr/lib/environment.d/60-facet-overlay.conf")).read()
        self.assertIn("MANGOHUD=1", env)

    def test_clips_length_validation(self):
        tool = os.path.join(SF, "usr/bin/facet-clips")
        src = open(tool).read()
        for bad in ("5", "500", "abc", "30;rm"):
            r = subprocess.run(["bash", "-c", src.split("case \"${1:-}\" in")[0] + f'valid_secs "{bad}"'],
                               capture_output=True, env=dict(os.environ, HOME=tempfile.mkdtemp()))
            self.assertNotEqual(r.returncode, 0, bad)
        r = subprocess.run(["bash", "-c", src.split("case \"${1:-}\" in")[0] + 'valid_secs 45'],
                           capture_output=True, env=dict(os.environ, HOME=tempfile.mkdtemp()))
        self.assertEqual(r.returncode, 0)
        self.assertIn("-w portal -restore-portal-session yes", src)
        fl = open(os.path.join(SF, "usr/libexec/facet/firstlogin")).read()
        self.assertIn("facet-clip-save.desktop", fl)
        self.assertIn('"Alt+F10"', fl)
        self.assertIn("facet-drives mount", fl)


if __name__ == "__main__":
    unittest.main()


class PhoneLink(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.bin = os.path.join(self.tmp, "bin")
        os.makedirs(self.bin)
        self.log = os.path.join(self.tmp, "log")

        def fake(name, body):
            p = os.path.join(self.bin, name)
            with open(p, "w") as f:
                f.write("#!/usr/bin/env bash\necho \"%s $*\" >> %s\n%s\n" % (name, self.log, body))
            os.chmod(p, 0o755)
        fake("kdeconnect-cli", '''case "$*" in
  *"--list-devices --id-name-only"*) echo "abc123_PIX Pixel 9"; echo "ios_77 Greg's iPhone";;
  *"--list-available --id-only"*) echo "abc123_PIX";;
  *"--list-devices --id-only"*) echo "abc123_PIX"; echo "ios_77"; echo "bad id; rm";;
  *"--list-notifications"*) echo "- Messages: Mom: Dinner at 6?";;
esac''')
        fake("busctl", '''case "$*" in *charge*) echo '{"type":"i","data":82}';; *isCharging*) echo '{"type":"b","data":true}';; *) exit 1;; esac''')
        fake("nmcli", '''case "$*" in *"--active"*) echo "1111-2222:802-3-ethernet:Wired connection 1";; *connection.zone*) echo facet-home;; esac''')
        self.env = dict(os.environ, PATH=self.bin + ":" + os.environ["PATH"], XDG_CONFIG_HOME=os.path.join(self.tmp, "cfg"))
        self.tool = os.path.join(SF, "usr/bin/facet-phone")

    def run_tool(self, *a):
        return subprocess.run([sys.executable, "-I", self.tool, *a], capture_output=True, text=True, env=self.env)

    def test_status(self):
        r = self.run_tool("status")
        self.assertEqual(r.returncode, 0, r.stderr)
        d = json.loads(r.stdout)
        self.assertTrue(d["home"])
        self.assertEqual(d["network"], "Wired connection 1")
        pix = [p for p in d["phones"] if p["id"] == "abc123_PIX"][0]
        self.assertEqual((pix["battery"], pix["charging"], pix["reachable"]), (82, True, True))
        self.assertEqual(pix["notifications"][0]["app"], "Messages")
        ios = [p for p in d["phones"] if p["id"] == "ios_77"][0]
        self.assertFalse(ios["reachable"])

    def test_phone_buttons_are_a_fixed_list(self):
        self.assertEqual(self.run_tool("commands").returncode, 0)
        cfg = open(os.path.join(self.tmp, "cfg/kdeconnect/abc123_PIX/kdeconnect_runcommand/config")).read()
        for cmd in ("facet-clips save", "loginctl lock-session", "facet-reboot-windows"):
            self.assertIn(cmd, cfg)
        self.assertFalse(os.path.exists(os.path.join(self.tmp, "cfg/kdeconnect/bad id; rm")))
        self.assertEqual(cfg.count('\\"command\\"'), 3)

    def test_rejects_bad_ids_and_actions(self):
        self.assertEqual(self.run_tool("ring", "x; rm -rf /").returncode, 2)
        self.assertEqual(self.run_tool("send", "abc123_PIX", "/nonexistent").returncode, 2)
        self.assertEqual(self.run_tool("format", "abc123_PIX").returncode, 2)
        self.assertEqual(self.run_tool("ring", "abc123_PIX").returncode, 0)
