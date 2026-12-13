"""Tests for facet-net using a fake nmcli (tests/fake/nmcli)."""
import sys; sys.dont_write_bytecode = True
import json, os, subprocess, sys, tempfile, unittest, importlib.util, importlib.machinery

HERE = os.path.dirname(os.path.abspath(__file__))
NET = os.path.join(HERE, "..", "system_files", "usr", "bin", "facet-net")
FAKE = os.path.join(HERE, "fake", "nmcli")

loader = importlib.machinery.SourceFileLoader("facet_net", NET)
spec = importlib.util.spec_from_loader("facet_net", loader)
fn = importlib.util.module_from_spec(spec)
loader.exec_module(fn)


def run(*args, stdin="", scenario="normal"):
    log = tempfile.mktemp()
    env = dict(os.environ, FACET_NMCLI=FAKE, FAKE_LOG=log, FAKE_SCENARIO=scenario)
    p = subprocess.run([sys.executable, NET] + list(args), input=stdin, capture_output=True, text=True, env=env)
    calls = []
    if os.path.exists(log):
        with open(log) as fh:
            calls = fh.read().splitlines()
    return p.returncode, json.loads(p.stdout), calls


class Parse(unittest.TestCase):
    def test_split_escaped(self):
        self.assertEqual(fn.split_terse(r"*:My\:Net:80:WPA2"), ["*", "My:Net", "80", "WPA2"])
        self.assertEqual(fn.split_terse(r" :back\\slash:5:"), [" ", "back\\slash", "5", ""])
        self.assertEqual(fn.split_terse("a::b"), ["a", "", "b"])

    def test_friendly(self):
        self.assertIn("Wrong password", fn.friendly_error("Error: Connection activation failed: Secrets were required, but not provided."))


class Commands(unittest.TestCase):
    def test_status(self):
        code, out, _ = run("status")
        self.assertEqual(code, 0)
        self.assertTrue(out["wifiEnabled"]); self.assertTrue(out["hasWifi"])
        self.assertEqual(out["activeSsid"], "Home:WiFi"); self.assertEqual(out["activeSignal"], 82)
        self.assertEqual(out["connectivity"], "full"); self.assertFalse(out["wired"])

    def test_scan_dedupes_sorts(self):
        code, out, calls = run("scan", "--rescan")
        nets = out["networks"]
        names = [n["ssid"] for n in nets]
        self.assertEqual(names[0], "Home:WiFi")             # active first
        self.assertEqual(names.count("Cafe"), 1)            # deduped
        self.assertNotIn("", names)                         # hidden skipped
        cafe = next(n for n in nets if n["ssid"] == "Cafe")
        self.assertEqual(cafe["signal"], 70); self.assertFalse(cafe["secure"])
        self.assertTrue(next(n for n in nets if n["ssid"] == "Office")["saved"])
        self.assertTrue(next(n for n in nets if n["ssid"] == "eduroam")["enterprise"])
        self.assertFalse(next(n for n in nets if n["ssid"] == "Cafe")["enterprise"])
        self.assertTrue(any("--rescan yes" in c for c in calls))

    def test_connect_new_with_password_from_stdin(self):
        code, out, calls = run("connect", "Neighbour 5G", "--stdin-password", stdin="s3cret pass\n")
        self.assertEqual(code, 0, out); self.assertTrue(out["ok"])
        self.assertIn("device wifi connect Neighbour 5G password s3cret pass", " ".join(calls))

    def test_connect_saved_uses_profile(self):
        code, out, calls = run("connect", "Office", "--stdin-password", stdin="\n")
        self.assertTrue(out["ok"])
        self.assertTrue(any("connection up id Office" in c for c in calls))

    def test_wrong_password_cleans_up(self):
        code, out, calls = run("connect", "Neighbour 5G", "--stdin-password", stdin="bad\n", scenario="badpw")
        self.assertEqual(code, 1); self.assertFalse(out["ok"])
        self.assertIn("Wrong password", out["message"])
        self.assertTrue(any("connection delete id Neighbour 5G" in c for c in calls))

    def test_hidden(self):
        code, out, calls = run("connect", "Secret", "--hidden", "--stdin-password", stdin="pw\n")
        self.assertTrue(any(c.endswith("hidden yes") for c in calls))

    def test_radio_disconnect_forget(self):
        self.assertTrue(run("radio", "off")[1]["ok"])
        self.assertFalse(run("radio", "maybe")[1]["ok"])
        code, out, calls = run("disconnect")
        self.assertTrue(out["ok"]); self.assertTrue(any("device disconnect wlp3s0" in c for c in calls))
        self.assertTrue(run("forget", "Office")[1]["ok"])

    def test_no_wifi_adapter(self):
        code, out, _ = run("status", scenario="wired")
        self.assertFalse(out["hasWifi"]); self.assertTrue(out["wired"]); self.assertEqual(out["wiredName"], "Wired connection 1")
        self.assertFalse(run("disconnect", scenario="wired")[1]["ok"])

    def test_missing_nmcli(self):
        env = dict(os.environ, FACET_NMCLI="/nonexistent/nmcli")
        p = subprocess.run([sys.executable, NET, "status"], capture_output=True, text=True, env=env)
        out = json.loads(p.stdout)
        self.assertFalse(out["hasWifi"]); self.assertEqual(out["connectivity"], "unknown")


if __name__ == "__main__":
    unittest.main(verbosity=1)
