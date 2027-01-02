#!/usr/bin/python3 -I
"""Alloy 3.7: the one place that looks for, downloads and keeps track of new Alloy versions.

    update-engine.py look            is there a new version? (one small question to the server)
    update-engine.py watch           the same, every 5 minutes; downloads it only if you chose that
    update-engine.py download        get the new version now
    update-engine.py switch ADDRESS  get another system (Vertex, or the sister system: OTHERS)
    update-engine.py stop            stop the download; what's already here is kept for next time

Runs as root (from `update` and `update-watch`). What it knows is in two small files anyone may
read, so the desktop doesn't have to go online or start programs to ask:
    /run/facet/update.json           the newest version, its download size, what's going on
    /run/facet/update-progress.json  while it downloads: how much, how fast, how long still
Prints one JSON line: {"ok", "code", "message", "available"}
"""
import fcntl
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import threading
import time

ROOT = os.environ.get("FACET_ROOT", "")
RUN = os.environ.get("FACET_RUN_DIR") or os.environ.get("FACET_PROGRESS_DIR") or "/run/facet"
SHARE = ROOT + "/usr/share/facet"
AUTO = ROOT + "/var/lib/facet/updates-auto"                    # there: download new versions by themselves
HOLD = os.environ.get("FACET_ROLLBACK_HOLD") or ROOT + "/var/lib/facet/rollback-hold"
STATE, PROGRESS, LOCK = (RUN + "/" + n for n in ("update.json", "update-progress.json", "update.lock"))
STOP = RUN + "/update-stop"
WAITS = [int(x) for x in os.environ.get("FACET_RETRY_WAITS", "5,20,60").split(",")]
ONLINE = re.compile(r"network|resolve|connect|timed? ?out|tls|unexpected eof|reset by peer|broken pipe|temporar|50[0234]|i/o error on stream", re.I)
FULL = re.compile(r"no space|not enough space|disk full|min-free", re.I)
# Alloy and Sunholm are sister systems: each offers the other, as soon as that one is really online
OTHERS = {"alloy-os:stable": ("Sunholm", "sunholm-os:stable"), "sunholm-os:stable": ("Alloy", "alloy-os:stable")}
OTHER_EVERY = 6 * 3600
OFFLINE = "Couldn’t reach the update server. Check your internet connection and try again."
RUNNING = "Another update is already running. Try again in a few minutes."


def read(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read().strip()
    except OSError:
        return ""


def put(path, data):
    """Write it whole, in one step: nobody ever reads half a file."""
    os.makedirs(RUN, mode=0o755, exist_ok=True)
    tmp = path + ".new"
    with open(tmp, "w") as f:
        json.dump(data, f)
    os.chmod(tmp, 0o644)
    os.replace(tmp, path)


def gone(*paths):
    for p in paths:
        try:
            os.remove(p)
        except OSError:
            pass


def run(cmd, wait=60):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=wait, stdin=subprocess.DEVNULL)
        return r.returncode, r.stdout, r.stderr
    except (OSError, subprocess.SubprocessError) as e:
        return 1, "", str(e)


def key(v):
    return tuple(int(x) for x in v.split(".")) if re.fullmatch(r"\d+\.\d+\.\d+", v or "") else ()


def newer(a, b):
    return bool(key(a) and key(b) and key(a) > key(b))


def state():
    try:
        d = json.loads(read(STATE))
        return d if isinstance(d, dict) else {}
    except ValueError:
        return {}


def note(**kw):
    d = state()
    d.update(kw)
    put(STATE, d)
    return d


def answer(ok, code, message, available=False):
    print(json.dumps({"ok": ok, "code": code, "message": message, "available": available}, ensure_ascii=False))
    return 0 if ok else 1


# ------------------------------------------------------------------ what's here

