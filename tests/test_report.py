"""Redaction and URL tests for Facet's bug reports (reports are public GitHub issues)."""
import importlib.util, os, subprocess, sys, unittest, urllib.parse

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SF = os.path.join(ROOT, "system_files")
spec = importlib.util.spec_from_file_location("redact", os.path.join(SF, "usr/libexec/facet/redact.py"))
R = importlib.util.module_from_spec(spec); spec.loader.exec_module(R)

def red(t):
    return R.redact(t, user="greg", host="DESKTOP-GREG42", networks=["883995", "10 Rogers", "Lighthouse", "Home WiFi 5G"])

class Redact(unittest.TestCase):
    GONE = [
        ("Dec 14 11:02:03 DESKTOP-GREG42 kwin_wayland[1234]: started", "DESKTOP-GREG42"),
        ("NetworkManager: device (wlp5s0): Activation: (wifi) connection '883995' failed", "883995"),
        ("wpa_supplicant: CTRL-EVENT-CONNECTED - SSID=Lighthouse bssid=a4:5e:60:12:34:56", "Lighthouse"),
        ("wpa_supplicant: CTRL-EVENT-CONNECTED - SSID=Lighthouse bssid=a4:5e:60:12:34:56", "a4:5e:60:12:34:56"),
        ("joined 10 Rogers ok", "10 Rogers"),
        ("connecting to Home WiFi 5G now", "Home WiFi 5G"),
        ("DHCP lease 192.168.0.23 from 192.168.0.1", "192.168.0.23"),
        ("public address 24.138.77.5", "24.138.77.5"),
        ("ipv6 2607:f2c0:e344:a00:1c2b:3d4e:5f60:7182 up", "2607:f2c0"),
        ("gateway fe80::1c2b:3d4e:5f60:7182%enp4s0", "fe80::1c2b"),
        ("open /home/greg/Documents/taxes.pdf", "/home/greg/"),
        ("open /var/home/greg/.config/x", "greg"),
        ("user greg logged in", "greg"),
        ("User Greg started session", "Greg"),
        ("mail sent to greg.smith@example.com", "greg.smith@example.com"),
        ("password=hunter2 for wifi", "hunter2"),
        ('psk: "my wifi pass"', "my wifi pass"),
        ("Authorization: Bearer abcDEF123456789ghiJKL", "abcDEF123456789ghiJKL"),
        ("token ghp_ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789", "ghp_ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"),
        ("cookie=Zx9Ab3Cd7Ef1Gh5Ij2Kl8Mn4Op6Qr0StUv", "Zx9Ab3Cd7Ef1Gh5Ij2Kl8Mn4Op6Qr0StUv"),
        ("Serial Number: S5GXNF0R123456K", "S5GXNF0R123456K"),
        ("disk serial S5GXNF0R123456K ok", "S5GXNF0R123456K"),
        ("machine-id 4f1c2a7b9e8d4c3b2a1f0e9d8c7b6a5f", "4f1c2a7b9e8d4c3b2a1f0e9d8c7b6a5f"),
        ("boot 3a5d2c1e-7f9b-4a8c-9d0e-1f2a3b4c5d6e", "3a5d2c1e-7f9b-4a8c-9d0e-1f2a3b4c5d6e"),
        ("key: AAAAC3NzaC1lZDI1NTE5AAAAIOk9b2fXyZ8q7r6s5t4u3v2w1", "AAAAC3NzaC1lZDI1NTE5AAAAIOk9b2fXyZ8q7r6s5t4u3v2w1"),
        ("-----BEGIN OPENSSH PRIVATE KEY-----\nabc\n-----END OPENSSH PRIVATE KEY-----", "abc"),
    ]
    KEPT = [
        "Facet OS 1.1.0 (Bazzite) on Plasma 6.8.4, Nvidia 620.85.02",
        "Dec 14 11:02:03 started at 11:02:03",
        "image ghcr.io/seymour6000-beep/facet-os@sha256:24ba92f50f2af27b11b772748ddf1a446165f5e4f831f369284fb85e8ab1bc6d",
        "qml: file:///etc/xdg/quickshell/facet/ControlDeck.qml:120: TypeError: Cannot read property 'w' of null",
        "fedora 45.20261207",
        "DP-2 3440x1440 @ 165 Hz",
        "RTX 3060 Lite Hash Rate [10de:2504]",
    ]

    def test_personal_details_removed(self):
        for line, secret in self.GONE:
            self.assertNotIn(secret, red(line), line)

    def test_useful_details_kept(self):
        for line in self.KEPT:
            out = red(line)
            for word in ["1.1.0", "6.8.4", "620.85.02", "11:02:03", "sha256:24ba92f5", "ControlDeck.qml:120", "TypeError", "45.20261207", "3440x1440", "165 Hz", "10de:2504"]:
                if word in line:
                    self.assertIn(word, out, line)

    def test_many_lines_fast_and_clean(self):
        import time
        log = "\n".join(l for l, _ in self.GONE) * 300
        t = time.time(); out = red(log); self.assertLess(time.time() - t, 5)
        for _, secret in self.GONE:
            self.assertTrue(secret not in out, "leaked: " + secret)

