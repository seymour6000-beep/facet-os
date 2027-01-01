#!/usr/bin/python3 -I
"""Task manager's helper (5.2): what's running and how hard the PC is working.

  tasks.py watch [SECONDS]        a line of JSON every 2 seconds (or SECONDS): cpu, gpu,
                                  memory, network, drives and every app, its processes added up
  tasks.py end PID:START...       all of an app: ask it to close, and wait up to 8 seconds
  tasks.py force PID:START...     stop them now
                                  -> {ok, left: [PID:START...] still running, error}

START is when the process started, so a number that's been reused by another program is
never ended by mistake. Only your own programs can be ended, and never the parts the
desktop itself is made of.
"""
import json
import os
import re
import select
import signal
import subprocess
import sys
import time

HZ = os.sysconf("SC_CLK_TCK")
PAGE = os.sysconf("SC_PAGE_SIZE")
PROC = os.environ.get("VERTEX_TASKS_PROC", "/proc")
SYS = os.environ.get("VERTEX_TASKS_SYS", "/sys")

# The desktop: ending one of these ends your session (or your sound). Shown as part of
# Alloy, without an End button.
VERTEX = {"niri", "niri-session", "vertex-niri-ses", "vertex-niri-session", "facet-session", "greetd", "systemd", "(sd-pam)", "dbus-broker", "dbus-broker-lau",
          "dbus-daemon", "xwayland-satellite", "xwayland-satell", "Xwayland", "pipewire", "pipewire-pulse", "wireplumber", "kwin_wayland", "plasmashell", "startplasma-way", "startplasma-wayland", "kwin_wayland_wr", "kwin_wayland_wrapper", "plasma_session", "plasma-session", "kglobalacceld", "kactivitymanage", "kactivitymanagerd",
          "ksplashqml", "kscreen_backend", "kscreen_backend_launcher", "xdg-desktop-por",
          "ksmserver", "kded6", "swayidle", "wl-paste", "wlsunset", "kwalletd6", "ksecretd", "gnome-keyring-d", "gnome-keyring-daemon", "polkit-kde-auth", "at-spi-bus-laun", "at-spi2-registr",
          "gvfsd", "gvfsd-fuse", "dconf-service", "gcr-ssh-agent", "ssh-agent", "xdg-permission-", "xdg-document-po"}
VERTEX_CMD = re.compile(r"/usr/libexec/facet/|/usr/bin/(facet|vertex)-|/quickshell/facet/shell\.qml|/usr/libexec/xdg-desktop-portal|/usr/libexec/xdg-document-portal|/usr/libexec/gvfs|/usr/libexec/kf6/|/usr/libexec/at-spi")
# Programs that only hold another one: asking these to close leaves the real app running.
WRAPPERS = {"bwrap", "sh", "bash", "dash", "steam.sh", "flatpak", "timeout", "env", "nohup", "setsid"}
STEAM_GAME = re.compile(r"SteamLaunch\0?.*?AppId=(\d+)", re.S)
FLATPAK = re.compile(r"app-flatpak-(.+)-\d+\.scope")


