"""5.3.0: Vertex Store (store.py) against a stand-in Flathub and a stand-in flatpak."""
import http.server
import json
import os
import shutil
import subprocess
import sys
import tempfile
import threading
import unittest

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
SF = os.path.join(ROOT, "system_files")
TOOL = os.path.join(SF, "usr/libexec/facet/store.py")


def hit(i, name="App", **kw):
    return dict({"id": i.replace(".", "_"), "app_id": i, "name": name, "summary": "A <b>good</b> app &amp; more", "icon": "https://dl.flathub.org/icons/%s.png" % i,
                 "developer_name": "Dev", "verification_verified": True, "type": "desktop-application", "arches": ["x86_64"]}, **kw)


sys.dont_write_bytecode = True


class Flathub(http.server.BaseHTTPRequestHandler):
    seen = []

    def answer(self, o, code=200):
        b = json.dumps(o).encode()
        self.send_response(code)
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def do_GET(self):
        Flathub.seen.append(self.path)
        if "/collection/" in self.path:
            return self.answer({"hits": [hit("org.a.One", "One"), hit("org.a.Arm", arches=["aarch64"]), hit("org.a.Addon", type="addon"), hit("bad id; rm"), hit("org.a.Evil", "Evil", icon="https://evil.example/x.png")], "page": 1, "totalPages": 3})
        if "/app-picks/" in self.path:
            return self.answer({"app_id": "org.a.One", "day": "x"})
        if "/appstream/org.a.One" in self.path:
            return self.answer({"type": "desktop-application", "id": "org.a.One", "name": "One", "summary": "s", "icon": "https://dl.flathub.org/i.png", "developer_name": "Dev", "is_free_license": True, "project_license": "MIT",
                                "description": "<p>Hello <b>there</b>.</p><ul><li>First</li><li>Second &lt;3</li></ul><p>Bye<img src='http://evil/'/></p>",
                                "releases": [{"version": "2.0", "timestamp": "1794949267", "description": "<p>Fixes</p>"}], "urls": {"homepage": "javascript:alert(1)"},
                                "screenshots": [{"caption": "Main", "sizes": [{"width": "624", "height": "351", "scale": "1x", "src": "https://dl.flathub.org/s.png"}, {"width": "1504", "height": "846", "scale": "1x", "src": "https://dl.flathub.org/b.png"},
                                                                              {"width": "3008", "height": "1692", "scale": "2x", "src": "https://dl.flathub.org/b2.png"}]}, {"sizes": [{"width": "1", "height": "1", "src": "http://other/x"}]}]})
        if "/summary/org.a.One" in self.path:
            return self.answer({"download_size": 1000000, "installed_size": 3000000, "metadata": {"permissions": {"shared": ["ipc", "network"], "filesystems": ["host:ro"], "devices": ["dri"]}}})
        if "/verification/org.a.One/status" in self.path:
            return self.answer({"verified": True})
        return self.answer({"detail": "not found"}, 404)

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        Flathub.seen.append((self.path, body))
        self.answer({"hits": [hit("org.b.Found", "Found")], "page": 1, "totalPages": 1})

    def log_message(self, *a):
        pass


