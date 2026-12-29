"""Tests for Alloy Browser's helper (browser.py): bringing everything over from
a (fake) Google Chrome, and saved passwords in the (fake) keyring."""
import hashlib
import importlib.machinery
import importlib.util
import json
import os
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HELPER = os.path.join(ROOT, "system_files/usr/libexec/facet/browser.py")
FAKE = os.path.join(ROOT, "tests/fake")
sys.path.insert(0, os.path.join(ROOT, "tests"))
import fake_chrome  # noqa: E402


def load():
    loader = importlib.machinery.SourceFileLoader("vertex_browser", HELPER)
    spec = importlib.util.spec_from_loader("vertex_browser", loader)
    m = importlib.util.module_from_spec(spec)
    loader.exec_module(m)
    return m


class BrowserHelper(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.home = os.path.join(self.tmp, "home")
        os.makedirs(self.home)
        self.chrome = os.path.join(self.home, ".var/app/com.google.Chrome/config/google-chrome")
        fake_chrome.make(self.chrome, "kde-wallet-key")
        self.env = dict(os.environ, HOME=self.home, XDG_DATA_HOME=os.path.join(self.home, ".local/share"),
                        XDG_CONFIG_HOME=os.path.join(self.home, ".config"),
                        PATH=FAKE + ":" + os.environ["PATH"], FAKE_KEYRING=os.path.join(self.tmp, "keyring.json"),
                        FAKE_CHROME_KEY="kde-wallet-key")
        self.env.pop("VERTEX_CHROME_DIR", None)

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def run_helper(self, *args, stdin="", env=None):
        p = subprocess.run([sys.executable, "-I", HELPER] + list(args), input=stdin, capture_output=True, text=True,
                           env=env or self.env, timeout=120)
        self.assertEqual(p.stderr, "", p.stderr)
        return json.loads(p.stdout)

    def db(self):
        dbid = hashlib.md5(b"VertexBrowser").hexdigest()
        return sqlite3.connect(os.path.join(self.home, ".local/share/facet/browser/Databases", dbid + ".sqlite"))

    def test_aes_roundtrip_and_wrong_key(self):
        vb = load()
        k = vb.derive(b"peanuts")
        for msg in (b"", b"a", b"x" * 16, bytes(range(200))):
            self.assertEqual(vb.aes_cbc_decrypt(k, vb.aes_cbc_encrypt(k, msg)), msg)
        # known answer: FIPS-197 appendix C.1 (AES-128)
        rk = vb._expand(bytes(range(16)))
        ct = bytes(vb._enc_block(rk, bytes.fromhex("00112233445566778899aabbccddeeff")))
        self.assertEqual(ct.hex(), "69c4e0d86a7b0430d8cdb78070b4c55a")
        self.assertEqual(bytes(vb._dec_block(rk, ct)).hex(), "00112233445566778899aabbccddeeff")

    def test_find(self):
        r = self.run_helper("find")
        self.assertTrue(r["found"])
        self.assertEqual(r["last"], "Default")
        self.assertEqual(r["profiles"], [{"dir": "Default", "name": "Greg"}])

    def test_find_without_chrome(self):
        shutil.rmtree(os.path.join(self.home, ".var"))
        r = self.run_helper("find")
        self.assertFalse(r["found"])

    def test_import_everything(self):
        r = self.run_helper("import")
        self.assertTrue(r["ok"], r)
        c = r["counts"]
        self.assertEqual(c["bookmarks"], 10)
        self.assertEqual(c["history"], 9)            # chrome:// pages are left out
        self.assertEqual(c["passwords"], 3)          # the "never save" site isn't a password
        self.assertEqual(c["cookies"], 4)            # the expired one is dropped
        self.assertEqual(c["tabs"], 3)               # the closed tab isn't reopened
        self.assertEqual(c["extensions"], 1)
        # cookies decrypted, with Chrome 130's domain hash taken off
        vals = {k["name"]: k["value"] for k in r["cookies"]}
        self.assertEqual(vals, {"SID": "sid-value-123", "LOGIN_INFO": "yt-login", "user_session": "gh-sess",
                                "token_v2": "rd-token"})
        self.assertEqual([t["url"] for t in r["tabs"]], ["https://www.youtube.com/watch?v=abc",
                                                         "https://github.com/seymour6000-beep/facet-os", "https://claude.ai/"])
        self.assertTrue(r["tabs"][2]["pinned"])
        self.assertEqual(r["engine"]["url"], "https://www.google.com/search?q=%s")
        self.assertEqual(r["extensions"][0]["name"], "Page Marker")
        db = self.db()
        bar = [row[0] for row in db.execute("SELECT title FROM bookmarks WHERE parent = 1 ORDER BY pos")]
        self.assertEqual(bar, ["YouTube", "Gmail", "Amherst weather", "Gaming", "Reddit", "Kijiji Nova Scotia", "GitHub"])
        gaming = db.execute("SELECT id FROM bookmarks WHERE title = 'Gaming'").fetchone()[0]
        inner = [row[0] for row in db.execute("SELECT title FROM bookmarks WHERE parent = ? ORDER BY pos", (gaming,))]
        self.assertEqual(inner, ["Steam store", "ProtonDB", "House Flipper"])
        self.assertEqual(db.execute("SELECT COUNT(*) FROM never").fetchone()[0], 1)
        # passwords: only site + user name in the database, the passwords in the keyring
        self.assertEqual(db.execute("SELECT COUNT(*) FROM logins").fetchone()[0], 3)
        dump = open(os.path.join(self.home, ".local/share/facet/browser/Databases",
                                 hashlib.md5(b"VertexBrowser").hexdigest() + ".sqlite"), "rb").read()
        self.assertNotIn(b"steam-secret-42", dump)
        lid = db.execute("SELECT id FROM logins WHERE username = 'flappy'").fetchone()[0]
        self.assertEqual(self.run_helper("password-get", str(lid))["password"], "steam-secret-42")
        lid10 = db.execute("SELECT id FROM logins WHERE username = 'flappy_ns'").fetchone()[0]
        self.assertEqual(self.run_helper("password-get", str(lid10))["password"], "old-v10-pass")
        db.close()

    def test_import_twice_doesnt_duplicate(self):
        self.run_helper("import")
        self.run_helper("import")
        db = self.db()
        self.assertEqual(db.execute("SELECT COUNT(*) FROM bookmarks WHERE source = 'chrome' AND folder = 0").fetchone()[0], 10)
        self.assertEqual(db.execute("SELECT COUNT(*) FROM logins").fetchone()[0], 3)
        self.assertEqual(db.execute("SELECT COUNT(*) FROM history").fetchone()[0], 9)

    def test_a_password_changed_here_isnt_put_back(self):
        """1.4.1: bringing Chrome over again went back to the password from before you changed it."""
        self.run_helper("import")
        db = self.db()
        lid, origin = db.execute("SELECT id, origin FROM logins WHERE username = 'flappy'").fetchone()
        self.assertTrue(self.run_helper("password-save", stdin=json.dumps({"origin": origin, "username": "flappy", "password": "new-one"}))["ok"])
        self.run_helper("import")
        self.assertEqual(self.run_helper("password-get", str(lid))["password"], "new-one")
        db.close()

    def test_bookmarks_come_across_by_themselves(self):
        """2.2.2: bookmarks only, every start; no doubles, your own kept, no keyring."""
        env = dict(self.env, FAKE_KEYRING="/nonexistent/keyring.json", FAKE_CHROME_KEY="")
        r = self.run_helper("bookmarks", env=env)
        self.assertTrue(r["ok"], r)
        self.assertEqual(r["bookmarks"], 10)
        db = self.db()
        db.execute("INSERT INTO bookmarks(parent, folder, title, url, pos, source) VALUES(1, 0, 'Mine', 'https://example.org/', 99, 'user')")
        db.commit()
        r = self.run_helper("bookmarks", env=env)
        self.assertEqual(r["bookmarks"], 10)
        db = self.db()
        self.assertEqual(db.execute("SELECT COUNT(*) FROM bookmarks WHERE source = 'chrome' AND folder = 0").fetchone()[0], 10)
        self.assertEqual(db.execute("SELECT COUNT(*) FROM bookmarks WHERE title = 'Mine'").fetchone()[0], 1)
        self.assertEqual(db.execute("SELECT COUNT(*) FROM logins").fetchone()[0], 0)   # never touches passwords

    def test_account_bookmarks_come_across(self):
        """3.9.2: a signed-in Chrome keeps its bookmarks in "Account Bookmarks"."""
        env = dict(self.env, FAKE_KEYRING="/nonexistent/keyring.json", FAKE_CHROME_KEY="")
        prof = os.path.join(self.chrome, "Default")
        with open(os.path.join(prof, "Bookmarks"), encoding="utf-8") as f:
            local = json.load(f)
        acct = {"roots": {"bookmark_bar": {"type": "folder", "name": "Bookmarks bar", "children": [
                    {"type": "url", "name": "Trucks", "url": "https://trucks.example/"},
                    {"type": "folder", "name": "Games", "children": [
                        {"type": "url", "name": "Steam", "url": "https://store.steampowered.com/"}]}]},
                "other": {"type": "folder", "name": "Other", "children": []}}, "version": 1}
        with open(os.path.join(prof, "Account Bookmarks"), "w", encoding="utf-8") as f:
            json.dump(acct, f)
        # only the account file (Chrome with nothing saved on the PC itself)
        os.rename(os.path.join(prof, "Bookmarks"), os.path.join(prof, "Bookmarks.away"))
        r = self.run_helper("bookmarks", env=env)
        self.assertTrue(r["ok"], r)
        self.assertEqual(r["bookmarks"], 2)
        db = self.db()
        games = db.execute("SELECT id FROM bookmarks WHERE title = 'Games' AND folder = 1").fetchone()[0]
        self.assertEqual(db.execute("SELECT title FROM bookmarks WHERE parent = ?", (games,)).fetchone()[0], "Steam")
        # both files: everything once, a bookmark in both only once
        local_bar = local["roots"]["bookmark_bar"]["children"]
        acct["roots"]["bookmark_bar"]["children"].append(dict(local_bar[0]) if local_bar else {})
        with open(os.path.join(prof, "Account Bookmarks"), "w", encoding="utf-8") as f:
            json.dump(acct, f)
        os.rename(os.path.join(prof, "Bookmarks.away"), os.path.join(prof, "Bookmarks"))
        r = self.run_helper("bookmarks", env=env)
        self.assertEqual(r["bookmarks"], 12)

    def test_bookmarks_without_chrome_is_quiet(self):
        env = dict(self.env, VERTEX_CHROME_DIR=os.path.join(self.tmp, "nochrome"))
        r = self.run_helper("bookmarks", env=env)
        self.assertTrue(r["ok"], r)
        self.assertEqual(r["bookmarks"], 0)

    def test_browser_syncs_bookmarks_at_start(self):
        q = open(os.path.join(ROOT, "system_files/usr/share/vertex/browser/Browser.qml")).read()
        self.assertIn('call(["bookmarks"]', q)
        self.assertIn("syncBookmarks();", q.split("Component.onCompleted:", 1)[1])

    def test_wrong_wallet_key_imports_the_rest(self):
        env = dict(self.env, FAKE_CHROME_KEY="not-the-key")
        r = self.run_helper("import", env=env)
        self.assertTrue(r["ok"])
        self.assertEqual(r["counts"]["bookmarks"], 10)
        self.assertEqual(r["counts"]["passwords"], 1)       # only the old v10 one
        self.assertEqual(r["counts"]["cookies"], 0)
        self.assertTrue(any("couldn't be unlocked" in n for n in r["notes"]))

    def test_keyring_down_never_writes_passwords_to_disk(self):
        env = dict(self.env, FAKE_KEYRING_DOWN="1")
        r = self.run_helper("import", env=env)
        self.assertTrue(r["ok"])
        self.assertEqual(r["counts"]["passwords"], 0)
        for d, _, fs in os.walk(os.path.join(self.home, ".local/share/facet")):
            for f in fs:
                self.assertNotIn(b"old-v10-pass", open(os.path.join(d, f), "rb").read())

    def test_password_save_get_delete(self):
        r = self.run_helper("password-save", stdin=json.dumps({"origin": "https://Example.com/login?x=1",
                                                              "username": "greg", "password": "pw1"}))
        self.assertTrue(r["ok"])
        self.assertEqual(self.run_helper("password-get", str(r["id"]))["password"], "pw1")
        db = self.db()
        self.assertEqual(db.execute("SELECT origin, host FROM logins").fetchone(), ("https://example.com", "example.com"))
        db.close()
        self.run_helper("password-delete", str(r["id"]))
        self.assertFalse(self.run_helper("password-get", str(r["id"]))["ok"])

    def test_bad_requests(self):
        self.assertFalse(self.run_helper("password-save", stdin="nope")["ok"])
        self.assertFalse(self.run_helper("password-save", stdin=json.dumps({"origin": "javascript:x", "password": "a"}))["ok"])
        self.assertFalse(self.run_helper("bogus")["ok"])

    def test_search_templates(self):
        vb = load()
        self.assertEqual(vb.fix_template("https://duckduckgo.com/?q={searchTerms}&t={google:x}"), "https://duckduckgo.com/?q=%s&t=")
        self.assertEqual(vb.fix_template("{google:baseURL}search?q={searchTerms}"), "https://www.google.com/search?q=%s")
        self.assertEqual(vb.fix_template("javascript:{searchTerms}"), "")

    def test_garbage_session_file(self):
        prof = os.path.join(self.chrome, "Default", "Sessions")
        for f in os.listdir(prof):
            with open(os.path.join(prof, f), "wb") as fh:
                fh.write(b"SNSS\x03\x00\x00\x00" + os.urandom(3000))
        r = self.run_helper("import")
        self.assertTrue(r["ok"])


class AdBlocker(unittest.TestCase):
    """2.2.3: ad blocker list builder and wiring."""

    def run_maker(self, hosts_text):
        import tempfile
        d = tempfile.mkdtemp()
        src = os.path.join(d, "hosts")
        if hosts_text is not None:
            open(src, "w").write(hosts_text)
        out = os.path.join(d, "out.txt")
        p = subprocess.run([sys.executable, "-I", os.path.join(ROOT, "build_files/make-adblock-list.py"),
                            src if hosts_text is not None else "-",
                            os.path.join(ROOT, "build_files/adblock-builtin.txt"), out], capture_output=True, text=True)
        self.assertEqual(p.returncode, 0, p.stderr)
        return [l.strip() for l in open(out) if l.strip() and not l.startswith("#")]

    def test_builtin_only_when_download_missing(self):
        got = self.run_maker(None)
        self.assertIn("doubleclick.net", got)
        self.assertIn("googlesyndication.com", got)
        self.assertNotIn("youtube.com", got)

    def test_hosts_file_parsed(self):
        lines = ["# comment", "127.0.0.1 localhost", "0.0.0.0 0.0.0.0", "::1 ip6-localhost"]
        lines += ["0.0.0.0 ads%d.example-ads.com" % i for i in range(6000)]
        lines += ["0.0.0.0 tracker.example.net # trailing note", "0.0.0.0 bad_name!.com"]
        got = self.run_maker("\n".join(lines))
        self.assertIn("ads5999.example-ads.com", got)
        self.assertIn("tracker.example.net", got)
        self.assertIn("doubleclick.net", got)          # built-in always kept
        self.assertNotIn("localhost", got)
        self.assertNotIn("0.0.0.0", got)
        self.assertFalse(any("!" in d for d in got))

    def test_small_download_ignored(self):
        got = self.run_maker("0.0.0.0 evil.example.com\n")
        self.assertNotIn("evil.example.com", got)       # too small to trust

    def test_wiring(self):
        cpp = open(os.path.join(ROOT, "build_files/vertex-browser/main.cpp")).read()
        self.assertIn("class AdBlock : public QWebEngineUrlRequestInterceptor", cpp)
        self.assertIn("ResourceTypeMainFrame) return;", cpp)          # never blocks the page itself
        self.assertIn("allowed.contains(first)", cpp)
        q = open(os.path.join(ROOT, "system_files/usr/share/vertex/browser/Browser.qml")).read()
        self.assertEqual(q.count("Host.adblockAttach("), 2)          # normal and private windows
        w = open(os.path.join(ROOT, "system_files/usr/share/vertex/browser/BrowserWindow.qml")).read()
        self.assertIn("id: adBtn", w)
        b = open(os.path.join(ROOT, "build_files/build.sh")).read()
        self.assertIn("make-adblock-list.py", b)
        self.assertIn('"adblock-hosts.txt"', b)                       # downloaded list never changes the recipe


if __name__ == "__main__":
    unittest.main()
