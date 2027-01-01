#!/usr/bin/python3
"""The stopwatch: look.py mem | cpu SECONDS | new SECONDS (what a PC does with nobody using it)."""
import glob, os, sys, time
HZ = os.sysconf("SC_CLK_TCK")


def read(p):
    try:
        with open(p, "rb") as f:
            return f.read().decode("utf-8", "replace")
    except OSError:
        return ""


def name(pid):
    return " ".join(read("/proc/%s/cmdline" % pid).replace("\0", " ").split())[:150] or "[" + read("/proc/%s/comm" % pid).strip() + "]"


def pids():
    return [p for p in os.listdir("/proc") if p.isdigit()]


def mem():
    m = {l.split(":")[0]: int(l.split()[1]) // 1024 for l in read("/proc/meminfo").splitlines() if ":" in l}
    print("used %d MB of %d (available %d, shared %d, slab %d)" % (m["MemTotal"] - m["MemAvailable"], m["MemTotal"], m["MemAvailable"], m["Shmem"], m["Slab"]))
    rows = []
    for p in pids():
        for l in read("/proc/%s/smaps_rollup" % p).splitlines():
            if l.startswith("Pss:"):
                rows.append((int(l.split()[1]) // 1024, name(p)))
    rows.sort(reverse=True)
    print("programs %d, together %d MB" % (len(rows), sum(r[0] for r in rows)))
    for mb, n in rows[:55]:
        print("%5d MB  %s" % (mb, n))


def ticks():
    out = {}
    for p in pids():
        s = read("/proc/%s/stat" % p)
        if s:
            f = s[s.rindex(")") + 2:].split()
            out[p] = (sum(map(int, f[11:15])), sum(int(read(t).split("voluntary_ctxt_switches:")[1].split()[0]) for t in glob.glob("/proc/%s/task/*/status" % p) if "voluntary" in read(t)))
    return out


def stat():
    s = read("/proc/stat").splitlines()
    c = list(map(int, s[0].split()[1:]))
    d = {l.split()[0]: int(l.split()[1]) for l in s if l.startswith(("ctxt", "processes", "intr"))}
    return sum(c[:3]) + sum(c[5:8]), d


def cpu(secs):
    a, ta, t0 = stat(), ticks(), time.time()
    time.sleep(secs)
    b, tb, t = stat(), ticks(), time.time() - t0
    print("busy %.2f%% of one core, %.1f programs started a minute, %.0f switches/s, %.0f interrupts/s" % (
        (b[0] - a[0]) * 100 / HZ / t, (b[1]["processes"] - a[1]["processes"]) * 60 / t, (b[1]["ctxt"] - a[1]["ctxt"]) / t, (b[1]["intr"] - a[1]["intr"]) / t))
    rows = sorted((((tb[p][0] - ta[p][0]) * 100 / HZ / t, (tb[p][1] - ta[p][1]) / t, name(p)) for p in tb if p in ta), reverse=True)
    for c, w, n in rows[:30]:
        print("%6.2f%%  %6.1f wakes/s  %s" % (c, w, n))


def new(secs):
    """programs that come and go (a very quick one can be missed)"""
    known, seen, end = set(pids()), {}, time.time() + secs
    while time.time() < end:
        now = set(pids())
        for p in now - known:
            time.sleep(0.004)
            n = name(p)
            seen[n] = seen.get(n, 0) + 1
        known = now
        time.sleep(0.02)
    for n, c in sorted(seen.items(), key=lambda x: -x[1])[:50]:
        print("%4d x  %s" % (c, n))


{"mem": mem, "cpu": lambda: cpu(int(sys.argv[2])), "new": lambda: new(int(sys.argv[2]))}[sys.argv[1]]()