def staged():
    """(version, address) of the system that waits for a restart."""
    fake = os.environ.get("FACET_FAKE_RPMOSTREE")
    text = read(fake) if fake else run(["rpm-ostree", "status", "--json"])[1]
    try:
        deps = json.loads(text).get("deployments", [])
    except (ValueError, AttributeError):
        return "", ""
    for d in deps:
        if d.get("staged"):
            at = "%s/sysroot/ostree/deploy/%s/deploy/%s.%s/usr/share/facet/" % (
                ROOT, d.get("osname", "default"), d.get("checksum", ""), d.get("serial", 0))
            return read(at + "version") or str(d.get("version") or ""), read(at + "image-ref")
    return "", ""


def have_layers():
    """The pieces of Alloy that are on this PC already."""
    code, out, _ = run(["ostree", "refs", "--repo=" + ROOT + "/ostree/repo", "--list", "ostree/container/blob"])
    return {m.group(1).lower() for m in re.finditer(r"sha256_3A_([0-9a-fA-F]{64})", out)} if code == 0 else None


def busy_elsewhere():
    return run(["pgrep", "-f", r"^(/usr/bin/)?(bootc (upgrade|switch)|rpm-ostree (upgrade|rebase))"])[0] == 0


def gaming():
    if os.environ.get("FACET_FAKE_GAMING") is not None:
        return os.environ["FACET_FAKE_GAMING"] == "1"
    return any(run(["pgrep"] + p)[0] == 0 for p in (["-f", "SteamLaunch AppId=|steam-launch-wrapper"], ["-x", "gamescope"], ["-x", "gamescope-wl"]))


def metered():
    """On a phone's hotspot and the like (NetworkManager: 1 = yes, 3 = it thinks so)."""
    out = run(["busctl", "get-property", "org.freedesktop.NetworkManager", "/org/freedesktop/NetworkManager",
               "org.freedesktop.NetworkManager", "Metered"], 10)[1].split()
    return len(out) == 2 and out[1] in ("1", "3")


# ------------------------------------------------------------------ looking

def ask(ref):
    """What's at an address: (version, digest, its pieces), or None and why not."""
    code, out, err = run(["skopeo", "inspect", "--no-tags", "--retry-times", "2", "docker://" + ref], 60)
    try:
        d = json.loads(out) if code == 0 else {}
    except ValueError:
        d = {}
    version = (d.get("Labels") or {}).get("org.opencontainers.image.version", "")
    return ((version, d.get("Digest") or "", d.get("LayersData") or []), "") if key(version) else (None, err)


def missing(layers):
    """How much of it isn't on this PC yet, in bytes."""
    have = have_layers()
    return 0 if have is None else sum(int(x.get("Size") or 0) for x in {x.get("Digest"): x for x in layers}.values()
                                      if (x.get("Digest") or "").partition(":")[2].lower() not in have)


def look_other(now=False):
    """The sister system: its name, version and size, or nothing while it isn't online."""
    base, _, name = read(SHARE + "/image-ref").rpartition("/")
    if name not in OTHERS or not now and time.time() - state().get("other_asked", 0) < OTHER_EVERY:
        return
    found, err = ask(base + "/" + OTHERS[name][1])
    if found:
        note(other={"name": OTHERS[name][0], "version": found[0], "size": missing(found[2])}, other_asked=int(time.time()))
    elif re.search(r"denied|unauthorized|unknown|not found|403|404", err, re.I) or not state().get("other"):
        note(other={}, other_asked=int(time.time()))


def look():
    """Ask the server. Returns what's known now, or None when it can't be reached."""
    here, ref = read(SHARE + "/version"), read(SHARE + "/image-ref")
    if not ref:
        return None
    found, _ = ask(ref)
    if not found:
        note(ok=False, asked=int(time.time()))
        return None
    version, digest, layers = found
    is_new = newer(version, here)
    old = state()
    size = old.get("size", 0) if old.get("digest") == digest and old.get("newer") else 0
    if is_new and not size:
        size = missing(layers)
    held = bool(is_new and digest and digest in read(HOLD).split())
    if is_new and not held and read(HOLD):
        gone(HOLD)                                             # something newer than the one you went back from
    new = {"ok": True, "version": version, "newer": is_new, "digest": digest, "size": size, "held": held, "asked": int(time.time())}
    return note(**new)


