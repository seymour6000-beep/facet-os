#!/usr/bin/python3 -I
"""doctor.py — the PC doctor (3.3): checks the things that usually go wrong, and fixes some.

  doctor.py check        {"checks": [{id, name, state, says, fix, page}, ...]} as JSON
                         state: ok | fix (Alloy can fix it) | look (you decide; opens `page`)
  doctor.py fix ID       fix one; prints that check again, as it is now

It never deletes anything, never touches your files and never asks for your password. What it
can fix: muted or stopped sound, a dropped connection, Alloy's own helpers, programs of yours
that stopped, notifications left off and a clock that drifted.
"""
import json
import os
import re
import shutil
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

GB = 1 << 30
ROOT = os.environ.get("ALLOY_DOCTOR_ROOT") or ""         # (the test's own /proc and /sys)


def run(cmd, timeout=8):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, stdin=subprocess.DEVNULL)
        return p.returncode, p.stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return 127, ""


def read(path):
    try:
        with open(ROOT + path, encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return ""


def ok(says):
    return {"state": "ok", "says": says, "fix": "", "page": ""}


def fix(says, label):
    return {"state": "fix", "says": says, "fix": label, "page": ""}


def look(says, label, page):
    return {"state": "look", "says": says, "fix": label, "page": page}


# ── the checks. None: this PC doesn't have it, so it isn't in the list ──
def sound():
    code, out = run(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"])
    m = re.search(r"Volume:\s*([0-9.]+)", out)
    if code != 0 or not m:
        return fix("Nothing to play sound on was found", "Start it again")
    v = round(float(m.group(1)) * 100)
    if "MUTED" in out:
        return fix("The sound is muted", "Unmute")
    if v < 3:
        return fix("The volume is all the way down", "Turn it up")
    return ok("On, at %d%%" % v)


def internet():
    code, out = run(["nmcli", "-t", "-g", "CONNECTIVITY", "general"], 12)
    if code != 0:
        return None
    if out == "full":
        return ok("Connected")
    if out == "portal":
        return look("This network wants you to sign in", "Open", "internet")
    return fix("Connected, but nothing comes through" if out == "limited" else "Not connected", "Connect again")


def has_nvidia():
    base = ROOT + "/sys/bus/pci/devices"
    try:
        for d in os.listdir(base):
            if read("/sys/bus/pci/devices/%s/vendor" % d).strip() == "0x10de" and read("/sys/bus/pci/devices/%s/class" % d).startswith("0x03"):
                return True
    except OSError:
        pass
    return False


def graphics():
    if not has_nvidia():
        return ok("Working") if os.path.isdir(ROOT + "/dev/dri") else None
    code, out = run(["nvidia-smi", "--query-gpu=temperature.gpu", "--format=csv,noheader,nounits"], 12)
    if code != 0:
        return look("The graphics driver isn't running. A restart usually brings it back", "Restart", "restart")
    t = int(out.split()[0]) if out and out.split()[0].isdigit() else None
    if t is not None and t >= 88:
        return look("Very hot, at %d°. Check that its fans turn and the case isn't full of dust" % t, "What's busy", "taskmanager")
    return ok("Working" + (", at %d°" % t if t is not None else ""))


def size(b):
    return "%.1f TB" % (b / GB / 1024) if b >= 1000 * GB else "%d GB" % (b // GB)


def storage():
    u = shutil.disk_usage(os.path.expanduser("~"))
    if u.free < 12 * GB or u.free < u.total * 0.05:
        return look("Only %s left" % size(u.free), "See what's big", "storage")
    return ok("%s free of %s" % (size(u.free), size(u.total)))


def drives():
    """What the drives say about themselves (through the system's own service, no password)."""
    code, out = run(["busctl", "--json=short", "call", "org.freedesktop.UDisks2", "/org/freedesktop/UDisks2", "org.freedesktop.DBus.ObjectManager", "GetManagedObjects"], 12)
    if code != 0:
        return None
    try:
        objects = json.loads(out)["data"][0]
    except (ValueError, KeyError, IndexError, TypeError):
        return None
    n, bad = 0, []
    for ways in objects.values():
        d = ways.get("org.freedesktop.UDisks2.Drive")
        if not d:
            continue

        def val(face, key):
            v = (ways.get(face) or {}).get(key)
            return v.get("data") if isinstance(v, dict) else None
        ata, nvme = "org.freedesktop.UDisks2.Drive.Ata", "org.freedesktop.UDisks2.NVMe.Controller"
        if ata not in ways and nvme not in ways:
            continue
        n += 1
        if val(ata, "SmartFailing") is True or val(nvme, "SmartCriticalWarning"):
            bad.append(str((d.get("Model") or {}).get("data") or "A drive").strip()[:40])
    if n == 0:
        return None
    if bad:
        return look("%s says it's failing. Copy what you want to keep to another drive now" % bad[0], "Backup", "backup")
    return ok("Healthy" if n == 1 else "All %d healthy" % n)


def memory():
    m = {k: int(v) for k, v in re.findall(r"^(MemTotal|MemAvailable):\s+(\d+) kB", read("/proc/meminfo"), re.M)}
    if len(m) < 2 or not m["MemTotal"]:
        return None
    if m["MemAvailable"] < m["MemTotal"] * 0.07:
        return look("Nearly full", "What's using it", "taskmanager")
    return ok("%d of %d GB free" % (round(m["MemAvailable"] / 1048576), round(m["MemTotal"] / 1048576)))


def core():
    if run(["systemctl", "--user", "cat", "alloy-core.service"])[0] != 0:
        return None
    if run(["systemctl", "--user", "is-active", "alloy-core.service"])[1] != "active":
        return fix("Alloy Core stopped. Save copies, scenes and rules need it", "Start it")
    return ok("Running")


def stopped():
    """Your own background programs that gave up."""
    code, out = run(["systemctl", "--user", "list-units", "--failed", "--plain", "--no-legend", "--type=service"])
    if code != 0:
        return None
    names = [l.split()[0] for l in out.splitlines() if l.split() and re.match(r"^[A-Za-z0-9@:._\\-]+\.service$", l.split()[0])]
    return names


def programs():
    l = stopped()
    if l is None:
        return None
    if l:
        return fix("%s stopped by itself" % l[0][:-8][:50] if len(l) == 1 else "%d of them stopped by themselves" % len(l), "Start again")
    return ok("All running")


def quiet():
    return fix("Do not disturb is on, so you won't see them", "Turn it off") if run(["facet-dnd", "status"])[1] == "on" else ok("Coming through")


def updates():
    try:
        d = json.loads(run(["facet-update", "status"], 30)[1])
    except ValueError:
        return None
    if d.get("staged"):
        return look("Alloy %s is waiting for a restart" % d["staged"], "Restart", "restart")
    if d.get("busy"):
        return ok("One is on its way")
    return ok("On Alloy %s" % d.get("booted", "") + ("" if d.get("auto") else ". They don't install by themselves")) if d.get("booted") else None


def firewall():
    code, out = run(["firewall-cmd", "--state"])
    if code == 127:
        return None
    if out.startswith("running") or code == 0:
        return ok("On")
    return look("Off, so other devices on your network can reach this PC", "Open", "security")


def clock():
    code, out = run(["timedatectl", "show", "-p", "NTP", "-p", "NTPSynchronized"])
    if code != 0:
        return None
    if "NTP=no" in out.splitlines():
        return look("Set by hand. A wrong clock breaks web sites and saves", "Open", "time")
    return ok("Right") if "NTPSynchronized=yes" in out else ok("Setting itself")


def rest():
    try:
        days = int(float(read("/proc/uptime").split()[0]) // 86400)
    except (IndexError, ValueError):
        return None
    if days >= 14:
        return look("On for %d days. A restart now and then helps" % days, "Restart", "restart")
    return ok("Today" if days == 0 else "Yesterday" if days == 1 else "%d days ago" % days)


CHECKS = [("sound", "Sound", sound), ("internet", "Internet", internet), ("graphics", "Graphics card", graphics), ("storage", "Storage", storage),
          ("drives", "Drive health", drives), ("memory", "Memory", memory), ("updates", "Updates", updates), ("core", "Alloy Core", core),
          ("programs", "Background programs", programs), ("notify", "Notifications", quiet), ("firewall", "Firewall", firewall), ("clock", "Clock", clock), ("rest", "Last restart", rest)]


def one(c):
    i, name, f = c
    try:
        r = f()
    except (OSError, ValueError, KeyError, TypeError, AttributeError):       # one that can't look says nothing
        r = None
    return dict(id=i, name=name, **r) if r else None


# ── the fixes ──
def fix_sound():
    out = run(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"])[1]
    if "Volume" not in out:
        run(["systemctl", "--user", "restart", "wireplumber.service", "pipewire.service", "pipewire-pulse.service"], 25)
        time.sleep(2.5)
        out = run(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"])[1]
    if "MUTED" in out:
        run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "0"])
    m = re.search(r"Volume:\s*([0-9.]+)", out)
    if m and float(m.group(1)) < 0.03:
        run(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "0.35"])


def fix_internet():
    run(["nmcli", "networking", "off"], 15)
    time.sleep(1)
    run(["nmcli", "networking", "on"], 15)
    for _ in range(12):
        time.sleep(1.5)
        if run(["nmcli", "-t", "-g", "CONNECTIVITY", "general"], 10)[1] == "full":
            return


def fix_core():
    run(["systemctl", "--user", "reset-failed", "alloy-core.service"])
    run(["systemctl", "--user", "restart", "alloy-core.service"], 25)
    time.sleep(1)


def fix_programs():
    for u in (stopped() or [])[:12]:
        run(["systemctl", "--user", "reset-failed", u])
        run(["systemctl", "--user", "restart", u], 20)
    time.sleep(1)


FIXES = {"sound": fix_sound, "internet": fix_internet, "core": fix_core, "programs": fix_programs, "notify": lambda: run(["facet-dnd", "off"])}


def main(argv):
    if argv == ["check"]:
        with ThreadPoolExecutor(8) as p:
            l = [c for c in p.map(one, CHECKS) if c]
        print(json.dumps({"checks": l, "when": int(time.time())}, separators=(",", ":")))
        return 0
    if len(argv) == 2 and argv[0] == "fix" and argv[1] in FIXES:
        FIXES[argv[1]]()
        print(json.dumps(one(next(c for c in CHECKS if c[0] == argv[1])), separators=(",", ":")))
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
