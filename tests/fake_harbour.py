#!/usr/bin/env python3
"""A stand-in for Harbour, with the parts Alloy uses (3.3): the code, the lights, a lock, the heat.

  fake_harbour.py PORT LOG      the code is always 246810 and is approved after 1 second
"""
import json
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PASS = "stand-in-pass-" + "a" * 20
LIGHTS = [("light.sofa", "Sofa", "Living room"), ("light.lamp", "Lamp", "Living room"), ("light.kitchen", "Kitchen", "Kitchen"), ("light.porch", "Porch", "Porch"), ("light.bed", "Bed", "Bedroom"), ("light.gone", "Old one", "Kitchen")]
state = {"light.sofa": {"on": True, "online": True, "bri": 70, "color": "#ffa757", "temp": 2700}, "light.lamp": {"on": True, "online": True, "bri": 50, "color": "#ff6400"}, "light.kitchen": {"on": False, "online": True, "bri": 80, "color": None},
         "light.porch": {"on": False, "online": False}, "light.bed": {"on": True, "online": True, "bri": 35, "color": "#ffd2a0"}}
other = {"lock.front": {"id": "lock.front", "kind": "lock", "online": True, "locked": True}, "climate.heat": {"id": "climate.heat", "kind": "thermostat", "online": True, "temp": 20.5, "target": 21, "min": 7, "max": 30, "step": 0.5, "mode": "heat", "unit": "°C"},
         "switch.tree": {"id": "switch.tree", "kind": "plug", "online": True, "on": True}}
DATA = {"hub-lights": json.dumps([{"id": i, "name": n, "room": r} for i, n, r in LIGHTS] + [{"id": "light.X;rm", "name": "bad"}, 7]), "hub-removed": json.dumps(["light.gone"]),
        "hub-others": json.dumps([{"id": "lock.front", "name": "Front door"}, {"id": "climate.heat", "name": "Heat"}, {"id": "switch.tree", "name": "Christmas tree"}, {"id": "camera.x", "name": "no"}]),
        "hub-scenes": json.dumps({"Cozy": {"light.sofa": {"on": True, "bri": 30, "color": "#ff9900"}, "light.lamp": {"on": False}}})}
CAR = {"id": "car1", "name": "Maverick", "fuel": 68, "charge": None, "range": 410, "rangeUnit": "km", "odometer": 8214, "odometerUnit": "km", "locked": True, "doorsOpen": False, "windowsOpen": False, "running": False, "oil": 87, "battery": 82, "outside": -3, "outsideUnit": "°C",
       "tires": {k: {"name": "x", "pressure": "240 kPa", "low": False} for k in ("frontLeft", "frontRight", "rearLeft", "rearRight")}}
begun = {}


class Page(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def out(self, code, d, **more):
        b = json.dumps(d).encode()
        self.send_response(code)
        for k, v in more.items():
            self.send_header(k.replace("_", "-"), v)
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def mine(self):
        if "lumora_sid=" + PASS in (self.headers.get("Cookie") or ""):
            return True
        self.out(401, {"error": "signed_out", "message": "Please sign in."})
        return False

    def do_GET(self):
        if self.path == "/api/boot":
            signed = "lumora_sid=" + PASS in (self.headers.get("Cookie") or "")
            self.out(200, {"server": True, "version": "11.1.0", "user": {"name": "Greg"} if signed else None, "data": DATA if signed else None})
        elif self.path == "/api/vehicles":
            if self.mine():
                try:
                    with open(sys.argv[2] + ".car") as f:        # a test's own car, or none
                        c = json.load(f)
                except OSError:
                    c = {}
                self.out(404, {"error": "not_found"}) if c is None else self.out(200, {"vehicles": [{**CAR, "at": time.time() * 1000, **c}]})
        elif self.path == "/api/events" and self.mine():
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.end_headers()
            time.sleep(600)
        elif self.path != "/api/events":
            self.out(404, {})

    def do_POST(self):
        b = json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)) or b"{}")
        if self.headers.get("X-Requested-With") != "lumora":
            return self.out(403, {"message": "Request blocked."})
        if self.path == "/api/tv/start":
            begun["at"] = time.time()
            return self.out(200, {"code": "246810", "secret": "s" * 32, "expiresIn": 300})
        if self.path == "/api/tv/poll":
            if b.get("secret") != "s" * 32 or time.time() - begun.get("at", 0) < 1:
                return self.out(200, {"pending": True})
            return self.out(200, {"user": {"name": "Greg"}}, Set_Cookie="lumora_sid=" + PASS + "; Path=/; HttpOnly; SameSite=Lax")
        if not self.mine():
            return None
        with open(sys.argv[2], "a") as f:
            f.write(self.path + " " + json.dumps(b) + "\n")
        if self.path == "/api/devices/state":
            return self.out(200, {"states": {i: state[i] for i in b["ids"] if i in state}})
        if self.path == "/api/others/state":
            return self.out(200, {"states": {i: other[i] for i in b["ids"] if i in other}})
        p = self.path.split("/")
        if len(p) == 5 and p[4] == "set" and p[3] in state:
            state[p[3]].update(b)
        elif len(p) == 5 and p[4] == "set" and p[3] in other:
            other[p[3]].update(b)
        return self.out(200, {"ok": True})


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), Page).serve_forever()
