"""4.0.0 review of the bundled apps: Mail, Photos, Player, Write, BandBox and the
browser. Each test is a bug that was there before."""
import hashlib
import importlib.machinery
import importlib.util
import io
import json
import os
import re
import sqlite3
import stat
import subprocess
import sys
import tempfile
import time
import unittest
from contextlib import redirect_stdout
from unittest import mock

sys.dont_write_bytecode = True
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
USR = os.path.join(ROOT, "system_files/usr")
LIB = os.path.join(USR, "libexec/facet")
QS = os.path.join(USR, "share/vertex/quickshell")
BROWSER = os.path.join(USR, "share/vertex/browser")
sys.path.insert(0, os.path.join(ROOT, "tests"))
import fake_chrome  # noqa: E402


def load(name):
    loader = importlib.machinery.SourceFileLoader("app_" + name, os.path.join(LIB, name + ".py"))
    m = importlib.util.module_from_spec(importlib.util.spec_from_loader("app_" + name, loader))
    loader.exec_module(m)
    return m


def read(*p):
    with open(os.path.join(*p), encoding="utf-8") as f:
        return f.read()


class Mail(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.m = load("mail")

    def msg(self, raw):
        return self.m.email.message_from_bytes(raw)

    def test_comma_in_a_name_keeps_the_address(self):
        w = self.m.who("=?utf-8?q?Smith=2C_John?= <john@example.com>")
        self.assertEqual(w, {"name": "Smith, John", "address": "john@example.com"})

    def test_odd_headers_never_break_the_list(self):
        raw = (b"From: caf\xe9 <c@x.com>\r\nTo: a@x.com\r\nSubject: =?utf-8?b?abc?= \xe9\r\n more\r\n"
               b"Date: \xe9\r\nMessage-ID: <\xe9@x>\r\n\r\n")
        s = json.dumps(self.m.summary("1", b"", raw))
        self.assertNotIn("\\n", s)

    def test_unknown_charset_and_empty_plain_part(self):
        self.assertEqual(self.m.body_and_attachments(self.msg(b"Content-Type: text/plain; charset=x-nope\r\n\r\nhi"))[0], "hi")
        raw = (b'Content-Type: multipart/alternative; boundary=b\r\n\r\n--b\r\nContent-Type: text/plain\r\n\r\n \r\n'
               b'--b\r\nContent-Type: text/html\r\n\r\n<p>Real text</p>\r\n--b--\r\n')
        self.assertEqual(self.m.body_and_attachments(self.msg(raw))[0], "Real text")

    def test_hostile_html_is_quick(self):
        t = time.time()
        for s in ("<" * 200000, "<style" * 50000, "<p " * 100000, '<a href="http://x">' * 30000, "<!--" * 100000):
            self.m._Strip.text(s)
        self.assertLess(time.time() - t, 5)
        self.assertEqual(self.m._Strip.text("<!-- a > b --><p>1 < 2 yes</p>"), "1 < 2 yes")

    def test_long_attachment_names_keep_their_ending(self):
        n = self.m.safe_name("漢" * 200 + ".pdf")
        self.assertTrue(n.endswith(".pdf"))
        self.assertLess(len(n.encode()), 240)

    def test_send_accepts_a_quoted_comma(self):
        sent = []

        class S:
            def __init__(self, *a, **k): pass
            def __enter__(self): return self
            def __exit__(self, *a): return False
            def login(self, *a): pass
            def send_message(self, msg): sent.append(msg)
        with mock.patch.object(self.m, "secret_lookup", return_value="x"), \
                mock.patch.object(self.m.smtplib, "SMTP_SSL", S), redirect_stdout(io.StringIO()) as o:
            self.m.cmd_send("me@gmail.com", json.dumps({"to": '"Smith, John" <j@x.com>; b@x.com', "subject": "s", "body": "b"}))
        self.assertTrue(json.loads(o.getvalue())["ok"], o.getvalue())
        self.assertEqual([a.addr_spec for a in sent[0]["To"].addresses], ["j@x.com", "b@x.com"])

    def test_check_keeps_an_account_added_meanwhile(self):
        m = self.m
        with tempfile.TemporaryDirectory() as d, mock.patch.dict(os.environ, XDG_CONFIG_HOME=d):
            m.save_state({"accounts": [{"email": "a@gmail.com"}]})

            def connect(_acct):
                m.save_state({"accounts": [{"email": "a@gmail.com"}, {"email": "b@gmail.com"}]})
                raise OSError
            with mock.patch.object(m, "imap_connect", connect), redirect_stdout(io.StringIO()):
                m.cmd_check()
            self.assertEqual(len(m.load_state()["accounts"]), 2)

    def test_search_with_accents(self):
        m, calls = self.m, []

        class I:
            literal = None
            def select(self, *a, **k): return "OK", []
            def uid(self, *a):
                calls.append((a, self.literal))
                for x in a:
                    if x:
                        x.encode("ascii")
                return "OK", [b""]
            def logout(self): pass
        with mock.patch.object(m, "imap_connect", lambda a: I()), redirect_stdout(io.StringIO()):
            m.cmd_list("a@gmail.com", "INBOX", 10, "café")
        self.assertEqual(calls[0][1], "café".encode())

    def test_page(self):
        q = read(QS, "facet-mail/Mail.qml")
        # a subject is somebody else's text: never rich text (it could load a tracking picture)
        for t in ("text: modelData.subject\n", "text: win.current ? win.current.subject"):
            i = q.index(t)
            self.assertIn("textFormat: Text.PlainText", q[i - 120:i + 120])
        self.assertIn("if (my !== win.listSerial || !win.current || win.current.uid !== item.uid) return;", q)
        self.assertIn("onClicked: win.closeCompose()", q)


class Media(unittest.TestCase):
    def test_folder_with_a_dot_in_its_name(self):
        with tempfile.TemporaryDirectory() as d:
            os.makedirs(d + "/bin")
            os.makedirs(d + "/Trip.2024")
            with open(d + "/bin/qs", "w") as f:
                f.write('#!/bin/sh\necho "$FACET_OPEN|$VERTEX_CORNER_STYLE|$FACET_REDUCE_MOTION|$QT_IMAGEIO_MAXALLOC"\n')
            os.chmod(d + "/bin/qs", 0o755)
            os.makedirs(d + "/state/facet")
            with open(d + "/state/facet/corner-style", "w") as f:
                f.write("leaf\n")
            env = dict(os.environ, PATH=d + "/bin:" + os.environ["PATH"], XDG_STATE_HOME=d + "/state", VERTEX_CORNER_STYLE="cut")
            for app in ("facet-photos", "facet-player"):
                o = subprocess.run(["bash", os.path.join(USR, "bin", app), d + "/Trip.2024"], env=env, capture_output=True, text=True).stdout
                self.assertTrue(o.startswith(os.path.realpath(d) + "/Trip.2024/|leaf|0|"), o)     # the style as it is now
            o = subprocess.run(["bash", os.path.join(USR, "bin/facet-photos"), d + "/state/facet/corner-style"], env=env, capture_output=True, text=True).stdout
            self.assertTrue(o.split("|")[0].endswith("corner-style"))
            self.assertEqual(o.strip().split("|")[3], "2048")

    def test_viewer_follows_the_folder(self):
        q = read(QS, "facet-media/Photos.qml")
        self.assertIn("var at = indexOf(win.toUrl(win.shownPath));", q)
        self.assertIn('listRev; return viewing ? (photos.get(index, "filePath")', q)

    def test_double_click_doesnt_pause(self):
        self.assertIn("onDoubleClicked: { win.toggle(); win.setFullscreen", read(QS, "facet-media/Player.qml"))


QT_HEAD = '<html><head><style type="text/css">\np, li { white-space: pre-wrap; }\n</style></head><body style=" font-family:\'Noto Sans\'; font-size:11pt;">\n'


class Write(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.w = load("write")

    def setUp(self):
        self.t = tempfile.TemporaryDirectory()
        self.d = self.t.name
        self.w.DATA = self.d + "/data"
        self.w.RECENT = self.d + "/data/recent.json"
        self.w.IMG_CACHE = self.d + "/img"

    def tearDown(self):
        self.t.cleanup()

    def save(self, html, name):
        with open(self.d + "/in.html", "w", encoding="utf-8") as f:
            f.write(QT_HEAD + html + "</body></html>")
        return self.w.save(self.d + "/in.html", os.path.join(self.d, name))

    def test_text_files_keep_indents_and_blank_lines(self):
        src = "def f():\n    x\n\ty  z\n\n\nend\n"
        with open(self.d + "/a.txt", "w") as f:
            f.write(src)
        r = self.w.load(self.d + "/a.txt")
        self.assertIn("white-space: pre-wrap", r["html"])
        # what Qt hands back: an empty paragraph is written <p …><br /></p>
        html = "".join("<p>%s</p>\n" % (line or "<br />") for line in src.split("\n"))
        self.assertTrue(self.save(html, "a.txt")["ok"])
        self.assertEqual(read(self.d, "a.txt"), src)

    def test_other_text_files_stay_what_they_are(self):
        with open(self.d + "/notes.md", "w") as f:
            f.write("hi\n")
        r = self.save("<p>ho</p>", "notes.md")
        self.assertEqual((r["path"], r["format"]), (self.d + "/notes.md", "txt"))
        self.assertEqual(read(self.d, "notes.md"), "ho\n")

    def test_never_over_a_docx_nobody_asked_about(self):
        open(self.d + "/Letter.docx", "w").close()
        self.assertEqual(self.save("<p>x</p>", "Letter")["path"], self.d + "/Letter (2).docx")

    def test_links_and_permissions_survive(self):
        with open(self.d + "/real.txt", "w") as f:
            f.write("a")
        os.chmod(self.d + "/real.txt", 0o600)
        os.symlink(self.d + "/real.txt", self.d + "/link.txt")
        self.assertTrue(self.save("<p>b</p>", "link.txt")["ok"])
        self.assertTrue(os.path.islink(self.d + "/link.txt"))
        self.assertEqual(read(self.d, "real.txt"), "b\n")
        self.assertEqual(stat.S_IMODE(os.stat(self.d + "/real.txt").st_mode), 0o600)

    def test_control_characters_dont_ruin_the_file(self):
        for ext in ("docx", "odt"):
            r = self.save("<p>a\x0cb\x01</p>", "c." + ext)
            self.assertTrue(r["ok"], r)
            r = self.w.load(r["path"])
            self.assertTrue(r["ok"], r)
            self.assertIn("ab", r["html"])

    def test_headings_keep_their_size(self):
        m = self.w.html_to_model(QT_HEAD + '<h1><span style=" font-size:xx-large; font-weight:700;">Big</span></h1></body></html>')
        self.assertIsNone(m[0]["runs"][0]["size"])

    def test_bold_list_items(self):
        m = self.w.html_to_model(QT_HEAD + '<ul><li style=" font-weight:700;" style=" margin-top:0px;">x</li></ul></body></html>')
        self.assertTrue(m[0]["runs"][0]["b"])

    def test_not_text(self):
        with open(self.d + "/old.doc", "wb") as f:
            f.write(b"\xd0\xcf\x11\xe0\0\0")
        self.assertFalse(self.w.load(self.d + "/old.doc")["ok"])
        with open(self.d + "/win.txt", "wb") as f:
            f.write("héllo".encode("utf-16"))
        self.assertIn("héllo", self.w.load(self.d + "/win.txt")["html"])

    def test_word_rtf_fonts_and_tables(self):
        m = self.w.rtf_to_model(r"{\rtf1{\fonttbl{\f0\froman{\*\panose 02020603050405020304}Times New Roman;}}\f0 A\cell B\cell\row C\par}")
        self.assertEqual(m[0]["runs"][0]["font"], "Times New Roman")
        self.assertEqual("".join(r["text"] for r in m[0]["runs"]), "A\tB\t")

    def test_recovery_copies_dont_clash(self):
        w = self.w
        with mock.patch.object(w.os, "getppid", return_value=111), mock.patch.object(w.sys, "stdin", io.StringIO("one")):
            w.autosave("save", "/a.docx")
        with mock.patch.object(w.os, "getppid", return_value=222):
            w.autosave("clear")                                      # another window closing
            left = w.autosave("check")
            self.assertEqual((left["exists"], left["path"]), (True, "/a.docx"))
            with mock.patch.object(w, "window_open", return_value=True):
                self.assertFalse(w.autosave("check")["exists"])      # still being written in
            w.autosave("clear", left["file"])
            self.assertFalse(w.autosave("check")["exists"])
        self.assertFalse(w.autosave("clear", "/etc/passwd")["ok"])

    def test_editor(self):
        q = read(QS, "facet-write/Write.qml")
        self.assertIn("function openFile(f) { guard(", q)
        self.assertIn("function newDoc() { guard(blankDoc); }", q)
        self.assertIn('t.indexOf("\\u2029", b)', q)                   # one paragraph, not the whole document
        self.assertIn("win.modified = win.rev !== at;", q)


class BandBox(unittest.TestCase):
    def run_it(self, home, *args, song=None):
        env = dict(os.environ, HOME=home, XDG_CONFIG_HOME=home + "/c", XDG_CACHE_HOME=home + "/k")
        p = subprocess.run([sys.executable, "-B", os.path.join(LIB, "bandbox.py"), *args], input=json.dumps(song) if song else "",
                           capture_output=True, text=True, env=env)
        return json.loads(p.stdout)

    def test_files(self):
        with tempfile.TemporaryDirectory() as d:
            a = self.run_it(d, "save", d + "/S.bbox", "new")["path"]
            b = self.run_it(d, "save", d + "/S.bbox", "new")["path"]
            self.assertEqual((a, b), (d + "/S.bbox", d + "/S (2).bbox"))
            song = self.run_it(d, "load", a)["song"]
            self.run_it(d, "remember", song=dict(song, session={"path": a, "modified": True}))
            last = self.run_it(d, "last")
            self.assertEqual((last["path"], last["modified"]), (a, True))
            with open(d + "/bad.bbox", "w") as f:
                f.write('{"bars": ["C"], "choruses": "lots"}')
            self.assertIn("isn't a BandBox song", self.run_it(d, "load", d + "/bad.bbox")["message"])

    def test_asks_before_dropping_changes(self):
        q = read(QS, "facet-bandbox/BandBox.qml")
        self.assertIn("function openFile(f) { guard(", q)
        self.assertIn("guard(blankSong)", q)
        self.assertIn("win.guard(function () { win.setSong(win.info.demos[v]", q)


class Browser(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory()
        d = self.t.name
        self.chrome = d + "/.var/app/com.google.Chrome/config/google-chrome"
        fake_chrome.make(self.chrome, "kde-wallet-key")
        self.env = dict(os.environ, HOME=d, XDG_DATA_HOME=d + "/data", XDG_CONFIG_HOME=d + "/config", FAKE_CHROME_KEY="kde-wallet-key",
                        PATH=os.path.join(ROOT, "tests/fake") + ":" + os.environ["PATH"], FAKE_KEYRING=d + "/keyring.json")
        self.env.pop("VERTEX_CHROME_DIR", None)

    def tearDown(self):
        self.t.cleanup()

    def run_it(self, *args, stdin="", **env):
        p = subprocess.run([sys.executable, "-I", os.path.join(LIB, "browser.py"), *args], input=stdin, capture_output=True,
                           text=True, env=dict(self.env, **env))
        return json.loads(p.stdout)

    def db(self):
        return sqlite3.connect(self.t.name + "/data/facet/browser/Databases/" + hashlib.md5(b"VertexBrowser").hexdigest() + ".sqlite")

    def test_locked_keyring_isnt_an_empty_one(self):
        first = self.run_it("password-save", stdin=json.dumps({"origin": "https://a.com", "username": "u", "password": "one"}))
        self.assertTrue(first["ok"])
        r = self.run_it("password-save", stdin=json.dumps({"origin": "https://b.com", "username": "u", "password": "two"}), FAKE_KEYRING_LOCKED="1")
        self.assertFalse(r["ok"])
        self.assertFalse(self.run_it("password-delete", str(first["id"]), FAKE_KEYRING_LOCKED="1")["ok"])
        self.assertEqual(self.run_it("password-get", str(first["id"]))["password"], "one")

    def test_own_bookmark_in_a_chrome_folder_stays(self):
        self.run_it("bookmarks")
        db = self.db()
        gaming = db.execute("SELECT id FROM bookmarks WHERE title = 'Gaming'").fetchone()[0]
        db.execute("INSERT INTO bookmarks(parent, folder, title, url, pos, source) VALUES(?, 0, 'Mine', 'https://mine.ca', 99, 'vertex')", (gaming,))
        db.commit()
        self.run_it("bookmarks")
        self.assertEqual(db.execute("SELECT p.title FROM bookmarks b JOIN bookmarks p ON p.id = b.parent WHERE b.title = 'Mine'").fetchall(), [("Gaming",)])
        # Chrome's file unreadable for a moment: what came over before stays
        with open(self.chrome + "/Default/Bookmarks", "w") as f:
            f.write("{")
        self.assertEqual(self.run_it("bookmarks")["bookmarks"], 10)
        db.close()

    def test_theme_has_what_the_shells_glass_needs(self):
        """Prism.qml is copied in from the shell; without these its panels draw nothing."""
        theme = read(BROWSER, "Theme.qml")
        used = set(re.findall(r"Theme\.(\w+)", read(QS, "facet/Prism.qml")))
        for name in used:
            self.assertRegex(theme, r"(property \w+ |function )%s\b" % name)

    def test_accent_everywhere(self):
        for f in os.listdir(BROWSER):
            if f.endswith(".qml") and f != "Prism.qml":
                self.assertNotRegex(read(BROWSER, f), r"Qt\.rgba\(0\.(36|45), 0\.55, 1,", f)

    def test_pages_cant_dress_up_as_the_browser(self):
        for f, t in (("TabChip.qml", "text: chip.tab.title"), ("Card.qml", "text: c.body"), ("VMenu.qml", 'text: row.modelData.text || ""')):
            q = read(BROWSER, f)
            self.assertIn("textFormat: Text.PlainText", q[q.index(t):q.index(t) + 120], f)
        self.assertIn("(?:[^\\/?#]*@)?", read(BROWSER, "store.js"))

    def test_private_stays_private(self):
        w = read(BROWSER, "BrowserWindow.qml")
        self.assertIn("browser.openWindow([link], isPrivate)", w)
        self.assertIn("Store.hostOf(t.url) !== site", w)             # password not filled into another site
        b = read(BROWSER, "Browser.qml")
        self.assertIn("browser.lastWindow(true)", b)
        self.assertIn("if (!lastWindow(true)) return;", b)
        self.assertIn("w.destroy();", b)

    def test_host(self):
        c = read(ROOT, "build_files/vertex-browser/main.cpp")
        self.assertIn("if (domain.startsWith('.')) k.setDomain(domain);", c)
        self.assertIn("QLockFile lock(", c)
        self.assertIn("freePath", c)


if __name__ == "__main__":
    unittest.main()
