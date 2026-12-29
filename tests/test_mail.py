"""Tests for Facet Mail's backend (1.5.0) against a fake Gmail."""
import io
import json
import os
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from email.message import EmailMessage
from unittest import mock
import importlib.machinery
import importlib.util

sys.dont_write_bytecode = True
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PATH = os.path.join(ROOT, "system_files/usr/libexec/facet/mail.py")
GOOD = "abcdefghijklmnop"


def load():
    loader = importlib.machinery.SourceFileLoader("facet_mail", PATH)
    spec = importlib.util.spec_from_loader("facet_mail", loader)
    m = importlib.util.module_from_spec(spec)
    loader.exec_module(m)
    return m


def raw_mail(uid):
    msg = EmailMessage()
    msg["From"] = "Mom <mom@example.com>"
    msg["To"] = "greg@gmail.com"
    msg["Subject"] = "Dinner %d" % uid
    msg["Date"] = "Mon, 14 Dec 2026 18:00:00 -0400"
    msg["Message-ID"] = "<m%d@example.com>" % uid
    msg.set_content("plain body %d" % uid)
    msg.add_alternative('<p>Hi <b>Greg</b></p><script>alert(1)</script><img src="http://track/x.gif">'
                        '<a href="https://example.com/x">link</a>', subtype="html")
    msg.add_attachment(b"PDFDATA", maintype="application", subtype="pdf", filename="../../evil/receipt.pdf")
    return msg.as_bytes()


class FakeIMAP:
    mail = {}           # uid -> bytes
    seen = set()
    password = GOOD

    def __init__(self, host, port, ssl_context=None, timeout=None):
        assert host == "imap.gmail.com" and port == 993

    def login(self, user, pw):
        if pw != FakeIMAP.password:
            raise self.error("AUTHENTICATIONFAILED")
        return "OK", [b""]

    def select(self, folder, readonly=False):
        self.readonly = readonly
        return ("OK", [b"1"]) if folder in ('"INBOX"', "INBOX", '"[Gmail]/Sent Mail"') else ("NO", [b""])

    def uid(self, cmd, *args):
        if cmd == "SEARCH":
            if "UNSEEN" in args:
                ids = [u for u in sorted(self.mail) if u not in self.seen]
            else:
                ids = sorted(self.mail)
            return "OK", [" ".join(str(u) for u in ids).encode()]
        if cmd == "FETCH":
            out = []
            for u in str(args[0]).split(","):
                u = int(u)
                if u not in self.mail:
                    continue
                flags = b"\\Seen" if u in self.seen else b""
                if "BODY[]" in args[1] and not self.readonly:
                    self.seen.add(u)
                out.append((b"%d (UID %d FLAGS (%s) BODY[] {1}" % (u, u, flags), self.mail[u]))
                out.append(b")")
            return "OK", out
        raise AssertionError(cmd)

    def logout(self):
        return "BYE", []

    class error(Exception):
        pass