def rd(*p):
    try:
        with open(os.path.join(*p), encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return ""


def num(s, default=0):
    try:
        return int(s)
    except ValueError:
        return default


# ---- processes ----
class Proc:
    __slots__ = ("pid", "start", "ppid", "comm", "uid", "ticks", "mem", "cmd", "cgroup", "exe")


def stat(pid):
    """(comm, ppid, ticks, start) of a process, or None."""
    t = rd(PROC, str(pid), "stat")
    i, j = t.find("("), t.rfind(")")
    if i < 0 or j < 0:
        return None
    f = t[j + 2:].split()
    if len(f) < 20 or f[0] == "Z":
        return None
    return t[i + 1:j], num(f[1]), num(f[11]) + num(f[12]), num(f[19])


def read_all(known):
    out = {}
    try:
        names = os.listdir(PROC)
    except OSError:
        return out
    for n in names:
        if not n.isdigit():
            continue
        s = stat(n)
        if not s:
            continue
        pid = int(n)
        old = known.get(pid)
        p = Proc()
        p.pid, p.comm, p.ppid, p.ticks, p.start = pid, s[0], s[1], s[2], s[3]
        m = rd(PROC, n, "statm").split()
        p.mem = max(0, num(m[1]) - num(m[2])) * PAGE if len(m) > 2 else 0
        if old and old.start == p.start and old.comm == p.comm:
            p.uid, p.cmd, p.cgroup, p.exe = old.uid, old.cmd, old.cgroup, old.exe
        else:
            try:
                p.uid = os.stat(os.path.join(PROC, n)).st_uid
            except OSError:
                continue
            p.cmd = rd(PROC, n, "cmdline")
            p.cgroup = rd(PROC, n, "cgroup")
            try:
                p.exe = os.readlink(os.path.join(PROC, n, "exe"))
            except OSError:
                p.exe = ""
        out[pid] = p
    return out


def is_vertex(p):
    return p.comm in VERTEX or os.path.basename(p.exe) in VERTEX or bool(VERTEX_CMD.search(p.cmd.replace("\0", " ")))


# ---- the apps you have ----
def data_dirs():
    return [os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")] + (
        os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":") + [os.path.expanduser("~/.local/share/flatpak/exports/share"), "/var/lib/flatpak/exports/share"]


class Apps:
    """Names and icons from the launchers: by id, window class and program."""

    def __init__(self):
        self.by_id, self.by_exec = {}, {}
        for d in data_dirs():
            d = os.path.join(d, "applications")
            try:
                names = sorted(os.listdir(d))
            except OSError:
                continue
            for n in names:
                if n.endswith(".desktop") and n[:-8].lower() not in self.by_id:
                    self.add(n[:-8], rd(d, n))

    def add(self, did, text):
        e, on = {}, False
        for line in text.splitlines():
            if line.startswith("["):
                on = line.strip() == "[Desktop Entry]"
            elif on and "=" in line:
                k, _, v = line.partition("=")
                e.setdefault(k.strip(), v.strip())
        if e.get("Type", "Application") != "Application" or not e.get("Name"):
            return
        a = {"name": e["Name"], "icon": e.get("Icon", ""), "hidden": e.get("NoDisplay", "").lower() == "true", "id": did}
        self.by_id[did.lower()] = a
        if e.get("StartupWMClass"):
            self.by_id.setdefault(e["StartupWMClass"].lower(), a)
        words = [w for w in e.get("Exec", "").replace('"', "").split() if "=" not in w and w != "env"]
        prog = os.path.basename(words[0]) if words else ""
        # (not the ones that only start something else)
        if prog and prog not in ("flatpak", "sh", "bash", "python3", "steam", "kcmshell6", "systemsettings", "xdg-open", "gtk-launch", "facet-open") or did.lower() == "steam":
            if not a["hidden"] or prog not in self.by_exec:
                old = self.by_exec.get(prog)
                if old is None or old["hidden"] or did.lower() == prog.lower():
                    self.by_exec[prog] = a

    def find(self, name):
        return self.by_id.get(name.lower()) or self.by_id.get(name.lower().rsplit(".", 1)[-1]) if name else None


def windows():
    """Niri's windows: [(pid, app_id, title)]."""
    if not os.environ.get("NIRI_SOCKET"):
        return []
    try:
        r = subprocess.run(["niri", "msg", "--json", "windows"], capture_output=True, text=True, timeout=3)
        return [(w.get("pid") or 0, w.get("app_id") or "", w.get("title") or "") for w in json.loads(r.stdout)]
    except (OSError, ValueError, subprocess.SubprocessError, TypeError):
        return []


def group(procs, wins, apps, me):
    """Processes added up into what you'd call an app: {key: {name, icon, kind, procs}}.
    kind: app (yours, with a window or in the app list), background (yours), vertex, system."""
    game = {p.pid: m.group(1) for p in procs.values() if p.uid == me for m in [STEAM_GAME.search(p.cmd)] if m}
    part = {pid: is_vertex(p) for pid, p in procs.items()}
    roots = {}

    def root(pid):
        """(what it belongs to, how it's known)"""
        if pid in roots:
            return roots[pid]
        p = procs[pid]
        path = []
        q = p
        got = None
        while got is None:
            path.append(q.pid)
            if q.pid in roots:
                got = roots[q.pid]
            elif q.pid in game:
                got = ("game", game[q.pid])
            elif part[q.pid]:
                got = ("vertex", q.pid)
            else:
                up = procs.get(q.ppid)
                if up is None or up.uid != q.uid or up.pid == 1 or part[up.pid] or up.pid in path:
                    got = ("tree", q.pid)
                else:
                    q = up
        for x in path:
            roots[x] = got
        return got

    titles = {}
    for pid, app_id, title in wins:
        m = re.match(r"steam_app_(\d+)$", app_id)
        if m:
            titles[("game", m.group(1))] = (app_id, title)
        elif pid in procs and not (part[pid] and procs[pid].comm not in ("qs", "quickshell")):
            titles.setdefault(root(pid), (app_id, title))
        elif pid in procs and app_id and procs[pid].comm.startswith("xwayland-sat"):
            # an older (X11) app: its window only says it came through the X helper, so go by its name
            a, want = app_id.lower(), app_id.lower().rsplit(".", 1)[-1]
            for p in procs.values():
                if p.uid == me and not part[p.pid] and {p.comm.lower(), os.path.basename(p.exe).lower()} & {a, want, a[:15], want[:15]}:
                    titles.setdefault(root(p.pid), (app_id, title))
                    break

    out = {}
    for pid, p in procs.items():
        if p.uid != me:
            if p.pid == 2 or p.ppid == 2:           # the kernel's own
                key, name, icon, kind = "kernel", "Linux", "", "system"
            else:
                key, name, icon, kind = "system:" + p.comm, p.comm, "", "system"
        else:
            r = root(pid)
            how, rid = r
            window = titles.get(r)
            if how == "vertex":
                q = procs[rid]
                # Alloy's own apps (Files, Mail…) are programs like any other
                own = re.search(r"/quickshell/(facet-[a-z]+)/|/usr/bin/vertex-browser|/libexec/facet/browser\.py", q.cmd.replace("\0", " "))
                a = apps.find(window[0]) if window else None
                if own and window:
                    key, name, icon, kind = "app:" + window[0], a["name"] if a else window[0], a["icon"] if a else "", "app"
                else:
                    key, name, icon, kind = "vertex", "Aphelion desktop", "facet", "vertex"
            elif how == "game":
                key, kind = "game:" + rid, "app"
                name = window[1] if window and window[1] else "Steam game"
                a = apps.find("steam_app_" + rid)
                icon = "steam_icon_" + rid
            else:
                q = procs[rid]
                m = FLATPAK.search(p.cgroup) or FLATPAK.search(q.cgroup)
                a = None
                prog = os.path.basename(q.exe) or q.comm
                if m:
                    a = apps.find(re.sub(r"\\x2d", "-", m.group(1)))
                if a is None and window:
                    a = apps.find(window[0])
                if a is None:
                    first = q.cmd.split("\0")
                    names = [prog, q.comm] + [os.path.basename(x) for x in first[:2] if x.startswith("/")]
                    a = next((apps.by_exec[n] for n in names if n in apps.by_exec), None) or next((apps.by_id[n.lower()] for n in names if n.lower() in apps.by_id), None)
                if a:
                    key, name, icon, kind = "app:" + a["id"], a["name"], a["icon"], "app" if window or not a["hidden"] else "background"
                elif window:
                    key, name, icon, kind = "app:" + (window[0] or prog), window[0] or prog, window[0], "app"
                else:
                    if prog.startswith("python3") or prog in ("bash", "sh", "node", "perl"):       # a script: its own name
                        s = [os.path.basename(x) for x in q.cmd.split("\0")[1:4] if x and not x.startswith("-")]
                        prog = s[0] if s and re.match(r"^[\w.+-]{2,40}$", s[0]) else prog
                    key, name, icon, kind = "bg:" + prog, prog, "", "background"
        g = out.setdefault(key, {"key": key, "name": name[:80], "icon": icon, "kind": kind, "procs": []})
        g["procs"].append(p)
    return out


# ---- how hard it's working ----
def cpu_times():
    rows = []
    for line in rd(PROC, "stat").splitlines():
        if not line.startswith("cpu"):
            break
        v = [num(x) for x in line.split()[1:9]]
        rows.append((sum(v), v[3] + v[4]))
    return rows


def sensors():
    """The processor's temperature."""
    base = os.path.join(SYS, "class/hwmon")
    try:
        dirs = sorted(os.listdir(base))
    except OSError:
        return None
    for want in ("k10temp", "zenpower", "coretemp", "cpu_thermal"):
        for d in dirs:
            if rd(base, d, "name").strip() == want:
                t = num(rd(base, d, "temp1_input").strip(), -1)
                if t > 0:
                    return round(t / 1000)
    return None


def cpu_name():
    m = re.search(r"^model name\s*:\s*(.+)$", rd(PROC, "cpuinfo"), re.M)
    n = m.group(1) if m else ""
    n = re.sub(r"\((R|TM|r|tm)\)|\bCPU\b|\bProcessor\b|\d+-Core|\d+th Gen|@.*$", " ", n)
    return re.sub(r"\s+", " ", n).strip()


def network():
    down = up = 0
    for line in rd(PROC, "net/dev").splitlines()[2:]:
        n, _, v = line.partition(":")
        f = v.split()
        if len(f) > 8 and os.path.exists(os.path.join(SYS, "class/net", n.strip(), "device")):       # real ones, not bridges and tunnels
            down += num(f[0])
            up += num(f[8])
    return down, up


def drives():
    r = w = 0
    for line in rd(PROC, "diskstats").splitlines():
        f = line.split()
        if len(f) > 9 and re.match(r"(nvme\d+n\d+|sd[a-z]+|vd[a-z]+|mmcblk\d+)$", f[2]):
            r += num(f[5]) * 512
            w += num(f[9]) * 512
    return r, w


def memory():
    m = {k: num(v.split()[0]) * 1024 for k, _, v in (line.partition(":") for line in rd(PROC, "meminfo").splitlines()) if v.split()}
    return {"total": m.get("MemTotal", 0), "used": max(0, m.get("MemTotal", 0) - m.get("MemAvailable", 0)),
            "swapTotal": m.get("SwapTotal", 0), "swapUsed": max(0, m.get("SwapTotal", 0) - m.get("SwapFree", 0))}


class Gpu:
    """The graphics card: nvidia-smi keeps running and prints a line each time (starting it
    over and over is what costs); AMD and Intel tell the system directly."""

    def __init__(self, every):
        self.p, self.last, self.buf = None, None, b""
        try:
            self.p = subprocess.Popen(["nvidia-smi", "--query-gpu=name,utilization.gpu,temperature.gpu,memory.used,memory.total,power.draw", "--format=csv,noheader,nounits", "-l", str(max(1, round(every)))],
                                      stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL)
            os.set_blocking(self.p.stdout.fileno(), False)
        except OSError:
            pass

    @staticmethod
    def parse(line):
        f = [x.strip() for x in line.split(",")]
        if len(f) < 6 or not f[1].replace(".", "").isdigit():
            return None

        def n(x):
            try:
                return float(x)
            except ValueError:
                return None
        return {"name": re.sub(r"^NVIDIA\s+", "", f[0]), "load": n(f[1]), "temp": n(f[2]), "used": (n(f[3]) or 0) * 1048576, "total": (n(f[4]) or 0) * 1048576, "watts": n(f[5])}

    def read(self):
        if self.p:
            while select.select([self.p.stdout], [], [], 0)[0]:
                b = os.read(self.p.stdout.fileno(), 4096)
                if not b:
                    self.p.wait()
                    self.p = None
                    break
                self.buf += b
            lines = self.buf.split(b"\n")
            self.buf = lines.pop()
            for line in lines[-4:]:
                self.last = self.parse(line.decode("utf-8", "replace")) or self.last
            if self.p or self.last:
                return self.last
        base = os.path.join(SYS, "class/drm")
        try:
            cards = sorted(d for d in os.listdir(base) if re.match(r"card\d+$", d))
        except OSError:
            return None
        for c in cards:
            d = os.path.join(base, c, "device")
            load = rd(d, "gpu_busy_percent").strip()
            if not load.isdigit():
                continue
            temp = None
            try:
                for h in os.listdir(os.path.join(d, "hwmon")):
                    t = num(rd(d, "hwmon", h, "temp1_input").strip(), -1)
                    temp = round(t / 1000) if t > 0 else temp
            except OSError:
                pass
            return {"name": "Graphics card", "load": int(load), "temp": temp, "used": num(rd(d, "mem_info_vram_used").strip()), "total": num(rd(d, "mem_info_vram_total").strip()), "watts": None}
        return None

    def stop(self):
        if self.p:
            self.p.terminate()


class Watch:
    def __init__(self):
        self.me = os.getuid()
        self.apps = Apps()
        self.apps_at = time.monotonic()
        self.procs, self.cpu, self.net, self.disk = {}, cpu_times(), network(), drives()
        self.at = time.monotonic()
        self.name = cpu_name()

    def once(self, wins, gpu):
        now = time.monotonic()
        dt = max(0.05, now - self.at)
        if now - self.apps_at > 60:             # something was installed meanwhile
            self.apps, self.apps_at = Apps(), now
        procs, cpu, net, disk = read_all(self.procs), cpu_times(), network(), drives()
        cores = max(1, len(cpu) - 1)
        busy = []
        for a, b in zip(self.cpu, cpu):
            t = b[0] - a[0]
            busy.append(round(max(0, min(100, 100 * (1 - (b[1] - a[1]) / t))), 1) if t > 0 else 0)
        items = []
        for g in group(procs, wins, self.apps, self.me).values():
            ticks = 0
            for p in g["procs"]:
                old = self.procs.get(p.pid)
                if old and old.start == p.start:
                    ticks += max(0, p.ticks - old.ticks)
                elif self.procs:
                    ticks += p.ticks if p.ticks < HZ * dt * cores else 0
            mine = g["kind"] in ("app", "background")
            items.append({"key": g["key"], "name": g["name"], "icon": g["icon"], "kind": g["kind"], "n": len(g["procs"]),
                          "cpu": round(100 * ticks / HZ / dt / cores, 1), "mem": sum(p.mem for p in g["procs"]),
                          "end": ["%d:%d" % (p.pid, p.start) for p in g["procs"]] if mine else []})
        r = {"cpu": {"name": self.name, "load": busy[0] if busy else 0, "cores": busy[1:], "temp": sensors()}, "mem": memory(), "gpu": gpu,
             "net": {"down": max(0, (net[0] - self.net[0]) / dt), "up": max(0, (net[1] - self.net[1]) / dt)},
             "disk": {"read": max(0, (disk[0] - self.disk[0]) / dt), "write": max(0, (disk[1] - self.disk[1]) / dt)},
             "uptime": int(float((rd(PROC, "uptime").split() or ["0"])[0])), "count": len(procs), "items": items}
        self.procs, self.cpu, self.net, self.disk, self.at = procs, cpu, net, disk, now
        return r


def watch(every):
    w, g = Watch(), Gpu(every)
    try:
        w.procs = read_all({})
        time.sleep(0.4)
        while True:
            print(json.dumps(w.once(windows(), g.read()), separators=(",", ":")), flush=True)
            time.sleep(every)
    except (BrokenPipeError, KeyboardInterrupt):
        os._exit(0)
    finally:
        g.stop()


def heat(every):
    """3.0: only what the Live desktop shows. No list of programs, so it costs next to nothing."""
    g, last = Gpu(every), cpu_times()
    try:
        time.sleep(0.8)
        while True:
            cpu, busy = cpu_times(), 0
            if last and cpu and cpu[0][0] > last[0][0]:
                busy = 100 * (1 - (cpu[0][1] - last[0][1]) / (cpu[0][0] - last[0][0]))
            last = cpu
            print(json.dumps({"cpu": {"load": round(max(0, min(100, busy))), "temp": sensors()}, "mem": memory(), "gpu": g.read()}, separators=(",", ":")), flush=True)
            time.sleep(every)
    except (BrokenPipeError, KeyboardInterrupt):
        os._exit(0)
    finally:
        g.stop()


# ---- ending ----
def still(pid, start):
    s = stat(pid)
    return s is not None and s[3] == start


def ask_first(app):
    """Which of an app's processes to ask to close: the ones that started the rest, but not a
    shell or sandbox around the real program. A Steam game: all of it (Proton's many parts)."""
    if any(STEAM_GAME.search(p.cmd) for p in app.values()):
        return [(p.pid, p.start) for p in app.values()]
    kids = {}
    for p in app.values():
        kids.setdefault(p.ppid, []).append(p)
    out, todo, seen = [], [p for p in app.values() if p.ppid not in app], set()
    while todo:
        p = todo.pop()
        if p.pid in seen:
            continue
        seen.add(p.pid)
        if p.comm in WRAPPERS and kids.get(p.pid):
            todo += kids[p.pid]
        else:
            out.append((p.pid, p.start))
    return out


def end(args, force):
    want = []
    for a in args:
        m = re.match(r"^(\d{1,9}):(\d{1,20})$", a)
        if not m:
            return {"ok": False, "left": [], "error": "not a process"}
        want.append((int(m.group(1)), int(m.group(2))))
    me = os.getuid()
    procs = read_all({})
    todo = []
    for pid, start in want:
        p = procs.get(pid)
        if p is None or p.start != start:
            continue                            # it's gone already
        own_app = re.search(r"/quickshell/facet-[a-z]+/|/usr/bin/vertex-browser|/libexec/facet/browser\.py", p.cmd.replace("\0", " "))
        if p.uid != me or pid in (1, os.getpid(), os.getppid()) or (is_vertex(p) and not own_app):
            return {"ok": False, "left": [a for a in args], "error": "That's part of the system and can't be ended here."}
        todo.append((pid, start))
    first = todo if force else ask_first({pid: procs[pid] for pid, _ in todo})
    for pid, start in first:
        if still(pid, start):
            try:
                os.kill(pid, signal.SIGKILL if force else signal.SIGTERM)
            except OSError:
                pass
    t = time.monotonic() + (2 if force else 8)
    while any(still(*x) for x in todo) and time.monotonic() < t:
        time.sleep(0.1)
    left = ["%d:%d" % x for x in todo if still(*x)]
    return {"ok": not left, "left": left, "error": ""}


def main(argv):
    if argv[:1] == ["watch"] and len(argv) <= 2:
        try:
            every = float(argv[1]) if len(argv) > 1 else 2.0
        except ValueError:
            every = 2.0
        watch(min(30.0, max(0.2, every)))
        return 0
    if argv == ["heat"]:
        heat(3.0)
        return 0
    if argv[:1] in (["end"], ["force"]) and len(argv) > 1:
        print(json.dumps(end(argv[1:], argv[0] == "force")))
        return 0
    print(__doc__.strip(), file=sys.stderr)
    return 2


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, lambda *a: sys.exit(0))
    sys.exit(main(sys.argv[1:]))