def watch():
    there, ref = staged()
    mine = read(SHARE + "/image-ref").rpartition(":")[0]
    if ref and mine and ref.rpartition(":")[0] != mine:        # Vertex waits for your restart: leave it be
        return answer(True, "moving", "Another system is waiting for a restart.")
    s = look()
    if not s:
        return answer(True, "offline", OFFLINE)
    look_other()
    if not s["newer"] or (there and not newer(s["version"], there)):
        return answer(True, "current", "Nothing new.")
    if s["held"] or not os.path.exists(AUTO):                  # optional: it's yours to choose
        return answer(True, "waiting", "Sunholm %s is out." % s["version"], True)
    if gaming():
        return answer(True, "game", "It downloads when your game is closed.", True)
    if metered():
        return answer(True, "metered", "It doesn't download over a limited connection by itself.", True)
    return download()


# ------------------------------------------------------------------ downloading

class Meter:
    """Turns bootc's own progress into: how much, how fast, how long still."""

    def __init__(self):
        self.start = self.wrote = 0.0
        self.first = 0
        self.phase = ""

    def line(self, text):
        try:
            d = json.loads(text)
            total, done = int(d.get("bytesTotal") or 0), int(d.get("bytes") or 0)
            steps, of = int(d.get("steps") or 0), int(d.get("stepsTotal") or 0)
        except (ValueError, TypeError, AttributeError):
            return
        now = time.monotonic()
        if d.get("type") == "ProgressBytes" and total > 0:
            if not self.start:
                self.start, self.first = now, done
            if now - self.wrote < 1 and done < total and self.wrote:
                return
            speed = (done - self.first) / (now - self.start) if now - self.start >= 2 else 0
            out = {"phase": "download", "done": done, "total": total, "speed": int(speed), "left": int((total - done) / speed) if speed > 0 else -1}
        elif d.get("type") == "ProgressSteps" and of > 0:
            out = {"phase": "install", "done": steps, "total": of, "speed": 0, "left": -1}
        else:
            return
        self.wrote = now
        self.phase = out["phase"]
        put(PROGRESS, out)


def bootc(args, meter=True):
    """One try. Returns (worked, what it said)."""
    r, w = os.pipe()
    try:
        # its help doesn't mention --progress-fd (it's a hidden option), so just use it
        p = subprocess.Popen(["bootc", args[0]] + (["--progress-fd", "3"] if meter else []) + args[1:], stdin=subprocess.DEVNULL,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, start_new_session=True,
                             preexec_fn=lambda: os.dup2(w, 3), pass_fds=(3,))
    except OSError as e:
        os.close(r), os.close(w)
        return False, str(e)
    os.close(w)
    said, m = [], Meter()

    def follow():
        with os.fdopen(r, encoding="utf-8", errors="replace") as f:
            for line in f:
                m.line(line)

    jobs = [threading.Thread(target=lambda: said.append(p.stdout.read().decode("utf-8", "replace")), daemon=True),
            threading.Thread(target=follow, daemon=True)]
    for t in jobs:
        t.start()
    asked = 0.0
    while p.poll() is None:                                    # "Stop" leaves a note; whoever started it ends it
        if os.path.exists(STOP) and m.phase != "install":
            if not asked or time.monotonic() - asked > 8:
                try:
                    os.killpg(p.pid, signal.SIGKILL if asked else signal.SIGTERM)
                except OSError:
                    pass
                asked = asked or time.monotonic()
        time.sleep(0.2)
    for t in jobs:
        t.join(5)
    text = "".join(said)
    if meter and p.returncode and "--progress-fd" in text and "unexpected argument" in text:
        return bootc(args, False)
    return p.returncode == 0, text


