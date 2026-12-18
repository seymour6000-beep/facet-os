#!/usr/bin/env python3
"""BandBox (2.0.0): download the instrument and drum sounds listed in
bandbox-sounds.txt into the app folder, checking each file's SHA-256.

Usage: fetch-bandbox-sounds.py MANIFEST APP_DIR
Every URL is pinned to a commit, so a file can only change if the manifest does.
Any mismatch or missing file stops the build.
"""
import hashlib
import os
import sys
import time
import urllib.request


def fetch(url, tries=4):
    for n in range(tries):
        try:
            with urllib.request.urlopen(url, timeout=60) as r:
                return r.read()
        except Exception as e:  # network hiccup: wait and try again
            if n == tries - 1:
                raise SystemExit("bandbox: could not download %s (%s)" % (url, e))
            time.sleep(3 * (n + 1))


def main():
    manifest, app = sys.argv[1], sys.argv[2]
    rows = []
    with open(manifest) as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            sha, rel, url = line.split()
            if rel.startswith("/") or ".." in rel.split("/"):
                raise SystemExit("bandbox: bad path in manifest: " + rel)
            rows.append((sha, rel, url))
    for sha, rel, url in rows:
        dest = os.path.join(app, rel)
        data = fetch(url)
        got = hashlib.sha256(data).hexdigest()
        if got != sha:
            raise SystemExit("bandbox: checksum mismatch for %s (got %s)" % (rel, got))
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        with open(dest, "wb") as f:
            f.write(data)
        os.chmod(dest, 0o644)
    print("bandbox: %d sound files in place" % len(rows))


if __name__ == "__main__":
    main()