class Store(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Flathub)
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown()
        cls.srv.server_close()

    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.bin = self.tmp + "/bin"
        os.makedirs(self.bin)
        self.log = self.tmp + "/log"
        self.env = dict(os.environ, HOME=self.tmp, XDG_CACHE_HOME=self.tmp + "/cache", PATH=self.bin + ":" + os.environ["PATH"], VERTEX_STORE_API="http://127.0.0.1:%d/api/v2" % self.srv.server_port, no_proxy="127.0.0.1", NO_PROXY="127.0.0.1")
        Flathub.seen.clear()

    def tool(self, *a, **env):
        return subprocess.run([sys.executable, TOOL, *a], capture_output=True, text=True, env=dict(self.env, **env), timeout=40)

    def js(self, *a, **env):
        return json.loads(self.tool(*a, **env).stdout)

    def flatpak(self, body):
        with open(self.bin + "/flatpak", "w") as f:
            f.write('#!/bin/bash\necho "$*" >> "%s"\n%s\n' % (self.log, body))
        os.chmod(self.bin + "/flatpak", 0o755)

    def lines(self, *a):
        r = self.tool(*a)
        return r.returncode, [json.loads(line) for line in r.stdout.splitlines()]

    def test_lists(self):
        r = self.js("category", "game", "2")
        self.assertEqual([a["id"] for a in r["apps"]], ["org.a.One", "org.a.Evil"], "no add-ons, other kinds of PC, or odd ids")
        self.assertTrue(r["more"])
        self.assertEqual((r["apps"][0]["summary"], r["apps"][1]["icon"]), ("A good app & more", ""), "pictures only from Flathub")
        self.assertIn("page=2", Flathub.seen[0])
        self.assertEqual(self.tool("category", "../x").returncode, 2)

    def test_search(self):
        self.assertEqual([a["name"] for a in self.js("search", "found it")["apps"]], ["Found"])
        self.assertEqual(Flathub.seen[-1][1]["query"], "found it")

    def test_home(self):
        r = self.js("home")
        self.assertEqual((r["pick"]["id"], r["pick"]["shot"]), ("org.a.One", "https://dl.flathub.org/b.png"))
        self.assertTrue(r["popular"] and r["trending"] and r["fresh"])

    def test_one_app(self):
        a = self.js("app", "org.a.One")
        self.assertEqual(a["text"], "Hello there.\n•  First\n•  Second <3\n\nBye")
        self.assertEqual(a["shots"], [{"small": "https://dl.flathub.org/s.png", "big": "https://dl.flathub.org/b.png", "w": 1504, "h": 846, "caption": "Main"}])
        self.assertEqual((a["homepage"], a["verified"], a["version"], a["download"]), ("", True, "2.0", 1000000))
        self.assertEqual(a["can"], ["Can open all your files", "Uses the internet"])
        self.assertEqual(self.js("app", "org.a.Gone"), {"error": "gone"})

    def test_offline(self):
        self.js("category", "game")
        dead = {"VERTEX_STORE_API": "http://127.0.0.1:9/api/v2"}
        cache = self.tmp + "/cache/facet/store"
        for n in os.listdir(cache):
            os.utime(cache + "/" + n, (1, 1) if False else (os.stat(cache + "/" + n).st_mtime - 86400,) * 2)
        self.assertEqual(len(self.js("category", "game", **dead)["apps"]), 2, "yesterday's answer is better than none")
        self.assertEqual(self.js("category", "office", **dead), {"error": "offline"})

    def test_installed_and_updates(self):
        self.flatpak(r'''case "$1" in list) printf 'org.videolan.VLC\tVLC\t3.0\t143.2 MB\tsystem\norg.b.Mine\tMine\t1\t2 MB\tuser\n' ;; remote-ls) printf 'org.videolan.VLC\norg.freedesktop.Platform\n' ;; esac''')
        self.assertEqual([(a["id"], a["scope"]) for a in self.js("installed")], [("org.b.Mine", "user"), ("org.videolan.VLC", "system")])
        self.assertEqual(self.js("updates"), ["org.videolan.VLC"])
        self.lines("remove", "org.b.Mine", "data")
        with open(self.log) as f:
            self.assertIn("uninstall --user -y --delete-data org.b.Mine\n", f.read())

    def test_progress(self):
        self.flatpak(r'''[ -t 1 ] || { echo "no progress without a terminal"; exit 1; }
printf 'Installing 1/2\xe2\x80\xa6 \033[1m 50%%\033[0m  1.0 MB/s\r'; sleep 0.2; printf 'Installing 1/2\xe2\x80\xa6 100%%\r\nInstalling 2/2\xe2\x80\xa6\r'; sleep 0.3; printf 'Installing 2/2\xe2\x80\xa6 20%%\r'; sleep 0.2; printf 'Installing 2/2\xe2\x80\xa6 100%%\r\n'; exit 0''')
        code, l = self.lines("install", "org.a.One")
        self.assertEqual(code, 0)
        pcts = [x["pct"] for x in l if "pct" in x]
        self.assertEqual(pcts, sorted(pcts))
        self.assertIn(60, pcts, "a new part starting isn't that part being done")
        self.assertEqual(l[-1], {"done": True, "ok": True, "error": ""})
        with open(self.log) as f:
            self.assertEqual(f.read(), "install --system -y flathub org.a.One\n")

    def test_a_failed_check_says_so(self):
        self.flatpak(r"""case "$1" in list) printf 'org.videolan.VLC\tVLC\t3.0\t143.2 MB\tsystem\n' ;; *) exit 1 ;; esac""")
        self.assertEqual(self.js("updates"), {"error": "offline"})

    def test_what_it_can_touch(self):
        sys.path.insert(0, os.path.dirname(TOOL))
        import store
        can = lambda *fs: store.can({"permissions": {"filesystems": list(fs)}})[0]
        for fs, want in ((["/"], "all"), (["home"], "all"), (["host:ro"], "all"), (["/media", "~/Games"], "some"), (["xdg-documents/x"], "some"), (["home/foo"], "some"), (["xdg-run/pipewire-0", "xdg-config/kdeglobals:ro"], "Kept apart"), ([], "Kept apart")):
            self.assertIn(want, can(*fs), fs)

    def test_errors_in_plain_words(self):
        for said, want in (("error: Flatpak system operation Deploy not allowed for user", "password"), ("error: While pulling: Could not resolve hostname", "internet"), ("error: No space left on device", "free space"), ("error: something odd", "Try again")):
            self.flatpak('echo "%s"; exit 1' % said)
            code, l = self.lines("install", "org.a.One")
            self.assertEqual((code, l[-1]["ok"]), (1, False))
            self.assertIn(want, l[-1]["error"])

    def test_only_real_ids_reach_flatpak(self):
        self.flatpak("")
        for bad in ("--help", "org.a", "org.a.One;reboot", "org.a.One --user", "../x.y.z"):
            self.assertEqual(self.tool("install", bad).returncode, 2, bad)
        self.assertFalse(os.path.exists(self.log))


class Wiring(unittest.TestCase):
    def read(self, p):
        with open(os.path.join(SF, p), encoding="utf-8") as f:
            return f.read()

    def test_opens(self):
        o = self.read("usr/bin/facet-open")
        self.assertLess(o.index("exec vertex-store"), o.index("exec flatpak run io.github.kolunmi.Bazaar"))
        self.assertIn('"vertex-store"', self.read("usr/share/vertex/quickshell/facet/Windows.qml"))

    def test_text_from_the_internet_is_plain(self):
        s = self.read("usr/share/vertex/quickshell/facet-store/Store.qml")
        for line in s.splitlines():
            if "text:" in line and any(x in line for x in ("a.text", "a.news", "a.summary", "a.name", "a.dev")) and "FButton" not in line and "say(" not in line:
                self.assertTrue("Text.PlainText" in line, line.strip()[:120])


if __name__ == "__main__":
    unittest.main()
