#!/usr/bin/env python3
"""Compare two inventories (lab/inventory.sh): Alloy on Bazzite, and Alloy on its own base.
Everything the old one has must be in the new one, or be explained in left-out.txt.
usage: audit.py OLD NEW LEFT-OUT EXTRAS   (exit 1 if anything is unexplained)"""
import collections, fnmatch, sys
def load(f):
    d = collections.defaultdict(list)
    for l in open(f, encoding="utf-8", errors="replace"):
        p = l.rstrip("\n").split("|")
        d[p[0]].append(p[1:])
    return d
old, new = load(sys.argv[1]), load(sys.argv[2])
rules, sec, used = collections.defaultdict(list), None, set()
for l in open(sys.argv[3]):
    l = l.strip()
    if l.startswith("["): sec = l.strip("[]")
    elif l and not l.startswith("#"):
        a, _, why = l.partition("|"); assert why.strip(), "no reason: " + l
        rules[sec].append((a.strip(), why.strip()))
def why(section, name):
    for pat, w in rules[section]:
        if fnmatch.fnmatchcase(name, pat): used.add((section, pat)); return w
bad = 0
def report(title, section, missing, extra=lambda n: None):
    global bad
    ok, no = collections.defaultdict(list), []
    for n in sorted(missing):
        w = why(section, n) or extra(n)
        (ok[w] if w else no).append(n)
    print("\n== %s: %d missing, %d explained, %d NOT explained" % (title, len(missing), len(missing) - len(no), len(no)))
    for w, ns in sorted(ok.items()): print("   ok   %s: %s" % (w, " ".join(ns)[:400]))
    for n in no: print("   MISSING", n)
    bad += len(no)
def pk(d): return {r[0] + (".i686" if r[2] == "i686" else "") for r in d["RPM"]}
gone = pk(old) - pk(new)
report("Packages", "packages", gone)
lo = {n for n in gone if why("packages", n)}
from_lo = lambda own: ("comes with a package left out above" if own in lo else None)
for scope in ("system", "global"):
    st = lambda d, w: {r[1] for r in d["UNIT"] if r[0] == scope and r[2] == w}
    names = {r[1] for r in new["UNIT"] if r[0] == scope}
    report("Started by itself (%s)" % scope, "services", st(old, "enabled") - st(new, "enabled"))
    x = st(new, "enabled") - st(old, "enabled")
    print("   extra in the new one:", " ".join(sorted(x)) or "none")
    report("Kept off (%s)" % scope, "services", {n for n in st(old, "disabled") | st(old, "masked") if n in x})
o = {r[0]: r[1] for r in old["BIN"]}; nb = {r[0] for r in new["BIN"]}
report("Programs", "programs", set(o) - nb, lambda n: from_lo(o[n]))
km = lambda d: {r[0].rsplit("/", 1)[-1] for r in d["KMOD"]}
report("Drivers", "drivers", km(old) - km(new))
im = lambda d: {r[0].rsplit("/", 1)[-1] if r[0].endswith(".ko") else r[0].replace("usr/sbin/", "usr/bin/") for r in d["INITRD"]}
report("In the start-up image", "startup", im(old) - im(new))
report("Driver settings", "driver-settings", {r[0] for r in old["MODCONF"]} - {r[0] for r in new["MODCONF"]})
c = {r[0]: r[1].strip() for r in old["CONF"]}
report("Settings files", "files", set(c) - {r[0] for r in new["CONF"]}, lambda n: from_lo(c[n]))
z = lambda n: n[:-3] if n.startswith("/usr/lib/firmware/") and n.endswith(".xz") else n
have = {z(r[0]) for k in ("UNOWNED", "CONF", "LINKS") for r in new[k]} | nb
report("Loose files", "files", {n for n in {z(r[0]) for r in old["UNOWNED"]} - have}, lambda n: why("programs", n) or why("apps", n.rsplit("/", 1)[-1]))
report("Fonts", "fonts", {r[0] for r in old["FONT"]} - {r[0] for r in new["FONT"]})
report("Apps in Start", "apps", {r[0] for r in old["APP"]} - {r[0] for r in new["APP"]})
for kind in ("USER", "GROUP"):
    a = {r[0]: r[1:] for r in old[kind]}; b = {r[0]: r[1:] for r in new[kind]}
    report("Accounts (%s)" % kind.lower(), "accounts", set(a) - set(b))
    d = {"%s: %s now, %s in the new one" % (n, a[n], b[n]) for n in a if n in b and a[n] != b[n]}
    report("Account numbers (%s)" % kind.lower(), "account-numbers", d)
ex, sec = collections.defaultdict(list), "packages"
for l in open(sys.argv[4]):
    l = l.strip()
    if l.startswith("["): sec = l.strip("[]")
    elif l and not l.startswith("#"): ex[sec].append(l.split("|")[0].strip())
def extra(title, section, names):
    global bad
    no = [n for n in sorted(names) if not any(fnmatch.fnmatchcase(n, p) for p in ex[section])]
    print("\n== Extra %s: %d, %d not expected" % (title, len(names), len(no)))
    for n in no: print("   EXTRA", n)
    bad += len(no)
extra("packages", "packages", pk(new) - pk(old))
extra("apps in Start", "apps", {r[0] for r in new["APP"]} - {r[0] for r in old["APP"]})
en = lambda d: {r[1] for r in d["UNIT"] if r[2] == "enabled"}
extra("things that start by themselves", "services", en(new) - en(old))
for k in ("NVMOD", "KERNEL"): print("\n==", k, "\n   now:", old[k], "\n   new:", new[k])
s = lambda d: sum(int(r[4]) for r in d["RPM"]) / 1e9
print("\n%d packages (%.1f GB) now, %d (%.1f GB) in the new one" % (len(old["RPM"]), s(old), len(new["RPM"]), s(new)))
print("Reasons no longer needed:", [p for s_, l in rules.items() for p, _ in l if (s_, p) not in used] or "none")
print("\nRESULT:", "nothing unexplained is missing" if not bad else "%d things unexplained" % bad)
sys.exit(1 if bad else 0)