def fetch(args):
    """Returns "", or why it didn't work: stopped, full, offline, failed. A dropped connection is
    tried again; the pieces that were already here stay, so it carries on where it was."""
    for wait in WAITS + [None]:
        worked, said = bootc(args)
        if worked:
            return "", said
        if os.path.exists(STOP):
            return "stopped", said
        if FULL.search(said):
            return "full", said
        if not ONLINE.search(said):
            return "failed", said
        if wait is None:
            return "offline", said
        put(PROGRESS, {"phase": "again", "done": 0, "total": 0, "speed": 0, "left": wait})
        end = time.monotonic() + wait
        while time.monotonic() < end and not os.path.exists(STOP):
            time.sleep(0.2)
        if os.path.exists(STOP):
            return "stopped", said


def gb(n):
    return "%.1f GB" % (n / 1e9)


def download(args=("upgrade",)):
    os.makedirs(RUN, mode=0o755, exist_ok=True)
    lock = open(LOCK, "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return answer(False, "busy", RUNNING)
    if busy_elsewhere():
        return answer(False, "busy", RUNNING)
    mine = args[0] == "upgrade"
    want = (look() or {}) if mine else dict(state().get("other") or {}, newer=True) if args[1].rpartition("/")[2] in OTHERS else {}
    need = 2 * want.get("size", 0) + 10 ** 9                   # it's packed while it downloads
    try:
        free = int(os.environ.get("FACET_FAKE_FREE") or shutil.disk_usage(ROOT + "/sysroot" if os.path.isdir(ROOT + "/sysroot") else "/").free)
    except OSError:
        free = need
    if want.get("newer") and want.get("size") and free < need:
        return answer(False, "full", "There isn't enough free space. It needs about %s, and %s is free." % (gb(need), gb(free)), True)
    gone(STOP, PROGRESS)
    note(downloading=True)
    try:
        why, said = fetch(list(args))
    finally:
        gone(STOP, PROGRESS)
        note(downloading=False)
    if why:
        print("update-engine: %s: %s" % (why, said.strip()[-600:]), file=sys.stderr)
        return answer(False, why, {"stopped": "Stopped. What's already downloaded is kept for next time.",
                                   "full": "There isn't enough free space for this update.", "offline": OFFLINE,
                                   "failed": "The download didn't work. Nothing was changed. Try again later."}[why], True)
    if mine:
        gone(HOLD)                                             # you chose it (or it's newer): no more waiting
        note(held=False)
        if re.search(r"no changes|already", said, re.I):
            return answer(True, "current", "Sunholm is up to date.")
    return answer(True, "downloaded", "Downloaded. Restart your PC to install it.", True)


def stop():
    try:
        phase = json.loads(read(PROGRESS)).get("phase")
    except ValueError:
        phase = ""
    if phase == "install":
        return answer(False, "late", "It's nearly done, so it can't be stopped any more.")
    if not state().get("downloading"):
        return answer(False, "nothing", "Nothing is downloading.")
    with open(STOP, "w"):
        pass
    return answer(True, "stopping", "Stopping…")


def main():
    a = sys.argv[1:]
    if a == ["look"]:
        s = look()
        if not s:
            return answer(False, "offline", "Couldn't check for updates. Make sure you're online and try again.")
        look_other(True)
        return answer(True, "new", "Sunholm %s is out." % s["version"], True) if s["newer"] else answer(True, "current", "Sunholm is up to date.")
    if a == ["watch"]:
        return watch()
    if a == ["download"]:
        return download()
    if a == ["stop"]:
        return stop()
    if len(a) == 2 and a[0] == "switch" and re.fullmatch(r"[a-z0-9][a-z0-9./_-]*:stable", a[1]):
        return download(("switch", a[1]))
    print("usage: update-engine.py look|watch|download|switch ADDRESS|stop", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
