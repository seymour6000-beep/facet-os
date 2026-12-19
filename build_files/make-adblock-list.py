#!/usr/bin/python3 -I
"""Build /usr/share/vertex/browser/adblock-domains.txt for Vertex Browser (2.2.3).

Usage: make-adblock-list.py HOSTS_FILE|- BUILTIN_TXT OUT_TXT

HOSTS_FILE is StevenBlack's unified hosts file (ads + malware), downloaded by CI
at image build time so the list refreshes with every build. BUILTIN_TXT (in the
repo) is always included, and used alone when the download is missing or looks wrong.
"""
import re
import sys

SKIP = {"localhost", "localhost.localdomain", "local", "broadcasthost", "ip6-localhost",
        "ip6-loopback", "0.0.0.0", "127.0.0.1"}
NAME = re.compile(r"^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)+$")


def parse_hosts(text):
    out = set()
    for line in text.splitlines():
        line = line.split("#", 1)[0].strip().lower()
        parts = line.split()
        if len(parts) < 2 or parts[0] not in ("0.0.0.0", "127.0.0.1"):
            continue
        for d in parts[1:]:
            if d not in SKIP and NAME.match(d):
                out.add(d)
    return out


def parse_plain(text):
    out = set()
    for line in text.splitlines():
        d = line.split("#", 1)[0].strip().lower()
        if d and NAME.match(d):
            out.add(d)
    return out


def main(argv):
    if len(argv) != 3:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    src, builtin, dest = argv
    domains = parse_plain(open(builtin, encoding="utf-8").read())
    got = set()
    if src != "-":
        try:
            got = parse_hosts(open(src, encoding="utf-8", errors="replace").read())
        except OSError:
            got = set()
    if len(got) < 5000:   # a failed or odd download: built-in list only
        print("adblock: download missing or too small (%d); built-in list only" % len(got))
        got = set()
    domains |= got
    with open(dest, "w", encoding="utf-8") as f:
        f.write("# Vertex Browser ad blocker: %d domains\n" % len(domains))
        for d in sorted(domains):
            f.write(d + "\n")
    print("adblock: %d domains" % len(domains))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
