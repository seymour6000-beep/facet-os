#!/usr/bin/env python3
"""Vertex OS 4.4.0 (the games screen in Vertex's own look) and 4.4.1 (storm warnings).
The warnings come in the shape Environment Canada's own feed has (checked against the
env_canada library that Home Assistant uses)."""
import copy
import http.server
import json
import os
import re
import subprocess
import sys
import tempfile
import threading
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
USR = os.path.join(HERE, "..", "system_files", "usr")
QS = os.path.join(USR, "share/vertex/quickshell/facet")
SAMPLE = json.load(open(os.path.join(HERE, "fixtures/ec-alerts-amherst.json")))


def read(*p):
    with open(os.path.join(*p), encoding="utf-8") as f:
        return f.read()


class Fake(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        s = self.server
        s.hits.append(self.path)
        self.send_response(503 if s.answer is None else 200)
        self.end_headers()
        if s.answer is not None:
            self.wfile.write(s.answer if isinstance(s.answer, bytes) else json.dumps(s.answer).encode())

    def log_message(self, *a):
        pass


class Alerts(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.t = t.name
        os.makedirs(self.t + "/bin")
        with open(self.t + "/bin/notify-send", "w") as f:
            f.write('#!/bin/sh\nprintf "%%s|" "$@" >> %s/log\necho >> %s/log\n' % (self.t, self.t))
        os.chmod(self.t + "/bin/notify-send", 0o755)
        self.srv = http.server.HTTPServer(("127.0.0.1", 0), Fake)
        self.srv.hits, self.srv.answer = [], copy.deepcopy(SAMPLE)
        threading.Thread(target=self.srv.serve_forever, daemon=True).start()
        self.addCleanup(self.srv.server_close)
        self.addCleanup(self.srv.shutdown)
        self.env = dict(os.environ, HOME=self.t, XDG_CONFIG_HOME=self.t + "/c", XDG_CACHE_HOME=self.t + "/k", TZ="America/Halifax",
                        PATH=self.t + "/bin:" + os.environ["PATH"], FACET_ALERTS_URL="http://127.0.0.1:%d/geomet" % self.srv.server_port)

    def ask(self, *a, later=0):
        if later:
            p = self.t + "/k/facet/weather-alerts.json"
            c = json.load(open(p))
            c["checked"] = c.get("checked", 0) - later
            c["asked"] -= later
            json.dump(c, open(p, "w"))
        r = subprocess.run([sys.executable, "-I", USR + "/bin/facet-weather", *a], env=self.env, capture_output=True, text=True, timeout=30)
        self.assertEqual(r.returncode, 0, r.stderr)
        return json.loads(r.stdout)

    def log(self):
        p = self.t + "/log"
        return read(p).splitlines() if os.path.exists(p) else []

    def test_only_what_covers_your_town(self):
        r = self.ask("alerts")
        self.assertEqual([(a["title"], a["kind"], a["colour"]) for a in r["alerts"]],
                         [("Snowfall warning", "warning", "orange"), ("Special weather statement", "statement", "")])       # not Cape Breton's, not the one that ended
        self.assertTrue(r["ok"] and r["covered"])
        self.assertTrue(r["alerts"][0]["when"].startswith("Until "))
        self.assertIn("TYPENAMES=Current-Alerts", self.srv.hits[0])
        self.assertRegex(self.srv.hits[0], r"BBOX=45\.\d+%2C-64\.\d+%2C46\.\d+%2C-63\.\d+")

    def test_pops_up_once_and_again_only_if_worse(self):
        self.ask("alerts", "--notify")
        self.ask("alerts", "--notify", later=900)
        self.assertEqual(sum("Snowfall warning" in l for l in self.log()), 1)
        self.assertFalse(any("statement" in l for l in self.log()))              # those wait in the flyout
        self.srv.answer["features"][0]["properties"]["risk_colour_en"] = "red"
        self.ask("alerts", "--notify", later=900)
        self.ask("alerts", "--notify", later=900)
        self.assertEqual(sum("Snowfall warning" in l for l in self.log()), 2)
        self.assertIn("critical", " ".join(self.log()))
        self.srv.answer["features"][0]["properties"]["risk_colour_en"] = "yellow"
        self.ask("alerts", "--notify", later=900)
        self.assertEqual(sum("Snowfall warning" in l for l in self.log()), 2)

    def test_offline_keeps_it_and_says_when_it_cannot_know(self):
        self.ask("alerts")
        n = len(self.srv.hits)
        self.ask("alerts")
        self.assertEqual(len(self.srv.hits), n)                                   # not more than every 8 minutes
        self.srv.answer = None
        r = self.ask("alerts", later=900)
        self.assertTrue(r["ok"] and r["alerts"])
        r = self.ask("alerts", later=4000)
        self.assertEqual((r["ok"], len(r["alerts"])), (False, 2))
        for odd in (b"<html>busy</html>", {"type": "ExceptionReport"}, [], {"type": "FeatureCollection"}):
            self.srv.answer = odd
            self.assertEqual(len(self.ask("alerts", later=1)["alerts"]), 2)       # an odd answer never reads as "all clear"

    def test_over_is_over(self):
        p = self.srv.answer["features"][0]["properties"]
        stamp = lambda s: time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() + s))
        # the storm lasts longer than forecast: still in force, so still shown
        p.update(event_end_datetime=stamp(-600), expiration_datetime=stamp(7200))
        a = self.ask("alerts")["alerts"][0]
        self.assertEqual((a["title"], a["when"]), ("Snowfall warning", ""))
        p.update(event_end_datetime=stamp(2), expiration_datetime=stamp(1))
        self.ask("alerts", later=900)
        self.assertEqual(self.ask("alerts")["alerts"][0]["title"], "Snowfall warning")
        time.sleep(2.2)
        self.assertNotIn("Snowfall warning", [a["title"] for a in self.ask("alerts")["alerts"]])
        self.srv.answer = {"type": "FeatureCollection", "features": []}
        self.assertEqual(self.ask("alerts", later=900)["alerts"], [])

    def test_garbage_in_the_feed(self):
        good = self.srv.answer["features"][0]
        self.srv.answer["features"] = [None, 5, {}, {"properties": []}, {"geometry": {"type": "Polygon", "coordinates": [[["a", 1]]]}, "properties": {"alert_type": "warning"}},
                                       {"geometry": good["geometry"], "properties": {"alert_type": "warning", "alert_name_en": None}},
                                       {"geometry": good["geometry"], "properties": dict(good["properties"], risk_colour_en=7, expiration_datetime="x", event_end_datetime=[], alert_text_en=3)}]
        r = self.ask("alerts", "--notify")
        self.assertEqual([(a["title"], a["colour"], a["when"]) for a in r["alerts"]], [("Snowfall warning", "orange", "")])
        self.assertFalse(r["ok"])                                                 # couldn't read all of it: says so

    def test_what_it_cannot_read_is_never_all_clear(self):
        self.ask("alerts")
        def odd(change):
            self.srv.answer = copy.deepcopy(SAMPLE)
            for f in self.srv.answer["features"]:
                change(f)
            return self.ask("alerts", later=4000)
        for change in (lambda f: f.update(geometry=None), lambda f: f["properties"].pop("alert_name_en"), lambda f: f.update(properties=None),
                       lambda f: f["properties"].update(kind=f["properties"].pop("alert_type"))):
            r = odd(change)
            self.assertFalse(r["ok"])
            self.assertIn("Snowfall warning", [a["title"] for a in r["alerts"]])     # what it knew stays
        r = odd(lambda f: f["properties"].update(alert_type="notice", alert_name_en="blizzard notice"))
        self.assertIn("Blizzard notice", [a["title"] for a in r["alerts"]])          # a kind it doesn't know is shown

    def test_a_full_drive_means_no_endless_pop_ups(self):
        os.makedirs(self.t + "/k")
        open(self.t + "/k/facet", "w").close()                                       # its folder can't be made
        for _ in range(3):
            self.assertEqual(self.ask("alerts", "--notify")["alerts"][0]["title"], "Snowfall warning")
        self.assertEqual(self.log(), [])

    def test_text_is_only_text(self):
        self.srv.answer["features"][0]["properties"].update(alert_text_en="<a href='x'>Heavy\u00a0snow\tis on\x00 its way</a> to you today", alert_name_en="snowfall\x1b warning")
        self.ask("alerts", "--notify")
        self.assertEqual(len([l for l in self.log() if "Snowfall warning" in l]), 1)
        self.assertNotRegex(" ".join(self.log()), "[<>\x00\x1b]")
        self.assertIn("Heavy snow is on its way", " ".join(self.log()))

    def test_the_next_storm_pops_up_too(self):
        pops = lambda: sum("Snowfall warning" in l for l in self.log())

        def hours(n):              # everything the PC remembers is n hours older
            p = self.t + "/k/facet/weather-alerts.json"
            c = json.load(open(p))
            c["checked"] -= n * 3600
            c["asked"] -= n * 3600
            c["seen"] = {k: [v[0], v[1] and v[1] - n * 3600] for k, v in c["seen"].items()}
            json.dump(c, open(p, "w"))
        self.ask("alerts", "--notify")
        for _ in range(3):         # the PC off overnight, the same storm still on
            hours(13)
            self.ask("alerts", "--notify")
        self.assertEqual(pops(), 1)
        storm, self.srv.answer = self.srv.answer, None
        hours(13)
        self.ask("alerts", "--notify")                      # offline isn't "gone"
        self.srv.answer = {"type": "FeatureCollection", "features": []}
        hours(1)
        self.ask("alerts", "--notify")                      # now it is
        self.srv.answer = storm
        hours(2)
        self.ask("alerts", "--notify")                      # back within hours: the same one
        self.assertEqual(pops(), 1)
        self.srv.answer = {"type": "FeatureCollection", "features": []}
        hours(1)
        self.ask("alerts", "--notify")
        self.srv.answer = storm
        hours(13)
        self.ask("alerts", "--notify")                      # the next storm
        self.assertEqual(pops(), 2)

    def test_unsure_says_so_at_once(self):
        self.ask("alerts")
        self.srv.answer["features"].append({"geometry": None, "properties": {}})
        self.assertFalse(self.ask("alerts", later=900)["ok"])
        self.srv.answer["features"].pop()
        self.assertTrue(self.ask("alerts", later=900)["ok"])

    def test_towns_elsewhere_and_weather_off(self):
        self.ask("set", "place", "Bangor", "Maine", "United States", "44.80", "-68.77")
        self.assertEqual(self.ask("alerts"), {"ok": True, "covered": False, "alerts": []})
        self.ask("set", "place", "Amherst", "Nova Scotia", "Canada", "45.8334", "-64.213")
        self.ask("set", "enabled", "off")
        self.assertEqual(self.ask("alerts")["alerts"], [])
        self.assertEqual(self.srv.hits, [])

    def test_holes_and_many_parts(self):
        ring = lambda a, b, c, d: [[a, b], [c, b], [c, d], [a, d], [a, b]]
        f = self.srv.answer["features"][0]
        self.srv.answer["features"] = [f]
        f["geometry"] = {"type": "Polygon", "coordinates": [ring(-66, 44, -62, 48), ring(-64.5, 45.7, -64.0, 46.0)]}
        self.assertEqual(self.ask("alerts")["alerts"], [])
        f["geometry"] = {"type": "MultiPolygon", "coordinates": [[ring(-61, 44, -60, 45)], [ring(-64.5, 45.7, -64.0, 46.0)]]}
        self.assertEqual(len(self.ask("alerts", later=900)["alerts"]), 1)

    def test_in_the_shell(self):
        self.assertIn("Weather.storm !== null", read(QS, "Taskbar.qml"))
        self.assertIn("Couldn't check for storm warnings", read(QS, "WeatherFlyout.qml"))
        self.assertTrue(os.path.exists(USR + "/share/facet/icons/warning.svg"))


class Games(unittest.TestCase):
    q = read(QS, "BigScreen.qml")

    def test_vertex_look(self):
        for part in ("id: topBar", "id: info", "id: strip"):
            self.assertRegex(self.q, r"Card \{\n\s+" + part)
        self.assertIn("component Card: VCard", self.q)
        self.assertNotIn("onPicture", self.q)                                     # it's on glass now: your theme

    def test_still_does_what_it_did(self):
        for s in ('steam("steam://rungameid/")', "gamepad.py", '"steam://gameproperties/"', "KeepAwake.qml", '"steam_app_" + win.starting.appid', '[Qt.Key_Escape]: "back"'):
            self.assertIn(s, self.q)
        self.assertEqual(len(re.findall(r'word === "(?:left|right|ok|options|prev|next|back|up|down)"', self.q)), 13)


if __name__ == "__main__":
    unittest.main(verbosity=1)
