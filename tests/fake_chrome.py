#!/usr/bin/env python3
"""Builds a fake Google Chrome profile for the Vertex Browser tests:
bookmarks, history, top sites, search engines, encrypted passwords and cookies
(v11, key from the keyring, like Chrome on KDE), a session file with open tabs
and one unpacked extension.

  python3 tests/fake_chrome.py DIR [KEYRING_PASSWORD]
"""
import hashlib
import importlib.util
import json
import os
import sqlite3
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("vb", os.path.join(HERE, "..", "system_files", "usr", "libexec", "facet", "browser.py"))
vb = importlib.util.module_from_spec(spec)
spec.loader.exec_module(vb)

WIN = vb.WIN_EPOCH_US
NOW_US = 1766145600 * 1000000 + WIN          # Dec 19, 2025 in Chrome's clock


def enc(key, data, tag=b"v11"):
    return tag + vb.aes_cbc_encrypt(key, data)


def pickle_str(s):
    b = s.encode()
    return struct.pack("<i", len(b)) + b + b"\0" * ((4 - len(b) % 4) % 4)


def pickle_str16(s):
    b = s.encode("utf-16-le")
    return struct.pack("<i", len(s)) + b + b"\0" * ((4 - len(b) % 4) % 4)


def make(root, keyring_pw="fake-chrome-secret"):
    prof = os.path.join(root, "Default")
    os.makedirs(os.path.join(prof, "Network"), exist_ok=True)
    os.makedirs(os.path.join(prof, "Sessions"), exist_ok=True)
    k11 = vb.derive(keyring_pw.encode())
    k10 = vb.derive(b"peanuts")
    with open(os.path.join(root, "Local State"), "w") as f:
        json.dump({"profile": {"last_used": "Default", "info_cache": {"Default": {"name": "Greg"}}}}, f)

    def url(name, u):
        return {"type": "url", "name": name, "url": u}
    bm = {"roots": {
        "bookmark_bar": {"type": "folder", "name": "Bookmarks bar", "children": [
            url("YouTube", "https://www.youtube.com/"),
            url("Gmail", "https://mail.google.com/"),
            url("Amherst weather", "https://weather.gc.ca/city/pages/ns-1_metric_e.html"),
            {"type": "folder", "name": "Gaming", "children": [
                url("Steam store", "https://store.steampowered.com/"),
                url("ProtonDB", "https://www.protondb.com/"),
                {"type": "folder", "name": "House Flipper", "children": [url("HF2 wiki", "https://houseflipper.fandom.com/")]},
            ]},
            url("Reddit", "https://www.reddit.com/"),
            url("Kijiji Nova Scotia", "https://www.kijiji.ca/b-nova-scotia/l9002"),
            url("GitHub", "https://github.com/"),
        ]},
        "other": {"type": "folder", "name": "Other bookmarks", "children": [url("Bazzite docs", "https://docs.bazzite.gg/")]},
        "synced": {"type": "folder", "name": "Mobile", "children": []},
    }}
    with open(os.path.join(prof, "Bookmarks"), "w") as f:
        json.dump(bm, f)

    h = sqlite3.connect(os.path.join(prof, "History"))
    h.execute("CREATE TABLE urls(id INTEGER PRIMARY KEY, url TEXT, title TEXT, visit_count INTEGER, typed_count INTEGER, "
              "last_visit_time INTEGER, hidden INTEGER)")
    hist = [("https://www.youtube.com/", "YouTube", 410, 60), ("https://mail.google.com/mail/u/0/", "Inbox - Gmail", 220, 10),
            ("https://www.reddit.com/r/linux_gaming/", "r/linux_gaming", 90, 3), ("https://github.com/seymour6000-beep/facet-os", "facet-os", 140, 20),
            ("https://store.steampowered.com/", "Steam Store", 75, 5), ("https://www.protondb.com/", "ProtonDB", 40, 2),
            ("https://weather.gc.ca/city/pages/ns-1_metric_e.html", "Amherst - Weather", 60, 1),
            ("https://www.kijiji.ca/b-nova-scotia/l9002", "Kijiji Nova Scotia", 30, 1), ("chrome://settings/", "Settings", 9, 0),
            ("https://claude.ai/", "Claude", 300, 40)]
    for i, (u, t, v, ty) in enumerate(hist):
        h.execute("INSERT INTO urls(url, title, visit_count, typed_count, last_visit_time, hidden) VALUES(?,?,?,?,?,0)",
                  (u, t, v, ty, NOW_US - i * 3600 * 1000000))
    h.commit()
    h.close()

    t = sqlite3.connect(os.path.join(prof, "Top Sites"))
    t.execute("CREATE TABLE top_sites(url TEXT, url_rank INTEGER, title TEXT)")
    for i, (u, ti) in enumerate([("https://www.youtube.com/", "YouTube"), ("https://claude.ai/", "Claude"),
                                 ("https://mail.google.com/", "Gmail"), ("https://github.com/", "GitHub"),
                                 ("https://www.reddit.com/", "Reddit"), ("https://store.steampowered.com/", "Steam"),
                                 ("https://www.protondb.com/", "ProtonDB"), ("https://www.kijiji.ca/", "Kijiji")]):
        t.execute("INSERT INTO top_sites VALUES(?,?,?)", (u, i, ti))
    t.commit()
    t.close()

    w = sqlite3.connect(os.path.join(prof, "Web Data"))
    w.execute("CREATE TABLE meta(key TEXT, value TEXT)")
    w.execute("CREATE TABLE keywords(id INTEGER PRIMARY KEY, short_name TEXT, keyword TEXT, url TEXT)")
    w.execute("INSERT INTO keywords VALUES(2, 'Google', 'google.com', '{google:baseURL}search?q={searchTerms}&{google:RLZ}')")
    w.execute("INSERT INTO keywords VALUES(3, 'DuckDuckGo', 'duckduckgo.com', 'https://duckduckgo.com/?q={searchTerms}')")
    w.execute("INSERT INTO keywords VALUES(4, 'YouTube', 'youtube.com', 'https://www.youtube.com/results?search_query={searchTerms}')")
    w.execute("INSERT INTO meta VALUES('Default Search Provider ID', '2')")
    w.commit()
    w.close()
    with open(os.path.join(prof, "Preferences"), "w") as f:
        json.dump({"browser": {}}, f)

    lg = sqlite3.connect(os.path.join(prof, "Login Data"))
    lg.execute("CREATE TABLE logins(origin_url TEXT, action_url TEXT, username_value TEXT, password_value BLOB, "
               "signon_realm TEXT, date_created INTEGER, blacklisted_by_user INTEGER)")
    rows = [("https://accounts.google.com/signin", "greg.example@gmail.com", enc(k11, b"g00gle-pass!"), 0),
            ("https://store.steampowered.com/login/", "flappy", enc(k11, b"steam-secret-42"), 0),
            ("https://www.reddit.com/login/", "flappy_ns", enc(k10, b"old-v10-pass", b"v10"), 0),
            ("https://bank.example.ca/", "", b"", 1)]
    for o, u, p, bl in rows:
        lg.execute("INSERT INTO logins VALUES(?,?,?,?,?,?,?)", (o, o, u, p, o, NOW_US, bl))
    lg.commit()
    lg.close()

    c = sqlite3.connect(os.path.join(prof, "Network", "Cookies"))
    c.execute("CREATE TABLE meta(key TEXT, value TEXT)")
    c.execute("INSERT INTO meta VALUES('version', '24')")
    c.execute("CREATE TABLE cookies(host_key TEXT, name TEXT, value TEXT, encrypted_value BLOB, path TEXT, expires_utc INTEGER, "
              "is_secure INTEGER, is_httponly INTEGER, samesite INTEGER, has_expires INTEGER, is_persistent INTEGER)")
    far = NOW_US + 3 * 365 * 86400 * 1000000
    for host, name, val in [(".google.com", "SID", "sid-value-123"), (".youtube.com", "LOGIN_INFO", "yt-login"),
                            ("github.com", "user_session", "gh-sess"), (".reddit.com", "token_v2", "rd-token")]:
        blob = enc(k11, hashlib.sha256(host.encode()).digest() + val.encode())
        c.execute("INSERT INTO cookies VALUES(?,?,?,?,?,?,?,?,?,?,?)", (host, name, "", blob, "/", far, 1, 1, 0, 1, 1))
    c.execute("INSERT INTO cookies VALUES(?,?,?,?,?,?,?,?,?,?,?)", (".old.example", "gone", "x", b"", "/", 1000, 0, 0, -1, 1, 1))
    c.commit()
    c.close()

    # session: window 1 with three tabs (one closed), selected nav index
    cmds = []

    def cmd(cid, payload):
        cmds.append(struct.pack("<HB", len(payload) + 1, cid) + payload)

    def nav(tab, idx, u, title):
        body = struct.pack("<ii", tab, idx) + pickle_str(u) + pickle_str16(title)
        cmd(6, struct.pack("<I", len(body)) + body)
    for tab, pos in ((11, 0), (12, 1), (13, 2), (14, 3)):
        cmd(0, struct.pack("<ii", 1, tab))
        cmd(2, struct.pack("<ii", tab, pos))
    nav(11, 0, "https://www.youtube.com/", "YouTube")
    nav(11, 1, "https://www.youtube.com/watch?v=abc", "Linux gaming video")
    cmd(7, struct.pack("<ii", 11, 1))
    nav(12, 0, "https://github.com/seymour6000-beep/facet-os", "facet-os")
    cmd(7, struct.pack("<ii", 12, 0))
    nav(13, 0, "https://www.reddit.com/", "Reddit")
    cmd(16, struct.pack("<iq", 13, 0))
    nav(14, 0, "https://claude.ai/", "Claude")
    cmd(12, struct.pack("<i?xxx", 14, True))
    with open(os.path.join(prof, "Sessions", "Session_13400000000000000"), "wb") as f:
        f.write(b"SNSS" + struct.pack("<i", 3) + b"".join(cmds))

    ext = os.path.join(prof, "Extensions", "abcdefghijklmnopabcdefghijklmnop", "1.2.0_0")
    os.makedirs(os.path.join(ext, "_locales", "en"), exist_ok=True)
    with open(os.path.join(ext, "manifest.json"), "w") as f:
        json.dump({"manifest_version": 3, "name": "__MSG_appName__", "version": "1.2.0", "default_locale": "en",
                   "content_scripts": [{"matches": ["<all_urls>"], "js": ["mark.js"]}]}, f)
    with open(os.path.join(ext, "_locales", "en", "messages.json"), "w") as f:
        json.dump({"appName": {"message": "Page Marker"}}, f)
    with open(os.path.join(ext, "mark.js"), "w") as f:
        f.write("document.documentElement.setAttribute('data-page-marker', '1');\n")
    return root


if __name__ == "__main__":
    make(sys.argv[1], *(sys.argv[2:3]))
    print("fake Chrome profile in", sys.argv[1])
