#!/usr/bin/env python3
"""Give system accounts the same numbers they have on Alloy PCs today.

Files on the PC remember an account by number. If "sssd" or "colord" got another
number in this base, services on an updated PC couldn't read their own files.
accounts.txt: "user name uid gid" / "group name gid". Accounts that already match
are left alone; a clash stops the build."""
import os, sys
want, pw, gr = sys.argv[1:4]
U, G = {}, {}
for l in open(want):
    p = l.split()
    if p and p[0] == "user": U[p[1]] = (p[2], p[3])
    if p and p[0] == "group": G[p[1]] = p[2]
P = [l.rstrip("\n").split(":") for l in open(pw) if l.strip()]
R = [l.rstrip("\n").split(":") for l in open(gr) if l.strip()]
um, gm = {}, {}
for r in R:
    if r[0] in G and r[2] != G[r[0]]: gm[r[2]] = G[r[0]]; print("group", r[0], r[2], "->", G[r[0]]); r[2] = G[r[0]]
for p in P:
    if p[0] in U:
        n = U[p[0]]
        if (p[2], p[3]) != n:
            print("user", p[0], p[2], p[3], "->", *n)
            if p[2] != n[0]: um[p[2]] = n[0]
            p[2], p[3] = n
# accounts Alloy never had keep out of the way of the known numbers
def free(used):
    i = 899
    while str(i) in used: i -= 1
    return str(i)
known_g = {v: k for k, v in G.items()}; known_u = {v[0]: k for k, v in U.items()}
used_g = {r[2] for r in R} | set(known_g); used_u = {p[2] for p in P} | set(known_u)
for r in R:
    if r[0] not in G and r[2] in known_g:
        n = free(used_g); used_g.add(n); print("new group", r[0], r[2], "->", n)
        for p in P:
            if p[3] == r[2] and p[0] == r[0]: p[3] = n
        gm.setdefault("new:" + r[0], n); r[2] = n
for p in P:
    if p[0] not in U and p[2] in known_u:
        n = free(used_u); used_u.add(n); print("new user", p[0], p[2], "->", n); p[2] = n
for rows, what in ((P, "user"), (R, "group")):
    ids = {}
    for r in rows:
        if r[2] in ids and r[2] not in ("0",): sys.exit("two %ss with number %s: %s and %s" % (what, r[2], ids[r[2]], r[0]))
        ids[r[2]] = r[0]
for f, rows in ((pw, P), (gr, R)):
    open(f, "w").write("".join(":".join(r) + "\n" for r in rows))
# files inside the image that already belong to a renumbered account
n = 0
for top in ("/usr", "/etc", "/var/lib", "/var/spool"):
    for d, ds, fs in os.walk(top):
        for x in ds + fs:
            q = os.path.join(d, x)
            try: s = os.lstat(q)
            except OSError: continue
            a, b = um.get(str(s.st_uid)), gm.get(str(s.st_gid))
            if (s.st_uid and a) or (s.st_gid and b):
                m = s.st_mode & 0o7777
                os.lchown(q, int(a or s.st_uid), int(b or s.st_gid))
                if not os.path.islink(q): os.chmod(q, m)
                n += 1; print("owner", q)
print(n, "files handed to the renumbered accounts")
