#!/usr/bin/env bash
# Runs inside an image: every program and plugin whose libraries can't be found, and
# every Python part of Alloy that can't be imported. Prints one per line.
find /usr/bin /usr/libexec /usr/lib64/qt6 /usr/lib64/gstreamer-1.0 /usr/lib64/security /usr/lib64/dri /usr/lib64/spa-0.2 /usr/lib64/kf6 /usr/lib/vertex-gear -type f \( -perm /111 -o -name '*.so*' \) 2>/dev/null | while read -r f; do
    head -c4 "$f" | grep -q ELF || continue
    ldd "$f" 2>/dev/null | awk -v f="$f" '/not found/{print "LINK " f " needs " $1}'
done | sort -u
for f in /usr/libexec/facet/*.py /usr/bin/facet-* /usr/bin/vertex-*; do head -1 "$f" | grep -q python || [[ $f = *.py ]] || continue
    python3 - "$f" <<'P'
import ast, importlib.util, sys
f = sys.argv[1]
try: t = ast.parse(open(f).read())
except Exception as e: print("PY", f, "can't be read:", e); sys.exit()
for n in ast.walk(t):
    for m in ([a.name for a in n.names] if isinstance(n, ast.Import) else [n.module] if isinstance(n, ast.ImportFrom) and n.module and not n.level else []):
        try: ok = importlib.util.find_spec(m.split(".")[0])
        except Exception: ok = None
        import os
        if not ok and not os.path.exists(os.path.join("/usr/libexec/facet", m.split(".")[0] + ".py")): print("PY", f, "needs", m)
P
done | sort -u
# every command Alloy's own scripts look for
grep -rhoE '(command -v|shutil\.which\("|which\(") *[a-z][a-z0-9_.-]+' /usr/bin/facet-* /usr/bin/vertex-* /usr/libexec/facet | sed -E 's/.*[ "]//' | sort -u | while read -r c; do command -v "$c" >/dev/null || echo "CMD $c"; done
