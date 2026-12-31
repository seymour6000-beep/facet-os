#!/usr/bin/python3 -I
"""dash.py — the truck dashboard for a tablet or phone (3.3).

  dash.py serve      the page, on this PC's port 8787, while the switch in the Logbook is on
  dash.py where      {"address": "http://192.168.1.20:8787"} as JSON

Open the address in any browser on your home network while you drive. It only shows: there is
nothing on it that can change anything on this PC. It answers devices on your own network only,
and the firewall only lets them in on networks you've marked as home (zone facet-home).
The figures come from the Logbook's add-on, through /dev/shm/alloy-truck.json.
"""
import ipaddress
import json
import os
import socket
import stat
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(os.environ.get("ALLOY_DASH_PORT") or 8787)
LIVE = os.environ.get("ALLOY_DASH_LIVE") or "/dev/shm/alloy-truck.json"
HERE = os.environ.get("ALLOY_DASH_DIR") or "/usr/share/alloy/dash"
FONTS = os.environ.get("ALLOY_FONT_DIR") or "/usr/share/fonts/barlow"
FILES = {"/": (HERE, "index.html", "text/html; charset=utf-8"), "/medium.ttf": (FONTS, "Barlow-Medium.ttf", "font/ttf"), "/bold.ttf": (FONTS, "Barlow-Bold.ttf", "font/ttf")}
seats = threading.BoundedSemaphore(8)


def address():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("192.0.2.1", 9))         # (nothing is sent: it only picks the way out)
        ip = ipaddress.ip_address(s.getsockname()[0])
        return "http://%s:%d" % (ip, PORT) if ip.is_private and not ip.is_loopback else ""
    except OSError:
        return ""
    finally:
        s.close()


def num(d, k):
    v = d.get(k)
    return v if isinstance(v, (int, float)) and not isinstance(v, bool) and abs(v) < 1e15 else None


def view(now=None):
    """What the page shows, in the game's own units: miles for American Truck Simulator."""
    off = {"on": False}
    try:
        fd = os.open(LIVE, os.O_RDONLY | os.O_NOFOLLOW)
        with os.fdopen(fd, "rb") as f:
            st = os.fstat(f.fileno())
            if not stat.S_ISREG(st.st_mode) or st.st_uid != os.getuid() or st.st_size > 8192:
                return off
            d = json.loads(f.read(8192))
    except (OSError, ValueError):
        return off
    age = (now or time.time()) - st.st_mtime
    if not isinstance(d, dict) or age > 20:
        return off
    miles = d.get("game") != "eut2"
    far = 0.000621371 if miles else 0.001
    out = {"on": True, "driving": d.get("driving") is True and age < 3, "miles": miles, "money": "$" if miles else "€"}
    speed, limit = num(d, "speed"), num(d, "limit")
    per = 3.6 * (0.621371 if miles else 1) / 1000          # from thousandths of a metre a second
    out["speed"] = abs(round(speed * per)) if speed is not None else None
    out["limit"] = round(limit * per) if limit else None
    out["over"] = bool(out["limit"] and out["speed"] is not None and out["speed"] > out["limit"] + 3)
    g = num(d, "gear")
    out["gear"] = None if g is None else "N" if g == 0 else "R" + (str(-g) if g < -1 else "") if g < 0 else str(g)
    rpm, most = num(d, "rpm"), num(d, "rpmMost") or 2500
    out["rpm"], out["rpmMost"] = rpm, most
    r = num(d, "range")
    out["range"] = round(r * (0.621371 if miles else 1)) if r is not None else None
    rest = num(d, "rest")
    out["rest"] = rest if rest is not None and rest > 0 else None
    out["job"] = d.get("job") is True
    out["from"], out["to"], out["cargo"] = (str(d.get(k) or "")[:80] for k in ("from", "to", "cargo"))
    togo, left = num(d, "toGo"), num(d, "timeLeft")
    out["toGo"] = round(togo * far) if togo else None
    out["left"] = round(left / 60) if left else None
    out["pay"] = num(d, "pay")
    due, clock = num(d, "due"), num(d, "clock")
    out["spare"] = due - clock - out["left"] if out["job"] and due and clock and out["left"] else None
    w = {k: num(d, "wear" + k) for k in ("Engine", "Truck", "Wheels", "Cargo")}
    out["wear"] = {k.lower(): round(v / 10) for k, v in w.items() if v is not None}
    return out


class Page(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    server_version, sys_version = "Alloy", ""
    timeout = 30

    def log_message(self, *_):
        pass

    def head(self, code, kind, size=None):
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Content-Security-Policy", "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; font-src 'self'; connect-src 'self'")
        if size is None:
            self.send_header("Connection", "close")
            self.close_connection = True
        else:
            self.send_header("Content-Length", str(size))
        self.end_headers()

    def do_GET(self):
        try:
            ip = ipaddress.ip_address(self.client_address[0].split("%")[0])
            ip = getattr(ip, "ipv4_mapped", None) or ip
            if not (ip.is_private or ip.is_loopback or ip.is_link_local):
                self.head(403, "text/plain", 0)
                return
            if self.path == "/live":
                self.live()
                return
            if self.path not in FILES:
                self.head(404, "text/plain", 0)
                return
            d, n, kind = FILES[self.path]
            with open(os.path.join(d, n), "rb") as f:
                data = f.read()
            self.head(200, kind, len(data))
            self.wfile.write(data)
        except OSError:
            self.close_connection = True

    def live(self):
        """The figures, whenever they change (at most five times a second)."""
        if not seats.acquire(blocking=False):
            self.head(503, "text/plain", 0)
            return
        try:
            self.head(200, "text/event-stream")
            last, said = None, 0
            while True:
                v = view()
                if v != last or time.monotonic() - said > 10:
                    last, said = v, time.monotonic()
                    self.wfile.write(b"data: " + json.dumps(v, separators=(",", ":")).encode() + b"\n\n")
                    self.wfile.flush()
                time.sleep(0.2 if v["on"] else 2)
        finally:
            seats.release()


class Server(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True

    def handle_error(self, *_):
        pass


def main(argv):
    if argv == ["where"]:
        print(json.dumps({"address": address()}))
        return 0
    if argv == ["serve"]:
        try:
            Server(("0.0.0.0", PORT), Page).serve_forever()
        except OSError:
            print("Something else on this PC uses port %d." % PORT, file=sys.stderr)
            return 1
        except KeyboardInterrupt:
            return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
