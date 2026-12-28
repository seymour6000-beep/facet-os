#!/usr/bin/env python3
"""signin-times: how long each part of the last sign-in took, from the notes its steps leave
in the system log (tag alloy-signin). Prints one line; shell-ready keeps it for a report."""
import re
import subprocess
import sys

STEPS = ["password", "closing", "session", "niri", "sheet", "desktop"]


def line(text):
    """The last run of steps in the log, as "password>closing 0.6 closing>session 1.2 ... total 3.4"."""
    seen = {}
    for m in re.finditer(r"^(\d+\.\d+) .*alloy-signin(?:\[\d+\])?: (\w+)$", text, re.M):
        if m.group(2) in ("password", "session") and not (m.group(2) == "session" and set(seen) <= {"password", "closing"}):
            seen = {}
        if m.group(2) in STEPS:
            seen[m.group(2)] = float(m.group(1))
    got = [s for s in STEPS if s in seen]
    if len(got) < 2:
        return ""
    parts = ["%s>%s %.1f" % (a, b, seen[b] - seen[a]) for a, b in zip(got, got[1:])]
    return " ".join(parts + ["total %.1f" % (seen[got[-1]] - seen[got[0]])])


if __name__ == "__main__":
    try:
        log = sys.stdin.read() if "-" in sys.argv[1:] else subprocess.run(
            ["journalctl", "-b", "-q", "-t", "alloy-signin", "-o", "short-unix", "-n", "40"], capture_output=True, text=True, timeout=10).stdout
    except (OSError, subprocess.TimeoutExpired):
        log = ""
    print(line(log))
