#!/usr/bin/env python3
"""Remove personal details from text before it goes into a public bug report.

Usage: redact.py [--user NAME] [--host NAME] [--network NAME ...] [--name NAME ...] < text > text

Removes: e-mail addresses, IP and MAC addresses, your user name and home folder,
the PC's name, Wi-Fi network names, serial numbers, machine/boot IDs, passwords,
tokens and keys. Keeps what's useful for fixing bugs: versions, error messages,
image digests (sha256:…), times.
"""
import argparse
import re
import sys

RULES = [
    (re.compile(r"(?i)\bbearer\s+[A-Za-z0-9._~+/=-]+"), "Bearer <secret>"),
    # values in web addresses (?code=…&access_token=…) can be private (1.3.1)
    (re.compile(r"([?&][^=&\s#?]+=)[^&\s#]+"), r"\1<value>"),
    # access_token=…, refresh_token: …, client_secret=… (the word inside a longer name)
    (re.compile(r"(?i)\b(\w*(?:token|secret|passw(?:or)?d|apikey|api_key)\w*)(\s*[=:]\s*)(\"[^\"]*\"|'[^']*'|\S+)"),
     lambda m: m.group(1) + m.group(2) + "<secret>"),
    # secrets written as key=value / key: value
    (re.compile(r"(?i)\b(pass(?:word|wd|phrase)?|psk|secret|token|api[_-]?key|auth(?:orization)?|cookie|session[_-]?id|private[_-]?key)\b(\s*[=:]\s*|\s+)(\"[^\"]*\"|'[^']*'|\S+)"),
     lambda m: m.group(1) + m.group(2) + "<secret>"),
    (re.compile(r"\b(gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|xox[abpr]-[A-Za-z0-9-]{10,}|sk-[A-Za-z0-9_-]{20,}|AKIA[0-9A-Z]{16})\b"), "<token>"),
    (re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----.*?-----END [A-Z ]*PRIVATE KEY-----", re.S), "<private key>"),
    # e-mail
    (re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"), "<email>"),
    # MAC before IPv6 (both use colons)
    (re.compile(r"\b(?:[0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}\b"), "<mac>"),
    # IPv6 (needs 3+ colons or "::", so clock times like 11:12:13 stay)
    (re.compile(r"(?<![\w:])(?:[0-9A-Fa-f]{1,4}:){3,7}[0-9A-Fa-f]{1,4}(?![\w:])"), "<ip>"),
    (re.compile(r"(?<![\w:])(?:[0-9A-Fa-f]{1,4}:){1,6}:(?:[0-9A-Fa-f]{1,4}(?::[0-9A-Fa-f]{1,4}){0,5})?(?![\w:])"), "<ip>"),
    (re.compile(r"(?<![\w:])::(?:[0-9A-Fa-f]{1,4})(?::[0-9A-Fa-f]{1,4}){0,6}(?![\w:])"), "<ip>"),
    # IPv4 (but not version numbers like 6.8.4 or 45.20261207)
    (re.compile(r"(?<![\w.])(?:25[0-5]|2[0-4]\d|1?\d?\d)(?:\.(?:25[0-5]|2[0-4]\d|1?\d?\d)){3}(?![\w.])"), "<ip>"),
    # serial numbers
    (re.compile(r"(?i)\b(serial(?:\s*(?:number|no\.?|#))?|s/n|sn)(\s*[=:]\s*|\s+)([A-Za-z0-9-]{4,})"),
     lambda m: m.group(1) + m.group(2) + "<serial>"),
    # machine-id / boot-id style 32-hex IDs (64-hex digests are kept)
    (re.compile(r"(?<![0-9a-fA-F:])[0-9a-fA-F]{32}(?![0-9a-fA-F])"), "<id>"),
    (re.compile(r"\b[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\b"), "<uuid>"),
    # long random-looking strings (keys, cookies): letters AND digits, 32+ chars, not plain hex
    # (not the function names in a crash's stack, "#7 0x… _ZN…"; only right after the number or address. 4.0.1)
    (re.compile(r"(?<![\w/:.-])(?!(?<=0x[0-9a-fA-F]{16} )_Z)(?!(?<=#\d )_Z)(?!(?<=#\d\d )_Z)(?=[A-Za-z0-9+/_=-]*[A-Z])(?=[A-Za-z0-9+/_=-]*[a-z])(?=[A-Za-z0-9+/_=-]*\d)[A-Za-z0-9+/_=-]{32,}(?![\w/])"), "<token>"),
]


def redact(text, user="", host="", networks=(), people=()):
    # Wi-Fi network names, the PC's name and the user name: exact words.
    names = []
    for n in networks:
        n = n.strip()
        if len(n) >= 2:
            names.append((n, "<network>"))
    # the account's real name ("Greg Smith") and each part of it (1.3.1)
    for n in people:
        n = n.strip()
        if len(n) >= 3:
            names.append((n, "<name>"))
    if host and len(host) >= 2 and host not in ("localhost", "fedora", "bazzite"):
        names.append((host, "<pc>"))
    # longest first so "Home WiFi 5G" goes before "Home WiFi"
    for name, tag in sorted(names, key=lambda x: -len(x[0])):
        text = re.sub(r"(?<![\w])" + re.escape(name) + r"(?![\w])", tag, text)
    # SSIDs written in logs even if not saved
    text = re.sub(r"(?i)(\bssid\b\s*[=:]?\s*)(\"[^\"]*\"|'[^']*'|\S+)", r"\1<network>", text)
    text = re.sub(r"(?i)(connection|network) '([^']+)'", r"\1 '<network>'", text)
    # home folders
    text = re.sub(r"/(?:var/)?home/[^/\s\"']+", "/home/<user>", text)
    if user and len(user) >= 2:
        text = re.sub(r"(?<![\w<])" + re.escape(user) + r"(?![\w>])", "<user>", text, flags=re.I)
    for rx, rep in RULES:
        text = rx.sub(rep, text)
    return text


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--user", default="")
    ap.add_argument("--host", default="")
    ap.add_argument("--network", action="append", default=[])
    ap.add_argument("--name", action="append", default=[])
    a = ap.parse_args()
    sys.stdout.write(redact(sys.stdin.read(), a.user, a.host, a.network, a.name))


if __name__ == "__main__":
    main()
