#!/usr/bin/env python3
"""3.4: a stand-in for Ford: the sign-in page, its keys (each refresh key works once) and the truck's
data, in the shape a real owner's answer had.   fake_ford.py PORT LOG     LOG.truck: what to change"""
import json
import sys
import time
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT, LOG = int(sys.argv[1]), sys.argv[2]
ID, SECRET = "pretend-client-id", "pretend-client-secret"
good = {"codes": {}, "access": set(), "refresh": set(), "n": 0}


def at(v, **k):
    return dict({"updateTime": "2026-12-31T20:00:00Z", "oemCorrelationId": "x", "value": v}, **k)


def truck():
    W, D = ("FRONT_LEFT", "FRONT_RIGHT", "REAR_LEFT", "REAR_RIGHT"), ("FRONT_LEFT", "FRONT_RIGHT", "REAR_LEFT", "REAR_RIGHT")
    m = {"fuelLevel": at(68.4), "fuelRange": at(410.2), "odometer": at(8214.0), "oilLifeRemaining": at(87.0), "batteryStateOfCharge": at(82.0, vehicleBattery="PRIMARY_BATTERY"), "outsideTemperature": at(-3.25),
         "ignitionStatus": at("OFF"), "hoodStatus": at("CLOSED"), "displaySystemOfMeasure": at("METRIC"), "position": at({"location": {"lat": 45.816, "lon": -64.213}}),
         "doorLockStatus": [at("UNKNOWN", vehicleDoor="TAILGATE"), at("LOCKED", vehicleDoor="ALL_DOORS")], "doorStatus": [at("CLOSED", vehicleDoor=d) for d in D] + [at("CLOSED", vehicleDoor="TAILGATE")],
         "windowStatus": [at({"doubleRange": {"lowerBound": 0.0, "upperBound": 0.0}}, vehicleWindow="UNSPECIFIED_FRONT")],
         "tirePressure": [at(240.0 + i, vehicleWheel=w, **{"wheelPlacardFront" if i < 2 else "wheelPlacardRear": 241.3}) for i, w in enumerate(W)], "tirePressureStatus": [at("NORMAL", vehicleWheel=w) for w in W]}
    d = {"vin": "3FTTTESTTESTTEST1", "updateTime": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "metrics": m}
    try:
        with open(LOG + ".truck") as f:
            for k, v in json.load(f).items():
                if k == "_":
                    return v
                if v is None:
                    m.pop(k, None)
                else:
                    m[k] = v
    except OSError:
        pass
    return d


class Ford(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def out(self, code, d, **head):
        b = json.dumps(d).encode()
        self.send_response(code)
        for k, v in head.items():
            self.send_header(k.replace("_", "-"), v)
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def key(self):
        good["n"] += 1
        a, r = "access-%d" % good["n"], "refresh-%d" % good["n"]
        good["access"].add(a)
        good["refresh"].add(r)
        return {"access_token": a, "refresh_token": r, "expires_in": 1200, "token_type": "Bearer"}

    def say(self, line):
        with open(LOG, "a") as f:
            f.write(line + "\n")

    def do_GET(self):
        u = urllib.parse.urlsplit(self.path)
        q = dict(urllib.parse.parse_qsl(u.query))
        if u.path.endswith("/auth/init"):           # you sign in, and Ford sends you back
            if q.get("client_id") != ID or len(q.get("state", "")) > 16:
                return self.out(400, {"error": "invalid_request"})
            c = "code-%d" % (len(good["codes"]) + 1)
            good["codes"][c] = q["redirect_uri"]
            self.say("signed in")
            return self.out(302, {}, Location=q["redirect_uri"] + "?" + urllib.parse.urlencode({"code": c, "state": q["state"]}))
        self.say("GET " + u.path.rsplit("/", 1)[-1])
        if (self.headers.get("Authorization") or "")[7:] not in good["access"]:
            return self.out(401, {"message": "no"})
        if u.path.endswith("/garage"):
            return self.out(200, {"vin": "3FTTTESTTESTTEST1", "vehicleType": "2026 Maverick", "modelName": "Maverick", "modelYear": "2026", "make": "Ford", "engineType": "ICE"})
        if u.path.endswith("/telemetry"):
            d = truck()
            if isinstance(d, dict) and "status" in d:
                return self.out(d["status"], {}, **d.get("head", {}))
            return self.out(200, d)
        self.out(404, {})

    def do_POST(self):
        q = dict(urllib.parse.parse_qsl(self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode()))
        self.say("POST " + q.get("grant_type", "?"))
        if q.get("expire"):                         # (a test: every access key stops working)
            good["access"].clear()
            return self.out(200, {})
        if q.get("forget"):
            good["access"].clear()
            good["refresh"].clear()
            return self.out(200, {})
        if q.get("client_id") != ID or q.get("client_secret") != SECRET:
            return self.out(401, {"error": "invalid_client"})
        if q.get("grant_type") == "authorization_code" and good["codes"].pop(q.get("code"), None) == q.get("redirect_uri"):
            return self.out(200, self.key())
        if q.get("grant_type") == "refresh_token" and q.get("refresh_token") in good["refresh"]:
            good["refresh"].discard(q["refresh_token"])
            return self.out(200, self.key())
        self.out(400, {"error": "invalid_grant", "error_description": "no"})


ThreadingHTTPServer(("127.0.0.1", PORT), Ford).serve_forever()