class Mail(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.bin = os.path.join(self.tmp, "bin")
        os.makedirs(self.bin)
        self.secrets = os.path.join(self.tmp, "secrets")
        with open(os.path.join(self.bin, "secret-tool"), "w") as f:
            f.write('#!/usr/bin/env bash\nS="%s"\ncase "$1" in\n'
                    '  store) cat > "$S.$7";;\n  lookup) cat "$S.$5" 2>/dev/null || exit 1;;\n  clear) rm -f "$S.$5";;\nesac\n' % self.secrets)
        os.chmod(os.path.join(self.bin, "secret-tool"), 0o755)
        os.environ["PATH"] = self.bin + ":" + os.environ["PATH"]
        os.environ["XDG_CONFIG_HOME"] = os.path.join(self.tmp, "cfg")
        os.environ["HOME"] = self.tmp
        self.m = load()
        FakeIMAP.mail = {101: raw_mail(101), 102: raw_mail(102)}
        FakeIMAP.seen = {101}
        FakeIMAP.password = GOOD
        FakeIMAP.error = self.m.imaplib.IMAP4.error
        self.p = mock.patch.object(self.m.imaplib, "IMAP4_SSL", FakeIMAP)
        self.p.start()

    def tearDown(self):
        self.p.stop()

    def run_cmd(self, *args, stdin=""):
        out = io.StringIO()
        with redirect_stdout(out), mock.patch.object(sys, "stdin", io.StringIO(stdin)):
            rc = self.m.main(["mail.py", *args])
        return rc, json.loads(out.getvalue())

    def add(self):
        return self.run_cmd("add-gmail", "Greg@Gmail.com", stdin="abcd efgh ijkl mnop\n")

    def test_add_account_checks_and_keeps_password_secret(self):
        rc, r = self.run_cmd("add-gmail", "not-an-email", stdin=GOOD)
        self.assertEqual(rc, 1)
        rc, r = self.run_cmd("add-gmail", "greg@gmail.com", stdin="short")
        self.assertIn("16 letters", r["message"])
        FakeIMAP.password = "zzzzzzzzzzzzzzzz"
        rc, r = self.add()
        self.assertEqual(rc, 1)
        self.assertFalse(os.path.exists(self.secrets + ".greg@gmail.com"))
        FakeIMAP.password = GOOD
        rc, r = self.add()
        self.assertEqual(rc, 0, r)
        self.assertEqual(open(self.secrets + ".greg@gmail.com").read(), GOOD)
        conf = open(os.path.join(self.tmp, "cfg/facet/mail.json")).read()
        self.assertNotIn(GOOD, conf)
        self.assertEqual(oct(os.stat(os.path.join(self.tmp, "cfg/facet/mail.json")).st_mode & 0o777), "0o600")
        self.assertEqual(self.run_cmd("accounts")[1]["accounts"], [{"email": "greg@gmail.com", "kind": "gmail"}])

    def test_list_and_read_safely(self):
        self.add()
        rc, r = self.run_cmd("list", "greg@gmail.com", "INBOX")
        self.assertEqual([x["uid"] for x in r["messages"]], ["102", "101"])
        self.assertTrue(r["messages"][0]["unread"])
        self.assertEqual(r["messages"][0]["from"]["name"], "Mom")
        rc, r = self.run_cmd("read", "greg@gmail.com", "INBOX", "102")
        self.assertEqual(r["body"].strip(), "plain body 102")          # plain text preferred
        self.assertIn(r["attachments"][0]["name"], ("../../evil/receipt.pdf", "receipt.pdf"))      # newer Pythons take the folders off themselves
        self.assertIn(102, FakeIMAP.seen)                                # opened = read
        self.assertEqual(self.run_cmd("read", "greg@gmail.com", "INBOX", "1;rm")[0], 1)
        self.assertEqual(self.run_cmd("list", "someone@else.com", "INBOX")[0], 1)

    def test_html_is_text_only(self):
        txt = self.m._Strip.text('<p>Hi <b>Greg</b></p><script>alert(1)</script><img src="http://t/x.gif">'
                                 '<style>p{}</style><a href="https://example.com/x">link</a>')
        self.assertIn("Hi Greg", txt)
        self.assertIn("link (https://example.com/x)", txt)
        for bad in ("alert", "<", "x.gif", "p{}"):
            self.assertNotIn(bad, txt)

    def test_attachment_lands_in_downloads_only(self):
        self.add()
        rc, r = self.run_cmd("attachment", "greg@gmail.com", "INBOX", "101", "0")
        self.assertEqual(rc, 0, r)
        self.assertEqual(os.path.dirname(r["path"]), os.path.join(self.tmp, "Downloads"))
        self.assertEqual(os.path.basename(r["path"]), "receipt.pdf")
        self.assertEqual(open(r["path"], "rb").read(), b"PDFDATA")
        rc, r2 = self.run_cmd("attachment", "greg@gmail.com", "INBOX", "101", "0")
        self.assertTrue(r2["path"].endswith("receipt (1).pdf"))

    def test_send_validates_and_blocks_header_injection(self):
        self.add()
        sent = []

        class FakeSMTP:
            def __init__(self, host, port, context=None, timeout=None):
                assert host == "smtp.gmail.com"
            def __enter__(self): return self
            def __exit__(self, *a): return False
            def login(self, u, p): assert p == GOOD
            def send_message(self, msg): sent.append(msg)
        with mock.patch.object(self.m.smtplib, "SMTP_SSL", FakeSMTP):
            rc, r = self.run_cmd("send", "greg@gmail.com", stdin=json.dumps({"to": "nobody", "subject": "x", "body": "y"}))
            self.assertEqual(rc, 1)
            rc, r = self.run_cmd("send", "greg@gmail.com", stdin=json.dumps(
                {"to": "mom@example.com", "subject": "Hi\r\nBcc: evil@x.com", "body": "See you at 6", "in_reply_to": "<m102@example.com>"}))
        self.assertEqual(rc, 0, r)
        msg = sent[0]
        self.assertIsNone(msg["Bcc"])
        self.assertEqual(msg["To"], "mom@example.com")
        self.assertEqual(msg["In-Reply-To"], "<m102@example.com>")

    def test_new_mail_check_announces_only_new(self):
        self.add()
        self.assertEqual(self.run_cmd("check")[1]["new"], [])           # first run: quiet
        FakeIMAP.mail[103] = raw_mail(103)
        new = self.run_cmd("check")[1]["new"]
        self.assertEqual([n["subject"] for n in new], ["Dinner 103"])
        self.assertEqual(self.run_cmd("check")[1]["new"], [])           # told once

    def test_remove_forgets_password(self):
        self.add()
        rc, r = self.run_cmd("remove", "greg@gmail.com")
        self.assertEqual(rc, 0)
        self.assertFalse(os.path.exists(self.secrets + ".greg@gmail.com"))
        self.assertEqual(self.run_cmd("accounts")[1]["accounts"], [])

    def test_mailto_wrapper_and_desktop(self):
        wrapper = open(os.path.join(ROOT, "system_files/usr/bin/facet-mail")).read()
        self.assertIn("qs -p /usr/share/vertex/quickshell/facet-mail/shell.qml", wrapper)
        d = open(os.path.join(ROOT, "system_files/usr/share/applications/facet-mail.desktop")).read()
        self.assertIn("x-scheme-handler/mailto", d)
        self.assertIn("x-scheme-handler/mailto=facet-mail.desktop",
                      open(os.path.join(ROOT, "system_files/usr/share/facet/mimeapps-facet.list")).read())


if __name__ == "__main__":
    unittest.main()
