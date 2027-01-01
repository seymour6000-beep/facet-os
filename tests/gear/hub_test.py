#!/usr/bin/env python3
"""6.2: gear.py and the real OpenLinkHub with pretend Corsair devices, end to end: what
reaches the mouse and keyboard, and what their buttons and keys do.
  hub_test.py GEAR.PY VERTEX_GEAR_HOME    (OpenLinkHub there is built with prepare.sh)"""
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time

GEAR, HOME = sys.argv[1:3]
T = tempfile.mkdtemp()
FAKE, HID = T + "/fake", T + "/hid"
for d in (FAKE, HID, T + "/run", T + "/bin"):
    os.makedirs(d, mode=0o700)
os.mkfifo(FAKE + "/press")
with open(T + "/bin/notify-send", "w") as f:
    f.write("#!/bin/sh\necho \"$@\" >> %s/notes\n" % T)
os.chmod(T + "/bin/notify-send", 0o755)
ENV = dict(os.environ, HOME=T, XDG_CONFIG_HOME=T + "/config", XDG_STATE_HOME=T + "/state", XDG_RUNTIME_DIR=T + "/run", FAKE_HID=FAKE, VERTEX_GEAR_HOME=HOME, VERTEX_GEAR_HID=HID,
           PATH=T + "/bin:" + os.environ["PATH"], PYTHONDONTWRITEBYTECODE="1", ALLOY_DASH_LIVE=T + "/truck.json")
IDS = {"receiver": "2B00", "mouse": "2B2E", "keyboard": "1BFD", "headset": "2A02"}


def plug(*kinds):
    with open(FAKE + "/devices", "w") as f:
        f.write(" ".join(kinds))
    for n in os.listdir(HID):
        os.unlink(HID + "/" + n)
    for i, k in enumerate(kinds):
        open("%s/0003:1B1C:%s.%04X" % (HID, IDS[k], i), "w").close()


def text(n):
    try:
        with open(n) as f:
            return f.read()
    except OSError:
        return ""


def sent():
    return text(FAKE + "/sent").split("\n")


def typed():
    return " ".join(text(FAKE + "/typed").split("\n")).strip()


def forget(n):
    open(FAKE + "/" + n, "w").close()


def gear(*a, stdin=None):
    r = subprocess.run([GEAR, *a], env=ENV, input=stdin, capture_output=True, text=True, timeout=60)
    assert r.returncode == 0, (a, r.stdout, r.stderr)
    return r.stdout


def edit(q):
    r = json.loads(gear("edit", stdin=json.dumps(q) + "\n"))
    assert r["ok"], r
    return r


def soon(what, f, secs=25):
    end = time.monotonic() + secs
    while time.monotonic() < end:
        if f():
            print("  ok:", what)
            return
        time.sleep(0.1)
    raise AssertionError("%s\n status %s\n sent %s\n typed %r" % (what, gear("status"), "\n ".join(sent()[-25:]), typed()))


def press(where, data):
    with open(FAKE + "/press", "w") as f:
        f.write("%s %s\n" % (where, bytes(data).hex()))


def button(*masks):
    press("recv2", [2, 2] + list(sum(masks).to_bytes(4, "little")) + [0] * 58)


