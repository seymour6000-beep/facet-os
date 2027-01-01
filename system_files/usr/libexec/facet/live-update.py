#!/usr/bin/python3 -I
"""Alloy OS 1.8.0: put a downloaded update in place right away, without a restart.

An update is downloaded as a whole new system (bootc), which normally only takes
over at the next restart. When the new version only changes Alloy's own files
(the taskbar, its apps, icons, scripts) and nothing else Alloy sets up, those
files are copied in now, into a temporary writable layer over /usr
(`bootc usr-overlay`, the same as `ostree admin unlock`). At the next restart the
downloaded system takes over as usual and contains the very same files, so
nothing is lost or mixed. Anything else (Bazzite, the kernel, drivers, packages,
system settings in /etc, a changed build recipe) still waits for a restart.

    live-update.py check   JSON: could the downloaded update go in without a restart?
    live-update.py apply   (root) do it, unless a game is running

Prints one JSON line:
    {"applied": bool, "live": bool, "version": "...", "reason": "...", "restart": bool}
      live     the update can go in without a restart
      restart  something in it still waits for a restart
"""
import json
import os
import re
import shutil
import subprocess
import sys
import time

ROOT = os.environ.get("FACET_ROOT", "")          # tests: a fake live system
RUN = os.environ.get("FACET_RUN_DIR", "/run/facet")
SHARE = "/usr/share/facet"


def say(**kw):
    out = {"applied": False, "live": False, "version": "", "reason": "", "restart": False}
    out.update(kw)
    print(json.dumps(out))


def log(msg):
    print("live-update: " + msg, file=sys.stderr)


def read(path, default=""):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return default


def vkey(v):
    return tuple(int(x) for x in v.split(".")) if re.fullmatch(r"\d+\.\d+\.\d+", v or "") else None


def newer(a, b):
    ka, kb = vkey(a), vkey(b)
    return bool(ka and kb and ka > kb)


def env_file(path):
    d = {}
    for line in read(path).splitlines():
        k, _, v = line.partition("=")
        if k.strip():
            d[k.strip()] = v.strip()
    return d


def staged_root():
    """Folder of the downloaded (staged) system, or "" if there is none."""
    fake = os.environ.get("FACET_FAKE_RPMOSTREE")
    if fake:
        text = read(fake)
    else:
        try:
            text = subprocess.run(["rpm-ostree", "status", "--json"], capture_output=True,
                                  text=True, timeout=60).stdout
        except (OSError, subprocess.SubprocessError):
            return ""
    try:
        d = json.loads(text)
    except ValueError:
        return ""
    for dep in d.get("deployments", []):
        if dep.get("staged"):
            return "%s/sysroot/ostree/deploy/%s/deploy/%s.%s" % (
                ROOT, dep.get("osname", "default"), dep.get("checksum", ""), dep.get("serial", 0))
    return ""


def gaming():
    if os.environ.get("FACET_FAKE_GAMING") is not None:
        return os.environ["FACET_FAKE_GAMING"] == "1"
    for pat in (["-f", "SteamLaunch AppId=|steam-launch-wrapper"], ["-x", "gamescope"], ["-x", "gamescope-wl"]):
        if subprocess.run(["pgrep"] + pat, capture_output=True).returncode == 0:
            return True
    return False


def busy():
    if os.environ.get("FACET_FAKE_BUSY") is not None:
        return os.environ["FACET_FAKE_BUSY"] == "1"
    return subprocess.run(["pgrep", "-f", "bootc (upgrade|switch)|rpm-ostree (upgrade|rebase)"],
                          capture_output=True).returncode == 0


def in_image(base, path):
    """Where `path` (as listed in live-files) is inside a system folder.
    /etc defaults live in /usr/etc in a downloaded system."""
    if path.startswith("/etc/"):
        return base + "/usr" + path
    return base + path


def same(a, b):
    la, lb = os.path.islink(a), os.path.islink(b)
    if la or lb:
        return la and lb and os.readlink(a) == os.readlink(b)
    ea, eb = os.path.isfile(a), os.path.isfile(b)
    if ea != eb:
        return False
    if not ea:
        return True
    sa, sb = os.stat(a), os.stat(b)
    if sa.st_size != sb.st_size or (sa.st_mode & 0o7777) != (sb.st_mode & 0o7777):
        return False
    with open(a, "rb") as fa, open(b, "rb") as fb:
        while True:
            x, y = fa.read(1 << 16), fb.read(1 << 16)
            if x != y:
                return False
            if not x:
                return True


def plan():
    """Work out what the downloaded update changes. Returns a dict."""
    live_version = read(ROOT + SHARE + "/version").strip()
    sr = staged_root()
    if not sr or not os.path.isdir(sr):
        return {"live": False, "reason": "nothing downloaded", "version": ""}
    version = read(sr + SHARE + "/version").strip()
    here, there = (read(r + SHARE + "/image-ref").strip().rpartition(":")[0] for r in (ROOT, sr))
    if here and there and here != there:        # Vertex to Alloy or back: a whole other system
        return {"live": False, "reason": "another system is downloaded", "version": version}
    if not newer(version, live_version):
        return {"live": False, "reason": "already up to date", "version": version}
    res = {"live": False, "version": version, "restart": True}
    new_list = read(sr + SHARE + "/live-files").split()
    old_list = read(ROOT + SHARE + "/live-files").split()
    if not new_list or not old_list:
        res["reason"] = "this update is from before live updates"
        return res
    new_env, old_env = env_file(sr + SHARE + "/live-env"), env_file(ROOT + SHARE + "/live-env")
    if not new_env.get("recipe") or new_env.get("recipe") != old_env.get("recipe"):
        res["reason"] = "the way the system is built changed"
        return res
    if new_env.get("quickshell") != old_env.get("quickshell"):
        res["reason"] = "Quickshell (the desktop engine) changed"
        return res
    copy, remove = [], []
    for p in sorted(set(new_list) | set(old_list)):
        if not p.startswith("/") or "/../" in p or p.endswith("/.."):
            res["reason"] = "bad file list"
            return res
        src, dst = in_image(sr, p), in_image(ROOT, p)
        if same(src, dst):
            continue
        if p.startswith("/etc/"):
            res["reason"] = "system settings changed (%s)" % p
            return res
        if not p.startswith("/usr/"):
            res["reason"] = "a file outside /usr changed (%s)" % p
            return res
        if os.path.lexists(src):
            copy.append(p)
        else:
            remove.append(p)
    res.update({"live": True, "restart": False, "reason": "only Aphelion files changed",
                "copy": copy, "remove": remove, "staged": sr})
    return res


