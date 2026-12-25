#!/usr/bin/python3 -I
"""Adds or removes a printer (5.2). Runs as administrator through pkexec, from
Settings > Printers (facet-system printers add|remove).

  printer-admin.py add NAME ADDRESS      ADDRESS: ipp://… or ipps://… (works without a driver)
  printer-admin.py remove NAME
"""
import re
import subprocess
import sys

NAME = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,126}$")
ADDRESS = re.compile(r"^ipps?://(\[[0-9A-Fa-f:.]{2,45}(%25[A-Za-z0-9]{1,15})?\]|[A-Za-z0-9][A-Za-z0-9._%\\-]{0,250})(:[0-9]{1,5})?(/[A-Za-z0-9._~%/-]{0,200})?$")
ENV = {"PATH": "/usr/sbin:/usr/bin:/sbin:/bin", "LANG": "C.UTF-8"}


def run(*cmd):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=90, env=ENV, stdin=subprocess.DEVNULL)
    except (OSError, subprocess.SubprocessError) as e:
        print(str(e), file=sys.stderr)
        return 1
    if r.returncode:
        print((r.stderr or r.stdout).strip()[:300], file=sys.stderr)
    return r.returncode


def main(a):
    if len(a) == 3 and a[0] == "add" and NAME.fullmatch(a[1]) and ADDRESS.fullmatch(a[2]):
        return 1 if run("lpadmin", "-p", a[1], "-E", "-v", a[2], "-m", "everywhere") else 0
    if len(a) == 2 and a[0] == "remove" and NAME.fullmatch(a[1]):
        return 1 if run("lpadmin", "-x", a[1]) else 0
    print(__doc__.strip(), file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
