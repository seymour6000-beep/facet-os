"""Taskbar weather (1.6.0): facet-weather against a fake Open-Meteo server.

Covers a normal reading, the 14-minute cache, going offline (last reading kept,
marked stale), no data at all (item stays hidden), °F, switching it off,
choosing a town, and that Amherst, Nova Scotia is the default.
"""
import http.server
import json
import os
import subprocess
import sys
import tempfile
import threading
import time
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOOL = os.path.join(ROOT, "system_files/usr/bin/facet-weather")
SAMPLE = os.path.join(ROOT, "tests/fixtures/open-meteo-amherst.json")
GEO = os.path.join(ROOT, "tests/fixtures/open-meteo-geocode-amherst.json")


class Fake(http.server.BaseHTTPRequestHandler):
    hits = []
    down = False

    def do_GET(self):
        Fake.hits.append(self.path)
        if Fake.down:
            self.send_response(503)
            self.end_headers()
            return
        src = GEO if self.path.startswith("/geo") else SAMPLE
        with open(src, "rb") as f:
            body = f.read()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass


class WeatherTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.srv = http.server.HTTPServer(("127.0.0.1", 0), Fake)
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()
        cls.base = "http://127.0.0.1:%d" % cls.srv.server_address[1]

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown()

    def setUp(self):
        self.home = tempfile.mkdtemp()
        Fake.hits, Fake.down = [], False

    def run_tool(self, *args, down=None):
        if down is not None:
            Fake.down = down
        env = dict(os.environ, HOME=self.home, XDG_CONFIG_HOME=self.home + "/.config", XDG_CACHE_HOME=self.home + "/.cache",
                   FACET_WEATHER_URL=self.base + "/forecast", FACET_GEO_URL=self.base + "/geo")
        p = subprocess.run([sys.executable, "-I", TOOL] + list(args), capture_output=True, text=True, env=env, timeout=30)
        self.assertEqual(p.returncode, 0, p.stderr)
        return json.loads(p.stdout)

    def test_default_is_amherst_ns(self):
        c = self.run_tool("config")
        self.assertEqual((c["place"], c["region"], c["country"]), ("Amherst", "Nova Scotia", "Canada"))
        self.assertAlmostEqual(c["lat"], 45.83, places=1)     # not Amherst MA (42.4) or NY (43.0)
        self.assertAlmostEqual(c["lon"], -64.21, places=1)
        self.assertEqual(c["unit"], "c")
        self.run_tool("now")
        self.assertIn("latitude=45.8334", Fake.hits[0])
        self.assertIn("longitude=-64.2130", Fake.hits[0])
        self.assertNotIn("fahrenheit", Fake.hits[0])

    def test_reading(self):
        d = self.run_tool("now")
        self.assertTrue(d["ok"])
        self.assertFalse(d["stale"])
        self.assertEqual(d["place"], "Amherst")
        cur = d["current"]
        self.assertEqual(cur["temp"], -3)
        self.assertEqual(cur["feels"], -9)
        self.assertEqual(cur["word"], "Light snow")
        self.assertEqual(cur["icon"], "snow")
        self.assertEqual(cur["windDir"], "W")
        self.assertEqual(cur["windUnit"], "km/h")
        self.assertEqual(len(d["hourly"]), 12)
        self.assertEqual(d["hourly"][0]["label"], "Now")
        self.assertEqual(d["hourly"][1]["label"], "4 PM")
        self.assertEqual(d["hourly"][4]["icon"], "partly-night")      # after dark
        self.assertEqual(len(d["daily"]), 5)
        self.assertEqual(d["daily"][0]["label"], "Today")
        self.assertEqual(d["daily"][1]["label"], "Wed")
        self.assertEqual((d["high"], d["low"]), (-1, -8))
        for h in d["hourly"] + d["daily"]:
            self.assertTrue(os.path.isfile(os.path.join(ROOT, "system_files/usr/share/facet/icons/weather-%s.svg" % h["icon"])), h["icon"])

    def test_cache_then_offline_then_no_data(self):
        self.run_tool("now")
        self.run_tool("now")
        self.assertEqual(len(Fake.hits), 1, "second ask within 14 minutes uses the cache")
        d = self.run_tool("now", "--force", down=True)
        self.assertTrue(d["ok"])
        self.assertTrue(d["stale"], "offline: last reading, greyed")
        self.assertEqual(d["current"]["temp"], -3)
        # a brand-new account that's offline: no data, the item stays hidden
        self.home = tempfile.mkdtemp()
        d = self.run_tool("now", down=True)
        self.assertFalse(d["ok"])
        self.assertTrue(d.get("nodata"))

    def test_fahrenheit_and_switch_off(self):
        self.run_tool("set", "unit", "f")
        self.run_tool("now")
        self.assertIn("temperature_unit=fahrenheit", Fake.hits[-1])
        self.assertIn("wind_speed_unit=mph", Fake.hits[-1])
        self.assertEqual(self.run_tool("now")["current"]["windUnit"], "mph")
        self.run_tool("set", "enabled", "off")
        self.assertEqual(self.run_tool("now"), {"ok": False, "enabled": False})
        self.run_tool("set", "enabled", "on")
        self.assertTrue(self.run_tool("now")["ok"])

    def test_search_and_choose_town(self):
        res = self.run_tool("search", "Amherst")
        self.assertEqual(res[0]["region"], "Nova Scotia")
        self.run_tool("set", "place", "Moncton", "New Brunswick", "Canada", "46.09", "-64.80")
        c = self.run_tool("config")
        self.assertEqual(c["place"], "Moncton")
        self.run_tool("now")
        self.assertIn("latitude=46.0900", Fake.hits[-1])
        # bad input is refused, the old town is kept
        env = dict(os.environ, HOME=self.home, XDG_CONFIG_HOME=self.home + "/.config")
        p = subprocess.run([sys.executable, "-I", TOOL, "set", "place", "X", "", "", "999", "0"], capture_output=True, env=env)
        self.assertNotEqual(p.returncode, 0)
        self.assertEqual(self.run_tool("config")["place"], "Moncton")

    def test_search_offline(self):
        self.assertEqual(self.run_tool("search", "Amherst", down=True), {"ok": False, "error": "offline"})


if __name__ == "__main__":
    unittest.main()