def keys(*places):
    b = bytearray(64)
    b[1] = 2
    for p in places:
        b[2 + p // 8] |= 1 << (p % 8)
    press("kb2", b)


def last_board():
    """The newest colours sent to the keyboard, as one set of (r, g, b)."""
    out, cur = [], None
    for l in sent():
        if l.startswith("kb1 00080601") and l[12:16] == "7501":
            cur = bytes.fromhex(l.split()[1])[10:]
        elif l.startswith("kb1 00080701") and cur is not None:
            cur += bytes.fromhex(l.split()[1])[4:]
            if len(cur) >= 371:
                out.append(cur)
                cur = None
    return out[-1] if out else b""


def ends():
    """(left end, right end, middle) of the newest colours: one key from each: A, numpad 5 and H."""
    b = last_board()
    return tuple(tuple(b[i:i + 3]) for i in (12, 279, 33)) if b else ()


def truck(driving=True, **k):
    with open(T + "/truck.new", "w") as f:
        json.dump(dict({"v": 1, "game": "ats", "driving": driving}, **k), f)
    os.replace(T + "/truck.new", T + "/truck.json")


def mouse_colour(r, g, b):
    want = "recv1 0009060006000000"
    return any(l.startswith(want) and l[len(want):len(want) + 12][0:2] + l[len(want) + 4:len(want) + 6] + l[len(want) + 8:len(want) + 10] == "%02x%02x%02x" % (r, g, b) for l in sent())


def dpi(n):
    return any(l.startswith("recv1 0009012000" + n.to_bytes(2, "little").hex()) for l in sent())


p = subprocess.Popen([GEAR, "run"], env=ENV)
try:
    print("== switched off: nothing is touched")
    plug("receiver", "keyboard", "headset")
    time.sleep(4)
    assert sent() == [""], sent()
    st = json.loads(gear("status"))
    assert st["plugged"] == ["keyboard", "mouse"] and not st["use"], st

    print("== switched on: both take the accent")
    gear("accent", "#ff0000")
    edit({"set": {"use": True}})
    st = lambda: json.loads(gear("status"))
    soon("the mouse is there with its battery", lambda: (st()["mouse"] or {}).get("battery") == 87)
    soon("the keyboard is there", lambda: st()["keyboard"] is not None)
    soon("the mouse is red", lambda: mouse_colour(204, 0, 0) or mouse_colour(255, 0, 0))
    soon("the keyboard is red", lambda: last_board() and max(last_board()) == 255 and sum(last_board()) % 255 == 0 and sum(last_board()) > 255 * 90)
    soon("the brightness reached the keyboard", lambda: any(l.startswith("kb1 0008010200" + (800).to_bytes(2, "little").hex()) for l in sent()))
    soon("DPI step 2 is 800", lambda: dpi(800))
    assert not any("hs1" in l for l in sent()), "it touched the headset"
    assert "KEYB0001" in text("%s/run/vertex/gear/database/profiles/KEYB0001.json" % T)
    socks = [l for l in text("/proc/net/tcp").split("\n") if " 0A " in l and ":697B" in l]
    assert not socks, "it listens on the network"
    assert os.stat(T + "/run/vertex").st_mode & 0o077 == 0

    r = subprocess.run(["curl", "-s", "--unix-socket", T + "/run/vertex/gear.api", "http://x/api/input/keyboard", "http://x/api/input/media"], capture_output=True, text=True).stdout
    sys.path.insert(0, os.path.dirname(GEAR))
    import gear as G
    missing = [n for k, n in G.KEYS.items() if '"CommandCode":%d,' % k not in r]
    assert not missing, missing

    print("== lights")
    edit({"set": {"together": False}})
    edit({"who": "mouse", "lights": {"color": "#0000ff"}})
    soon("the mouse alone turned blue", lambda: mouse_colour(0, 0, 204) or mouse_colour(0, 0, 255))
    for e in [x["id"] for x in st()["effects"]]:
        forget("sent")
        edit({"who": "keyboard", "lights": {"effect": e, "speed": 9}})
        soon("keyboard: " + e, lambda: sum(l.startswith("kb1 00080601") for l in sent()) >= (1 if e == "still" else 5))
    edit({"who": "keyboard", "lights": {"on": False}})
    forget("sent")
    soon("the keyboard went dark", lambda: (time.sleep(0.5), last_board())[1] == b"" or max(last_board()) == 0)
    edit({"set": {"together": True}})
    edit({"lights": {"on": True, "effect": "still", "color": "accent"}})

    print("== a truck's turn signals")
    AMBER, DARK, RED = (255, 90, 0), (0, 0, 0), (255, 0, 0)
    soon("red again", lambda: ends() == (RED, RED, RED))
    truck(left=1, leftLamp=1); soon("left is lit", lambda: ends() == (AMBER, RED, RED), 5)
    for i in range(4):
        t = time.monotonic()
        truck(left=1, leftLamp=i % 2); soon("lit" if i % 2 else "dark", lambda: ends() == (AMBER if i % 2 else DARK, RED, RED), 1)
        assert time.monotonic() - t < 0.4, "too late to look in step"
    truck(left=0, leftLamp=0); soon("your own lights are back", lambda: ends() == (RED, RED, RED), 2)
    truck(right=1, rightLamp=1); soon("right", lambda: ends() == (RED, AMBER, RED), 2)
    truck(hazard=1, leftLamp=1, rightLamp=1); soon("hazard lights", lambda: ends() == (AMBER, AMBER, RED), 2)
    truck(driving=False, hazard=1, leftLamp=1, rightLamp=1); soon("paused", lambda: ends() == (RED, RED, RED), 2)
    truck(left=1, leftLamp=1); soon("left", lambda: ends() == (AMBER, RED, RED), 5)
    soon("the game went away in the middle of it", lambda: ends() == (RED, RED, RED), 6)
    edit({"lights": {"effect": "rainbow"}}); truck(right=1, rightLamp=1)
    soon("over a moving effect", lambda: (truck(right=1, rightLamp=1), ends()[1] == AMBER and ends()[0] not in (AMBER, DARK))[1], 6)
    truck(); soon("and gone", lambda: (truck(), ends()[1] != AMBER)[1], 3)
    edit({"lights": {"effect": "still"}, "set": {"signals": False}}); time.sleep(1); truck(left=1, leftLamp=1); time.sleep(1.5)
    assert ends() == (RED, RED, RED), ends()
    edit({"set": {"signals": True}}); os.unlink(T + "/truck.json")
    print("== a truck's dashboard")
    key = lambda i: tuple(last_board()[i:i + 3])
    on = dict(power=1, running=1, rpm=1400, rpmMost=2400, fuel=55, speed=20000, limit=29058)
    for i in range(4):                      # (the key is out, and it has to have seen that)
        truck(power=0, running=0); time.sleep(0.5)
    soon("starting up: F12 red and the number pad blue", lambda: (truck(**on), key(207) == RED and key(282) == (0, 180, 255))[1], 5)
    soon("the limit is 65: 6 and 5 are lit, 8 isn't", lambda: (truck(**on), key(282) == (255, 255, 255) and key(279) == (0, 180, 255) and key(288) == DARK)[1], 5)
    soon("F1 green, F12 dark, 5 and 6 white, 7 dark, H yours", lambda: (truck(**on), key(174) == (0, 255, 40) and key(207) == DARK and key(105) == (255, 255, 255) and key(108) == DARK and key(33) == RED)[1], 5)
    soon("braking: the space bar", lambda: (truck(brake=1, **on), key(132) == RED and key(174) == (0, 255, 40))[1], 2)
    soon("the left signal goes around the gauges", lambda: (truck(left=1, leftLamp=1, **on), key(12) == AMBER and key(174) == (0, 255, 40))[1], 2)
    truck(delivered=3, **on); time.sleep(0.5); truck(delivered=4, **on)
    soon("a delivery runs across", lambda: key(279) == (0, 255, 40) or key(261) == (0, 255, 40), 3); time.sleep(2.5)
    edit({"set": {"cab": []}}); soon("switched off", lambda: (truck(**on), ends() == (RED, RED, RED) and key(207) == RED)[1], 6)
    edit({"set": {"cab": ["start", "revs", "fuel", "brakes", "limit", "speed", "lamps", "done"]}}); os.unlink(T + "/truck.json"); time.sleep(3)
    saved = text("%s/run/vertex/gear/database/profiles/KEYB0001.json" % T)
    assert '"green":90' not in saved.replace(" ", ""), "the signal was saved"

    print("== DPI")
    edit({"set": {"dpi": [500, 900, 1300, 1700, 3300], "aim": 300}})
    soon("the new step is in use", lambda: dpi(900))
    forget("sent"); button(32); button(0)
    soon("the DPI button takes the next step", lambda: dpi(1300))
    soon("and Settings shows it", lambda: st()["mouse"]["dpi"] == 1300 and st()["mouse"]["last"] == 32)

    print("== a game's own lights and DPI, and back")
    forget("sent"); gear("use", "dpi", "2222"); gear("use", "lights", "#00ff00")
    soon("DPI 2222", lambda: dpi(2222)); soon("green", lambda: mouse_colour(0, 204, 0) or mouse_colour(0, 255, 0))
    assert gear("get", "dpi").strip() == "2222" and gear("get", "lights").strip() == "#00ff00"
    forget("sent"); gear("use", "dpi", "mine"); gear("use", "lights", "mine")
    soon("back to 1300", lambda: dpi(1300)); soon("back to red", lambda: mouse_colour(204, 0, 0) or mouse_colour(255, 0, 0))

    print("== buttons, keys and macros")
    edit({"button": "8", "act": {"do": "keys", "keys": [30]}})
    edit({"button": "16", "act": {"do": "keys", "keys": [29, 46]}})
    edit({"button": "4", "act": {"do": "aim"}})
    m = edit({"macro": "new", "name": "Hello"})["macros"][0]["id"]
    for s in ({"text": "Hi!"}, {"wait": 50}, {"keys": [28]}):
        edit({"macro": m, "add": s})
    edit({"key": "88", "act": {"do": "macro", "macro": m}})
    edit({"key": "58", "act": {"do": "keys", "keys": [1]}})
    edit({"key": "13", "act": {"do": "keys", "keys": [115]}})
    edit({"key": "125", "act": {"do": "none"}})
    # "1" for a normal button and "0" for one we handle, in the order 1 2 4 8 16 32
    soon("the mouse hands over those buttons", lambda: any(l.startswith("recv1 0009060106000000" + "010100000001") for l in sent()))
    time.sleep(1.5)
    forget("typed"); button(8)
    soon("A goes down", lambda: typed() == "30 1"); button(0); soon("and up", lambda: typed() == "30 1 30 0")
    forget("typed"); button(16); button(0); soon("Ctrl+C", lambda: typed() == "29 1 46 1 46 0 29 0")
    forget("sent"); button(4); soon("slow while held", lambda: dpi(300)); button(0); soon("normal again", lambda: dpi(1300))
    forget("typed"); keys(26); keys(26, 57); soon("Caps is Esc, also while W is held", lambda: typed() == "1 1")
    keys(26); soon("let go", lambda: typed() == "1 1 1 0"); keys()
    forget("typed"); keys(46); keys(); soon("= is Volume up", lambda: typed() == "115 1 115 0")
    forget("typed"); keys(69); keys(); soon("the macro", lambda: typed() == "42 1 35 1 35 0 42 0 23 1 23 0 42 1 2 1 2 0 42 0 28 1 28 0")
    forget("typed"); keys(108); keys(30); keys(); time.sleep(0.5); assert typed() == "", typed()
    edit({"key": "58", "act": None}); edit({"macro": m, "remove": True}); time.sleep(1.5)
    forget("typed"); keys(57); keys(); keys(69); keys(); time.sleep(0.5); assert typed() == "", typed()
    print("  ok: and back to normal")

    print("== it stops by itself (as after sleep), and is started again")
    subprocess.run(["pkill", "-9", "-x", "OpenLinkHub"]); forget("sent")
    soon("lights, DPI step and buttons are back", lambda: dpi(1300) and any("0009060106000000" + "010100000001" in l for l in sent()))
    forget("typed"); keys(46); keys(); soon("so are the keys", lambda: typed() == "115 1 115 0")

    print("== unplugged and plugged in; on its cable")
    plug("headset"); soon("nothing there", lambda: st()["plugged"] == [] and st()["mouse"] is None)
    soon("handed back to its own memory", lambda: "recv1 000801030001" in " ".join(l[:18] for l in sent()))   # (a moment after)
    plug("mouse"); soon("the mouse on its cable", lambda: (st()["mouse"] or {}).get("wired") is True)

    print("== switched off again")
    forget("sent"); edit({"set": {"use": False}})
    soon("handed back", lambda: any(l.startswith("mouse1 000801030001") for l in sent()) and any(l == "close mouse1" for l in sent()))
    p.send_signal(signal.SIGTERM); p.wait(10)
    assert subprocess.run(["pgrep", "-x", "OpenLinkHub"]).returncode, "it still runs"
    print("GEAR-OK")
finally:
    p.kill()
    subprocess.run(["pkill", "-9", "-x", "OpenLinkHub"])
    shutil.rmtree(T, ignore_errors=True) if not os.environ.get("KEEP") else print(T)