def usr_writable():
    target = ROOT + SHARE
    probe = os.path.join(target, ".vertex-live-probe")
    try:
        with open(probe, "w"):
            pass
        os.remove(probe)
        return True
    except OSError:
        return False


def unlock_usr():
    """Make /usr writable until the next restart (a temporary layer)."""
    if usr_writable():
        return True
    cmd = os.environ.get("FACET_UNLOCK_CMD")
    tries = [cmd.split()] if cmd else [["bootc", "usr-overlay"], ["ostree", "admin", "unlock"]]
    for c in tries:
        if shutil.which(c[0]) is None:
            continue
        r = subprocess.run(c, capture_output=True, text=True)
        log("%s: %s" % (" ".join(c), (r.stdout + r.stderr).strip()[:200]))
        if usr_writable():
            return True
    return False


def put(src, dst):
    """Replace dst with src in one step (a running script keeps its old copy)."""
    d = os.path.dirname(dst)
    os.makedirs(d, exist_ok=True)
    tmp = os.path.join(d, ".vertex-new-" + os.path.basename(dst))
    if os.path.lexists(tmp):
        os.remove(tmp)
    if os.path.islink(src):
        os.symlink(os.readlink(src), tmp)
    else:
        # cp keeps the SELinux label the downloaded system gave the file
        r = subprocess.run(["cp", "--preserve=mode,timestamps,context", "--no-dereference", src, tmp],
                           capture_output=True)
        if r.returncode != 0:
            shutil.copy2(src, tmp)
    os.replace(tmp, dst)


def apply():
    p = plan()
    if not p.get("live"):
        say(version=p.get("version", ""), reason=p.get("reason", ""), restart=p.get("restart", False))
        return 0
    if gaming():
        say(live=True, version=p["version"], reason="waiting until the game is closed")
        return 0
    if busy():
        say(live=True, version=p["version"], reason="another update is running")
        return 0
    if not unlock_usr():
        say(version=p["version"], reason="couldn't make the system writable", restart=True)
        return 1
    sr = p["staged"]
    changed = []
    # Everything except the version file first, so the new version only shows
    # once all of its files are in place.
    version_file = SHARE + "/version"
    for path in [x for x in p["copy"] if x != version_file] + [x for x in p["copy"] if x == version_file]:
        put(sr + path, ROOT + path)
        changed.append(path)
    for path in p["remove"]:
        try:
            os.remove(ROOT + path)
            changed.append(path)
        except FileNotFoundError:
            pass
    if not ROOT:
        if shutil.which("restorecon") and changed:
            subprocess.run(["restorecon", "-F"] + changed, capture_output=True)
        if any(x.startswith("/usr/lib/systemd/system/") for x in changed):
            subprocess.run(["systemctl", "daemon-reload"], capture_output=True)
        if any(x.startswith("/usr/share/icons/Facet/") for x in changed) and shutil.which("gtk-update-icon-cache") \
                and os.path.exists("/usr/share/icons/Facet/icon-theme.cache"):
            subprocess.run(["gtk-update-icon-cache", "-qf", "/usr/share/icons/Facet"], capture_output=True)
    # Tell the signed-in desktop (facet-auto-restart, every 2 minutes) to reload.
    os.makedirs(RUN, exist_ok=True)
    note = {
        "version": p["version"], "time": int(time.time()),
        "shell": any("/usr/share/vertex/quickshell/facet/" in x for x in changed),
        "user_units": any(x.startswith("/usr/lib/systemd/user/") for x in changed),
        "apps": any(x.startswith("/usr/share/applications/") for x in changed),
        "icons": any(x.startswith("/usr/share/icons/") for x in changed),
    }
    tmp = os.path.join(RUN, ".live.json")
    with open(tmp, "w") as f:
        json.dump(note, f)
    os.chmod(tmp, 0o644)
    os.replace(tmp, os.path.join(RUN, "live.json"))
    log("Aphelion %s is in place without a restart (%d files)" % (p["version"], len(changed)))
    say(applied=True, live=True, version=p["version"], reason="only Aphelion files changed")
    return 0


def main():
    if len(sys.argv) != 2 or sys.argv[1] not in ("check", "apply"):
        print("usage: live-update.py check|apply", file=sys.stderr)
        return 2
    if sys.argv[1] == "check":
        p = plan()
        say(live=p.get("live", False), version=p.get("version", ""), reason=p.get("reason", ""),
            restart=p.get("restart", False))
        return 0
    try:
        return apply()
    except Exception as e:  # never leave the updater with a traceback
        log("failed: %r" % (e,))
        say(reason="the live update didn't work; it installs at the next restart", restart=True)
        return 1


if __name__ == "__main__":
    sys.exit(main())
