"""Start menu helpers (2.0.0): facet-steam-recent ("Jump back in") and
facet-recent-files ("Recent files"), against fake home folders in a temp dir.

Covers: native, ~/.steam and Flatpak Steam; several Steam accounts; extra
libraries from libraryfolders.vdf (new and old format); Proton/runtimes left
out; uninstalled games left out; newest first with a limit; cover art; and
that no Steam / broken files give [] instead of a crash.
"""
import importlib.machinery
import importlib.util
import json
import os
import subprocess
import tempfile
import time
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STEAM = os.path.join(ROOT, "system_files/usr/bin/facet-steam-recent")
FILES = os.path.join(ROOT, "system_files/usr/bin/facet-recent-files")


def load(path, name):
    loader = importlib.machinery.SourceFileLoader(name, path)
    spec = importlib.util.spec_from_loader(name, loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


sr = load(STEAM, "facet_steam_recent")
rf = load(FILES, "facet_recent_files")


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def localconfig(apps):
    body = "".join('\t\t\t\t\t"%s"\n\t\t\t\t\t{\n\t\t\t\t\t\t"LastPlayed"\t\t"%d"\n\t\t\t\t\t\t"Playtime"\t\t"12"\n\t\t\t\t\t}\n' % (a, t)
                   for a, t in apps.items())
    return ('"UserLocalConfigStore"\n{\n\t"Software"\n\t{\n\t\t"Valve"\n\t\t{\n\t\t\t"Steam"\n\t\t\t{\n'
            '\t\t\t\t"apps"\n\t\t\t\t{\n' + body + '\t\t\t\t}\n\t\t\t}\n\t\t}\n\t}\n}\n')


def manifest(lib, appid, name):
    write(os.path.join(lib, "steamapps", "appmanifest_%s.acf" % appid),
          '"AppState"\n{\n\t"appid"\t\t"%s"\n\t"name"\t\t"%s"\n\t"StateFlags"\t\t"4"\n}\n' % (appid, name))


def run(tool, home, *args):
    env = {"HOME": home, "PATH": "/usr/bin:/bin", "LANG": "C.UTF-8"}
    p = subprocess.run(["python3", "-I", tool] + list(args), env=env, capture_output=True, text=True, timeout=20)
    return p.returncode, p.stdout, p.stderr


class SteamRecent(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.home = self.tmp.name
        self.now = time.time()

    def tearDown(self):
        self.tmp.cleanup()

    def native(self):
        return os.path.join(self.home, ".local/share/Steam")

    def test_no_steam_prints_empty_list(self):
        code, out, err = run(STEAM, self.home)
        self.assertEqual(code, 0, err)
        self.assertEqual(json.loads(out), [])

    def test_steam_installed_but_never_played(self):
        manifest(self.native(), "620", "Portal 2")
        code, out, _ = run(STEAM, self.home)
        self.assertEqual((code, json.loads(out)), (0, []))

    def test_newest_first_tools_and_uninstalled_skipped(self):
        st = self.native()
        # 3.9.4: a fixed midday, so "2 h ago" is still today when the tests run
        # between midnight and 2 am (it read "Yesterday" then and failed)
        self.now = time.mktime(time.localtime()[:3] + (12, 0, 0, 0, 0, -1))
        n = int(self.now)
        write(os.path.join(st, "userdata/1234/config/localconfig.vdf"), localconfig({
            "1091500": n - 7200,        # Cyberpunk, 2 h ago
            "1551360": n - 90000,       # Forza, yesterday-ish
            "553850": n - 200000,       # Helldivers
            "1086940": n - 300000,      # Baldur's Gate 3
            "1493710": n - 10,          # Proton Experimental (tool, newest)
            "1628350": n - 20,          # Steam Linux Runtime 3.0
            "999999": n - 30,           # played but uninstalled
            "2805730": n - 40,          # a Proton build with an unknown id
        }))
        for a, name in (("1091500", "Cyberpunk 2077"), ("1551360", "Forza Horizon 5"), ("553850", "HELLDIVERS™ 2"),
                        ("1086940", "Baldur's Gate 3"), ("1493710", "Proton Experimental"),
                        ("1628350", "Steam Linux Runtime 3.0 (sniper)"), ("2805730", "Proton 9.0 (Beta)")):
            manifest(st, a, name)
        got = sr.recent(self.home, limit=3, now=self.now)
        self.assertEqual([g["name"] for g in got], ["Cyberpunk 2077", "Forza Horizon 5", "HELLDIVERS™ 2"])
        self.assertEqual(got[0]["appid"], "1091500")
        self.assertEqual(got[0]["when"], "2 h ago")
        self.assertEqual(got[0]["art"], "")
        code, out, err = run(STEAM, self.home, "--limit", "10")
        self.assertEqual(code, 0, err)
        self.assertEqual([g["appid"] for g in json.loads(out)], ["1091500", "1551360", "553850", "1086940"])
        code, out, _ = run(STEAM, self.home)          # default: 4
        self.assertEqual(len(json.loads(out)), 4)

    def test_flatpak_steam_other_library_and_art(self):
        st = os.path.join(self.home, ".var/app/com.valvesoftware.Steam/.local/share/Steam")
        lib2 = os.path.join(self.home, "Games/SteamLibrary")
        write(os.path.join(st, "steamapps/libraryfolders.vdf"),
              '"libraryfolders"\n{\n\t"0"\n\t{\n\t\t"path"\t\t"%s"\n\t\t"apps"\n\t\t{\n\t\t\t"620"\t\t"1"\n\t\t}\n\t}\n'
              '\t"1"\n\t{\n\t\t"path"\t\t"%s"\n\t}\n}\n' % (st, lib2))
        write(os.path.join(st, "userdata/1/config/localconfig.vdf"),
              localconfig({"620": int(self.now) - 30, "1245620": int(self.now) - 600}))
        manifest(st, "620", "Portal 2")
        manifest(lib2, "1245620", "ELDEN RING")
        write(os.path.join(st, "appcache/librarycache/620_header.jpg"), "jpg")
        write(os.path.join(st, "appcache/librarycache/1245620/abc123/library_600x900.jpg"), "jpg")
        got = sr.recent(self.home, now=self.now)
        self.assertEqual([g["name"] for g in got], ["Portal 2", "ELDEN RING"])
        self.assertTrue(got[0]["art"].endswith("620_header.jpg"))
        self.assertTrue(got[1]["art"].endswith("library_600x900.jpg"))
        self.assertEqual(got[0]["when"], "Just now")
        self.assertEqual(got[1]["when"], "10 min ago")

    def test_old_libraryfolders_format_and_dot_steam_symlink(self):
        st = self.native()
        lib2 = os.path.join(self.home, "mnt/games")
        os.makedirs(os.path.join(lib2, "steamapps"))
        write(os.path.join(st, "steamapps/libraryfolders.vdf"),
              '"LibraryFolders"\n{\n\t"TimeNextStatsReport"\t\t"1"\n\t"1"\t\t"%s"\n}\n' % lib2)
        os.makedirs(os.path.join(self.home, ".steam"))
        os.symlink(st, os.path.join(self.home, ".steam/steam"))       # same Steam twice: no duplicates
        write(os.path.join(st, "userdata/1/config/localconfig.vdf"), localconfig({"70": int(self.now) - 5000}))
        manifest(lib2, "70", "Half-Life")
        got = sr.recent(self.home, now=self.now)
        self.assertEqual([g["name"] for g in got], ["Half-Life"])

    def test_two_accounts_newest_time_wins(self):
        st = self.native()
        n = int(self.now)
        write(os.path.join(st, "userdata/1/config/localconfig.vdf"), localconfig({"10": n - 900000, "20": n - 100}))
        write(os.path.join(st, "userdata/2/config/localconfig.vdf"), localconfig({"10": n - 50}))
        manifest(st, "10", "Counter-Strike")
        manifest(st, "20", "Team Fortress Classic")
        self.assertEqual([g["appid"] for g in sr.recent(self.home, now=self.now)], ["10", "20"])

    def test_lowercase_keys_and_comments(self):
        st = self.native()
        write(os.path.join(st, "userdata/1/config/localconfig.vdf"),
              '// comment\n"UserLocalConfigStore" { "software" { "valve" { "steam" { "Apps" {\n'
              '"400" { "lastplayed" "%d" } } } } } }\n' % (int(self.now) - 100))
        manifest(st, "400", "Portal")
        self.assertEqual([g["name"] for g in sr.recent(self.home, now=self.now)], ["Portal"])

    def test_broken_files_do_not_crash(self):
        st = self.native()
        write(os.path.join(st, "userdata/1/config/localconfig.vdf"), '"UserLocalConfigStore" { "Software" { "Valve" {{{ "x')
        write(os.path.join(st, "userdata/2/config/localconfig.vdf"), "\x00\xff garbage }}}}")
        write(os.path.join(st, "steamapps/libraryfolders.vdf"), "}}}{")
        write(os.path.join(st, "steamapps/appmanifest_5.acf"), '"AppState" { "name"')
        write(os.path.join(st, "steamapps/appmanifest_x.acf"), "nope")
        code, out, err = run(STEAM, self.home)
        self.assertEqual(code, 0, err)
        self.assertEqual(json.loads(out), [])
        code, out, _ = run(STEAM, self.home, "--limit", "banana")
        self.assertEqual((code, json.loads(out)), (0, []))

    def test_ago(self):
        now = time.mktime((2026, 12, 18, 15, 0, 0, 0, 0, -1))
        self.assertEqual(sr.ago(now - 30, now), "Just now")
        self.assertEqual(sr.ago(now - 3 * 3600, now), "3 h ago")
        self.assertEqual(sr.ago(now - 20 * 3600, now), "Yesterday")
        self.assertEqual(sr.ago(time.mktime((2026, 12, 15, 12, 0, 0, 0, 0, -1)), now), "Tuesday")
        self.assertEqual(sr.ago(time.mktime((2026, 11, 2, 12, 0, 0, 0, 0, -1)), now), "Nov 2")
        self.assertEqual(sr.ago(time.mktime((2025, 1, 2, 12, 0, 0, 0, 0, -1)), now), "Jan 2, 2025")

    def test_launcher_uses_helpers_safely(self):
        qml = open(os.path.join(ROOT, "system_files/usr/share/vertex/quickshell/facet/Launcher.qml")).read()
        for needle in ('"facet-steam-recent"', '"facet-recent-files"', "steam://rungameid/", "JSON.parse", "try {"):
            self.assertTrue(needle in qml, "Launcher.qml lacks " + needle)   # try: bad helper output must not throw
        opener = open(os.path.join(ROOT, "system_files/usr/bin/facet-open")).read()
        self.assertIn("steam://rungameid/", opener)


class RecentFiles(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.home = self.tmp.name
        self.share = os.path.join(self.home, ".local/share")

    def tearDown(self):
        self.tmp.cleanup()

    def test_nothing_prints_empty_list(self):
        code, out, err = run(FILES, self.home)
        self.assertEqual(code, 0, err)
        self.assertEqual(json.loads(out), [])

    def test_kde_and_xbel_merged_newest_first(self):
        docs = os.path.join(self.home, "Documents")
        pics = os.path.join(self.home, "Pictures")
        write(os.path.join(docs, "Renovation budget.docx"), "x")
        write(os.path.join(pics, "Screenshot 2026-12-18.png"), "x")
        write(os.path.join(self.home, "Videos/Clips/Clip — Forza.mp4"), "x")
        os.makedirs(os.path.join(self.home, "Music"))
        now = time.time()
        k1 = os.path.join(self.share, "RecentDocuments/Renovation budget.docx.desktop")
        write(k1, "[Desktop Entry]\nName=Renovation budget.docx\nType=Link\nURL[$e]=file://%s/Renovation%%20budget.docx\n" % docs)
        os.utime(k1, (now - 3600, now - 3600))
        k2 = os.path.join(self.share, "RecentDocuments/gone.txt.desktop")
        write(k2, "[Desktop Entry]\nType=Link\nURL[$e]=file://%s/gone.txt\n" % docs)            # deleted file
        k3 = os.path.join(self.share, "RecentDocuments/Music.desktop")
        write(k3, "[Desktop Entry]\nType=Link\nURL[$e]=file://%s/Music\n" % self.home)          # a folder
        write(os.path.join(self.share, "RecentDocuments/broken.desktop"), "not ini at all [[[")
        iso = lambda t: time.strftime("%Y-%m-%dT%H:%M:%S", time.gmtime(t)) + ".123456Z"
        write(os.path.join(self.share, "recently-used.xbel"),
              '<?xml version="1.0" encoding="UTF-8"?>\n<xbel version="1.0">\n'
              '<bookmark href="file://%s/Screenshot%%202026-12-18.png" added="%s" modified="%s" visited="%s"/>\n'
              '<bookmark href="file://%s/Videos/Clips/Clip%%20%%E2%%80%%94%%20Forza.mp4" added="%s" modified="%s" visited="%s"/>\n'
              '<bookmark href="https://example.com/x.pdf" added="%s" modified="%s" visited="%s"/>\n'
              '<bookmark href="file://%s/Renovation%%20budget.docx" added="%s" modified="%s" visited="%s"/>\n'
              '</xbel>\n' % (pics, iso(now - 10800), iso(now - 10800), iso(now - 10800),
                             self.home, iso(now - 90000), iso(now - 90000), iso(now - 90000),
                             iso(now), iso(now), iso(now),
                             docs, iso(now - 999999), iso(now - 999999), iso(now - 999999)))
        got = rf.recent(self.home, now=now)
        self.assertEqual([g["name"] for g in got], ["Renovation budget.docx", "Screenshot 2026-12-18.png", "Clip — Forza.mp4"])
        self.assertEqual([g["kind"] for g in got], ["document", "image", "video"])
        self.assertEqual(got[0]["folder"], "Documents")
        self.assertEqual(got[2]["folder"], "Videos › Clips")
        self.assertEqual(got[0]["when"], "1 h ago")
        self.assertEqual(got[1]["when"], "3 h ago")
        self.assertEqual(got[2]["when"], "Yesterday")
        code, out, err = run(FILES, self.home, "--limit", "2")
        self.assertEqual(code, 0, err)
        self.assertEqual(len(json.loads(out)), 2)

    def test_broken_xbel(self):
        write(os.path.join(self.share, "recently-used.xbel"), "<xbel><bookmark href=")
        code, out, err = run(FILES, self.home)
        self.assertEqual((code, json.loads(out)), (0, []), err)


if __name__ == "__main__":
    unittest.main()