class Script(unittest.TestCase):
    def test_detect_rate_limited_once_per_day(self):
        import tempfile, stat
        d = tempfile.mkdtemp()
        fake = os.path.join(d, "bin"); os.makedirs(fake)
        def mk(name, body):
            p = os.path.join(fake, name); open(p, "w").write("#!/bin/sh\n" + body + "\n"); os.chmod(p, 0o755)
        mk("journalctl", 'echo "[facet] shell exited with code 134 (failure 1 of 3)"; echo "qs: file:///etc/xdg/quickshell/facet/ControlDeck.qml:120: TypeError: Cannot read property w of null at 192.168.0.5"')
        mk("systemctl", 'case "$*" in *--failed*) echo "facet-scan.service loaded failed failed Weekly scan";; esac')
        for n in ("rpm-ostree", "lspci", "facet-display", "plasmashell", "nmcli", "hostname"): mk(n, "exit 0")
        env = {"PATH": fake + ":" + os.environ["PATH"], "FACET_REPORT_NO_NOTIFY": "1", "XDG_STATE_HOME": d, "FACET_NOW": "1000000"}
        r = self.run_report("detect", env=env)
        asks = [l for l in r.stdout.splitlines() if l.startswith("ASK ")]
        self.assertEqual(len(asks), 3, r.stdout + r.stderr)        # crash, QML error, failed job
        body = open(asks[1].split(" ", 1)[1]).read()
        self.assertIn("ControlDeck.qml:120", body)
        self.assertNotIn("192.168.0.5", body)
        r = self.run_report("detect", env=env)                       # same problems again: quiet
        self.assertEqual([l for l in r.stdout.splitlines() if l.startswith("ASK ")], [])
        env["FACET_NOW"] = str(1000000 + 86401)                      # next day: asks again
        r = self.run_report("detect", env=env)
        self.assertEqual(len([l for l in r.stdout.splitlines() if l.startswith("ASK ")]), 3)

    def test_frozen_startup_is_noticed_once(self):
        # 1.3.1: Greg's PC on Dec 14 — the desktop never came up after the password.
        import tempfile
        d = tempfile.mkdtemp()
        fake = os.path.join(d, "bin"); os.makedirs(fake)
        def mk(name, body):
            p = os.path.join(fake, name); open(p, "w").write("#!/bin/sh\n" + body + "\n"); os.chmod(p, 0o755)
        mk("journalctl", '''case "$*" in
  *--list-boots*) echo "-1 3f2a9c1e0b7d4e8f9a6b5c4d3e2f1a0b Mon 2026-12-14 20:17:31 AST Mon 2026-12-14 20:19:40 AST"; echo " 0 aa11bb22cc33dd44ee55ff6677889900 Mon 2026-12-14 20:20:05 AST";;
  *-b\ -1*--user*|*--user*-b\ -1*) echo "plasma-kwin_wayland.service: start operation timed out";;
  *-b\ -1*) echo "Dec 14 20:17:50 bazzite systemd[1]: Stopped plasma-login-kwin_wayland.service - KDE Window Manager (Login Manager Version)."
           echo "Dec 14 20:17:55 bazzite ksplashqml[5032]: This application failed to start because no Qt platform plugin could be initialized."
           echo "Dec 14 20:17:55 bazzite systemd-coredump[5041]: Process 5032 (ksplashqml) of user 1000 dumped core."
           echo "  Module libuuid.so.1 from rpm util-linux-2.42.4-1.fc45.x86_64"
           echo "Dec 14 20:17:50 bazzite org_kde_powerdevil[3137]: i2c_open_bus_basic Permission denied";;
esac''')
        mk("systemctl", "exit 0")
        for n in ("rpm-ostree", "lspci", "facet-display", "plasmashell", "nmcli", "hostname"): mk(n, "exit 0")
        env = {"PATH": fake + ":" + os.environ["PATH"], "FACET_REPORT_NO_NOTIFY": "1", "XDG_STATE_HOME": d, "FACET_NOW": "1000000"}
        r = self.run_report("detect", env=env)
        asks = [l for l in r.stdout.splitlines() if l.startswith("ASK ")]
        self.assertEqual(len(asks), 1, r.stdout + r.stderr)
        body = open(asks[0].split(" ", 1)[1]).read()
        self.assertIn("Desktop didn't start after signing in", body)
        self.assertIn("no Qt platform plugin", body)
        self.assertIn("plasma-login-kwin_wayland", body)
        self.assertIn("start operation timed out", body)          # the session's own log
        self.assertNotIn("Module libuuid", body)                   # backtrace noise left out
        self.assertNotIn("i2c_open_bus", body)
        env["FACET_NOW"] = str(1000000 + 3 * 86400)                # same start-up, days later: not again
        r = self.run_report("detect", env=env)
        self.assertEqual([l for l in r.stdout.splitlines() if l.startswith("ASK ")], [])

    def run_report(self, *args, env=None, stdin=None):
        e = dict(os.environ, FACET_REDACT=os.path.join(SF, "usr/libexec/facet/redact.py"), XDG_STATE_HOME="/tmp/facet-report-test")
        e.update(env or {})
        return subprocess.run([os.path.join(SF, "usr/bin/facet-report")] + list(args), capture_output=True, text=True, env=e, input=stdin)

    def test_url_is_prefilled_and_short_enough(self):
        body = "## What happened\nThe Facet shell crashed.\n\n" + "log line with detail\n" * 2000
        r = self.run_report("url", "Shell crashed", env={"FACET_REPORT_BODY": body})
        self.assertEqual(r.returncode, 0, r.stderr)
        url = r.stdout.strip()
        self.assertTrue(url.startswith("https://github.com/seymour6000-beep/facet-os/issues/new?"))
        self.assertLessEqual(len(url), 7500)
        q = urllib.parse.parse_qs(urllib.parse.urlparse(url).query)
        self.assertEqual(q["title"][0], "Shell crashed")
        self.assertEqual(q["labels"][0], "auto-report")
        self.assertIn("The Facet shell crashed.", q["body"][0])
        self.assertIn("trimmed", q["body"][0])

    def test_url_redacts_even_if_body_not_reviewed(self):
        r = self.run_report("url", "Problem on DESKTOP-GREG42", env={"FACET_REPORT_BODY": "ip 192.168.1.5 mail a@b.com", "FACET_REPORT_HOST": "DESKTOP-GREG42"})
        url = urllib.parse.unquote_plus(r.stdout)
        for s in ["192.168.1.5", "a@b.com", "DESKTOP-GREG42"]:
            self.assertNotIn(s, url)

    def test_no_secrets_or_tokens_stored(self):
        src = open(os.path.join(SF, "usr/bin/facet-report")).read()
        self.assertNotIn("GITHUB_TOKEN", src)
        self.assertNotIn("api.github.com", src)   # opens a pre-filled page; you press Submit yourself

if __name__ == "__main__":
    unittest.main()
