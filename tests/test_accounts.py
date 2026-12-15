"""Tests for /usr/libexec/facet/accounts (1.3.3): only an empty extra account can be removed."""
import io
import json
import os
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from types import SimpleNamespace
from unittest import mock
import importlib.machinery
import importlib.util

sys.dont_write_bytecode = True
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PATH = os.path.join(ROOT, "system_files/usr/libexec/facet/accounts.py")


def load(tmp):
    os.environ["FACET_TEST"] = "1"
    os.environ["FACET_ROOT"] = tmp
    loader = importlib.machinery.SourceFileLoader("facet_accounts", PATH)
    spec = importlib.util.spec_from_loader("facet_accounts", loader)
    m = importlib.util.module_from_spec(spec)
    loader.exec_module(m)
    return m


class Accounts(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.m = load(self.tmp)
        self.users = {
            "flappy": SimpleNamespace(pw_name="flappy", pw_uid=1000, pw_gid=1000, pw_gecos="Greg", pw_dir="/home/flappy", pw_shell="/bin/bash"),
            "greg": SimpleNamespace(pw_name="greg", pw_uid=1001, pw_gid=1001, pw_gecos="", pw_dir="/home/greg", pw_shell="/bin/bash"),
            "svc": SimpleNamespace(pw_name="svc", pw_uid=990, pw_gid=990, pw_gecos="", pw_dir="/var/svc", pw_shell="/sbin/nologin"),
        }
        for u in ("flappy", "greg"):
            os.makedirs(os.path.join(self.tmp, "home", u, ".config"))
            open(os.path.join(self.tmp, "home", u, ".bashrc"), "w").write("x")
        os.makedirs(os.path.join(self.tmp, "home/flappy/Pictures"))
        open(os.path.join(self.tmp, "home/flappy/Pictures/cat.png"), "w").write("x")
        pw = mock.MagicMock()
        pw.getpwall.return_value = list(self.users.values())
        pw.getpwnam.side_effect = lambda n: self.users[n] if n in self.users else (_ for _ in ()).throw(KeyError(n))
        pw.getpwuid.side_effect = lambda u: [v for v in self.users.values() if v.pw_uid == u][0]
        self.m.pwd = pw
        self.m.is_admin = lambda n: n == "flappy"
        self.m.signed_in_users = lambda: {"flappy"}
        self.calls = []
        self.m.subprocess = mock.MagicMock()
        self.m.subprocess.run.side_effect = lambda c, **k: (self.calls.append(c), SimpleNamespace(returncode=0, stderr=""))[1]
        os.environ["PKEXEC_UID"] = "1000"

    def remove(self, name):
        out = io.StringIO()
        with redirect_stdout(out):
            rc = self.m.cmd_remove(name)
        return rc, json.loads(out.getvalue())

    def test_removes_empty_extra_account_with_backup(self):
        rc, res = self.remove("greg")
        self.assertEqual(rc, 0, res)
        self.assertIn(["userdel", "-r", "greg"], self.calls)
        self.assertEqual(len(os.listdir(os.path.join(self.tmp, "var/lib/facet/removed-accounts"))), 1)

    def test_never_removes_files_you_or_system(self):
        self.users["greg"].pw_dir = "/home/flappy"          # an account that holds files
        self.assertEqual(self.remove("greg")[0], 1)
        self.users["greg"].pw_dir = "/home/greg"
        self.assertEqual(self.remove("flappy")[0], 1)          # yourself
        self.assertEqual(self.remove("svc")[0], 1)             # system account
        self.assertEqual(self.remove("root; rm")[0], 1)
        self.assertEqual(self.remove("nobodyhere")[0], 1)
        self.assertEqual([c for c in self.calls if c[0] == "userdel"], [])

    def test_signed_in_or_not_admin_or_not_pkexec(self):
        self.m.signed_in_users = lambda: {"flappy", "greg"}
        self.assertEqual(self.remove("greg")[0], 1)
        self.m.signed_in_users = lambda: None
        self.assertEqual(self.remove("greg")[0], 1)
        self.m.signed_in_users = lambda: {"flappy"}
        self.m.is_admin = lambda n: False
        self.assertEqual(self.remove("greg")[0], 1)
        self.m.is_admin = lambda n: n == "flappy"
        del os.environ["PKEXEC_UID"]
        self.assertEqual(self.remove("greg")[0], 1)
        self.assertEqual([c for c in self.calls if c[0] == "userdel"], [])

    def test_hidden_settings_dont_count_but_files_in_hidden_subfolder_of_visible_do(self):
        os.makedirs(os.path.join(self.tmp, "home/greg/.local/share"))
        open(os.path.join(self.tmp, "home/greg/.local/share/x.db"), "w").write("x")
        self.assertEqual(self.m.own_files("/home/greg")[0], 0)
        os.makedirs(os.path.join(self.tmp, "home/greg/Documents/.notes"))
        open(os.path.join(self.tmp, "home/greg/Documents/.notes/a.txt"), "w").write("x")
        self.assertEqual(self.m.own_files("/home/greg")[0], 1)

    def test_list(self):
        out = io.StringIO()
        with redirect_stdout(out):
            self.m.cmd_list("flappy")
        rows = json.loads(out.getvalue())
        self.assertEqual([r["name"] for r in rows], ["flappy", "greg"])
        self.assertTrue(rows[0]["you"] and rows[0]["signed_in"] and rows[0]["admin"])

    def test_policy_asks_for_password(self):
        pol = open(os.path.join(ROOT, "system_files/usr/share/polkit-1/actions/org.facet.os.accounts.policy")).read()
        self.assertIn("<allow_active>auth_admin</allow_active>", pol)
        self.assertIn("<allow_any>no</allow_any>", pol)


if __name__ == "__main__":
    unittest.main()
