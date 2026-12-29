#!/usr/bin/python3 -I
"""Alloy Browser helper: brings everything over from Google Chrome, and keeps
saved passwords in the system keyring.

  browser.py find                     -> JSON {"ok", "found", "running", "profiles", "last", "where"}
  browser.py import [PROFILE]         -> JSON {"ok", "counts", "cookies", "tabs", "engine", "extensions", "notes"}
  browser.py db-init                  -> JSON {"ok", "path"}
  browser.py password-get ID          -> JSON {"ok", "password"}
  browser.py password-save            -> stdin JSON {"origin", "username", "password"} -> {"ok", "id"}
  browser.py password-delete ID       -> JSON {"ok"}
  browser.py is-default | make-default -> JSON {"ok", "isDefault"}

What comes over from Chrome: bookmarks (and the bookmarks bar), history, most
visited sites, the tabs that were open, the default search engine and the other
search shortcuts, saved passwords (and the "never save" sites), cookies so you
stay signed in to websites, and extensions (Qt WebEngine 6.10+ loads Chrome
extensions as a preview; some extension features don't work there yet).
Google sync, payment cards and DRM video (Netflix and the like) don't come
over: Chrome keeps those to itself.

The browser's own data lives in the same SQLite database Alloy Browser's QML
opens with LocalStorage ($XDG_DATA_HOME/facet/browser/Databases/<md5>.sqlite).
Passwords never go in that file: only the site and user name do, and the
passwords themselves are one entry in the keyring (secret-tool), like Alloy Mail.

Chrome encrypts passwords and cookies with a key kept in KDE Wallet / the
Secret Service ("Chrome Safe Storage"), or with Chrome's fixed fallback key.
Decryption is AES-128-CBC, done below in plain Python (standard library only).
"""
import base64
import hashlib
import json
import os
import re
import shutil
import sqlite3
import struct
import subprocess
import sys
import tempfile
import time

HOME = os.path.expanduser("~")
DATA = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.join(HOME, ".local/share"), "facet", "browser")
DB_NAME = "VertexBrowser"
DB_VERSION = "1"
KEYRING_ATTRS = ["service", "vertex-browser", "kind", "passwords"]
MAX_HISTORY = 100000
WIN_EPOCH_US = 11644473600 * 1000000   # 1601-01-01 -> 1970-01-01, in microseconds

SCHEMA = [
    "CREATE TABLE IF NOT EXISTS bookmarks(id INTEGER PRIMARY KEY, parent INTEGER, folder INTEGER, title TEXT, url TEXT, pos REAL, source TEXT)",
    "CREATE TABLE IF NOT EXISTS history(url TEXT PRIMARY KEY, title TEXT, visits INTEGER, typed INTEGER, last INTEGER)",
    "CREATE INDEX IF NOT EXISTS history_last ON history(last)",
    "CREATE TABLE IF NOT EXISTS logins(id INTEGER PRIMARY KEY, origin TEXT, host TEXT, username TEXT, updated INTEGER, UNIQUE(origin, username))",
    "CREATE TABLE IF NOT EXISTS never(host TEXT PRIMARY KEY)",
    "CREATE TABLE IF NOT EXISTS settings(key TEXT PRIMARY KEY, value TEXT)",
    "CREATE TABLE IF NOT EXISTS engines(keyword TEXT PRIMARY KEY, name TEXT, url TEXT)",
    "CREATE TABLE IF NOT EXISTS topsites(url TEXT PRIMARY KEY, title TEXT, rank INTEGER)",
    "CREATE TABLE IF NOT EXISTS session(pos INTEGER, url TEXT, title TEXT, pinned INTEGER)",
    "CREATE TABLE IF NOT EXISTS downloads(id INTEGER PRIMARY KEY, url TEXT, path TEXT, name TEXT, time INTEGER, state TEXT, size INTEGER)",
]
ROOTS = [(1, "Bookmarks bar"), (2, "Other bookmarks"), (3, "Mobile bookmarks")]


def out(obj, code=0):
    sys.stdout.write(json.dumps(obj, ensure_ascii=False))
    sys.stdout.flush()
    return code


def fail(msg):
    return out({"ok": False, "message": msg}, 1)


# ---------------------------------------------------------------- our database
def db_path():
    dbid = hashlib.md5(DB_NAME.encode()).hexdigest()
    return os.path.join(DATA, "Databases", dbid + ".sqlite")


def db_open():
    path = db_path()
    os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
    ini = path[:-len(".sqlite")] + ".ini"
    if not os.path.exists(ini):
        # Qt's LocalStorage keeps this beside each database and checks the version.
        with open(ini, "w") as f:
            f.write("[General]\nName=%s\nVersion=%s\nDescription=Alloy Browser\nEstimatedSize=100000000\nDriver=QSQLITE\n"
                    % (DB_NAME, DB_VERSION))
    con = sqlite3.connect(path, timeout=15)
    for s in SCHEMA:
        con.execute(s)
    for rid, title in ROOTS:
        con.execute("INSERT OR IGNORE INTO bookmarks(id, parent, folder, title, url, pos, source) VALUES(?, 0, 1, ?, '', ?, 'vertex')",
                    (rid, title, rid))
    con.commit()
    try:
        os.chmod(path, 0o600)
    except OSError:
        pass
    return con


# ---------------------------------------------------------------- AES-128-CBC (decrypt + encrypt for tests)
def _xt(a):
    a <<= 1
    return (a ^ 0x11B) & 0xFF if a & 0x100 else a


def _mul(a, b):
    r = 0
    while b:
        if b & 1:
            r ^= a
        a = _xt(a)
        b >>= 1
    return r


def _make_sbox():
    inv = [0] * 256
    for i in range(1, 256):
        for j in range(1, 256):
            if _mul(i, j) == 1:
                inv[i] = j
                break
    sbox = []
    for i in range(256):
        b = inv[i]
        s = b
        for k in range(1, 5):
            s ^= ((b << k) | (b >> (8 - k))) & 0xFF
        sbox.append(s ^ 0x63)
    return sbox


SBOX = _make_sbox()
INV_SBOX = [0] * 256
for _i, _v in enumerate(SBOX):
    INV_SBOX[_v] = _i
MUL = {n: [_mul(i, n) for i in range(256)] for n in (2, 3, 9, 11, 13, 14)}


def _expand(key):
    rcon = 1
    w = [list(key[i:i + 4]) for i in range(0, 16, 4)]
    for i in range(4, 44):
        t = list(w[i - 1])
        if i % 4 == 0:
            t = t[1:] + t[:1]
            t = [SBOX[x] for x in t]
            t[0] ^= rcon
            rcon = _xt(rcon)
        w.append([w[i - 4][j] ^ t[j] for j in range(4)])
    return [sum(w[r * 4:r * 4 + 4], []) for r in range(11)]


def _enc_block(rk, b):
    s = [b[i] ^ rk[0][i] for i in range(16)]
    for r in range(1, 11):
        s = [SBOX[x] for x in s]
        s = [s[(i + 4 * (i % 4)) % 16] for i in range(16)]          # shift rows
        if r != 10:
            m2, m3 = MUL[2], MUL[3]
            n = []
            for c in range(4):
                a0, a1, a2, a3 = s[4 * c:4 * c + 4]
                n += [m2[a0] ^ m3[a1] ^ a2 ^ a3, a0 ^ m2[a1] ^ m3[a2] ^ a3,
                      a0 ^ a1 ^ m2[a2] ^ m3[a3], m3[a0] ^ a1 ^ a2 ^ m2[a3]]
            s = n
        s = [s[i] ^ rk[r][i] for i in range(16)]
    return s


def _dec_block(rk, b):
    s = [b[i] ^ rk[10][i] for i in range(16)]
    for r in range(9, -1, -1):
        s = [s[(i - 4 * (i % 4)) % 16] for i in range(16)]          # inverse shift rows
        s = [INV_SBOX[x] for x in s]
        s = [s[i] ^ rk[r][i] for i in range(16)]
        if r != 0:
            m9, m11, m13, m14 = MUL[9], MUL[11], MUL[13], MUL[14]
            n = []
            for c in range(4):
                a0, a1, a2, a3 = s[4 * c:4 * c + 4]
                n += [m14[a0] ^ m11[a1] ^ m13[a2] ^ m9[a3], m9[a0] ^ m14[a1] ^ m11[a2] ^ m13[a3],
                      m13[a0] ^ m9[a1] ^ m14[a2] ^ m11[a3], m11[a0] ^ m13[a1] ^ m9[a2] ^ m14[a3]]
            s = n
    return s


IV = b" " * 16


def aes_cbc_decrypt(key, data):
    """None if the padding doesn't check out (wrong key)."""
    if not data or len(data) % 16:
        return None
    rk = _expand(key)
    prev = IV
    outb = bytearray()
    for i in range(0, len(data), 16):
        blk = data[i:i + 16]
        d = _dec_block(rk, blk)
        outb += bytes(d[j] ^ prev[j] for j in range(16))
        prev = blk
    pad = outb[-1]
    if pad < 1 or pad > 16 or outb[-pad:] != bytes([pad]) * pad:
        return None
    return bytes(outb[:-pad])


def aes_cbc_encrypt(key, data):
    rk = _expand(key)
    pad = 16 - len(data) % 16
    data = data + bytes([pad]) * pad
    prev = IV
    outb = bytearray()
    for i in range(0, len(data), 16):
        blk = bytes(data[i + j] ^ prev[j] for j in range(16))
        prev = bytes(_enc_block(rk, blk))
        outb += prev
    return bytes(outb)


def derive(password):
    return hashlib.pbkdf2_hmac("sha1", password, b"saltysalt", 1, 16)


# ---------------------------------------------------------------- finding Chrome
def chrome_roots():
    cfg = os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config")
    return [
        os.path.join(HOME, ".var/app/com.google.Chrome/config/google-chrome"),     # Flatpak (Alloy's normal Chrome)
        os.path.join(cfg, "google-chrome"),
        os.path.join(HOME, ".var/app/org.chromium.Chromium/config/chromium"),
        os.path.join(cfg, "chromium"),
    ]


def chrome_root():
    override = os.environ.get("VERTEX_CHROME_DIR")
    if override:
        return override if os.path.isdir(override) else None
    best = None
    for r in chrome_roots():
        if os.path.isdir(r) and (os.path.exists(os.path.join(r, "Local State")) or os.path.isdir(os.path.join(r, "Default"))):
            t = os.path.getmtime(r)
            if best is None or t > best[0]:
                best = (t, r)
    return best[1] if best else None


def chrome_running():
    for pid in os.listdir("/proc"):
        if not pid.isdigit():
            continue
        try:
            with open("/proc/%s/comm" % pid) as f:
                if f.read().strip() in ("chrome", "google-chrome", "chromium", "chromium-browser"):
                    return True
        except OSError:
            pass
    return False


def profiles(root):
    names = {}
    last = "Default"
    try:
        with open(os.path.join(root, "Local State"), encoding="utf-8") as f:
            ls = json.load(f)
        prof = ls.get("profile", {})
        for d, info in (prof.get("info_cache") or {}).items():
            names[d] = info.get("name") or info.get("gaia_name") or d
        last = prof.get("last_used") or last
    except (OSError, ValueError):
        pass
    found = []
    for d in sorted(os.listdir(root)):
        if (d == "Default" or d.startswith("Profile ")) and os.path.isdir(os.path.join(root, d)):
            found.append({"dir": d, "name": names.get(d, "Person 1" if d == "Default" else d)})
    if not any(p["dir"] == last for p in found) and found:
        last = found[0]["dir"]
    return found, last


def cmd_find():
    root = chrome_root()
    if not root:
        return out({"ok": True, "found": False, "running": chrome_running(), "profiles": []})
    found, last = profiles(root)
    return out({"ok": True, "found": bool(found), "running": chrome_running(), "profiles": found,
                "last": last, "where": root})


# ---------------------------------------------------------------- Chrome's keys
def keyring_passwords():
    """Chrome's "Chrome Safe Storage" secret, from wherever this PC keeps it."""
    tries = [
        ["secret-tool", "lookup", "application", "chrome"],
        ["secret-tool", "lookup", "xdg:schema", "chrome_libsecret_os_crypt_password_v2"],
        ["secret-tool", "lookup", "application", "chromium"],
    ]
    for wallet_bin in ("kwallet-query", "kwallet6-query", "kwallet5-query"):
        for folder, entry in (("Chrome Keys", "Chrome Safe Storage"), ("Chromium Keys", "Chromium Safe Storage")):
            tries.append([wallet_bin, "-r", entry, "-f", folder, "kdewallet"])
    found = []
    for argv in tries:
        if not shutil.which(argv[0]):
            continue
        try:
            p = subprocess.run(argv, capture_output=True, timeout=40)
        except (OSError, subprocess.SubprocessError):
            continue
        pw = p.stdout.rstrip(b"\n")
        if p.returncode == 0 and pw and b"Failed" not in pw and pw not in found:
            found.append(pw)
    return found


class Decryptor:
    def __init__(self):
        self.v10 = [derive(b"peanuts")]
        self._v11 = None
        self.good = None
        self.failed = 0

    def v11(self):
        if self._v11 is None:
            self._v11 = [derive(p) for p in keyring_passwords()] + [derive(b"")]
        return self._v11

    def decrypt(self, blob):
        if not blob:
            return b""
        blob = bytes(blob)
        tag, body = blob[:3], blob[3:]
        if tag == b"v10":
            keys = self.v10 + self.v11()
        elif tag == b"v11":
            keys = self.v11() + self.v10
        else:
            return blob            # very old, unencrypted
        if self.good in keys:
            keys = [self.good] + [k for k in keys if k != self.good]
        for k in keys:
            r = aes_cbc_decrypt(k, body)
            if r is not None:
                self.good = k
                return r
        self.failed += 1
        return None


# ---------------------------------------------------------------- reading Chrome's files
def copy_db(src, tmp):
    """Chrome keeps its databases locked while it runs: read a copy."""
    if not os.path.exists(src):
        return None
    dst = os.path.join(tmp, os.path.basename(src).replace(" ", "_"))
    shutil.copyfile(src, dst)
    for ext in ("-wal", "-journal"):
        if os.path.exists(src + ext):
            shutil.copyfile(src + ext, dst + ext)
    con = sqlite3.connect(dst)          # not read-only: a copy made mid-write needs its journal rolled back first
    con.row_factory = sqlite3.Row
    return con


def win_to_ms(us):
    if not us:
        return 0
    return max(0, (int(us) - WIN_EPOCH_US) // 1000)


# 3.9.2: newer Chrome keeps the bookmarks of a signed-in Google account in their
# own file, "Account Bookmarks", next to the PC-only "Bookmarks". Both come over;
# a bookmark that's in both shows once.
BOOKMARK_FILES = ("Account Bookmarks", "Bookmarks")


def bookmark_files(prof):
    return [os.path.join(prof, f) for f in BOOKMARK_FILES if os.path.isfile(os.path.join(prof, f))]


def read_bookmarks(prof):
    """The bookmarks, or None if a file couldn't be read (so nothing gets thrown away over it)."""
    items = []          # (root_id, path_tuple_of_parents, index, node)
    seen = {}           # (root, folder names, kind, url or name) -> item index

    def walk(node, root_id, parents, names):
        for i, ch in enumerate(node.get("children") or []):
            folder = ch.get("type") == "folder"
            key = (root_id, names, "f" if folder else "u", ch.get("name", "") if folder else ch.get("url", ""))
            if key in seen:
                idx = seen[key]
            else:
                items.append((root_id, parents, i, ch))
                idx = seen[key] = len(items) - 1
            if folder:
                walk(ch, root_id, parents + (idx,), names + (ch.get("name", ""),))
    for path in bookmark_files(prof):
        try:
            with open(path, encoding="utf-8") as f:
                roots = json.load(f).get("roots", {})
        except (OSError, ValueError, AttributeError):
            return None
        for key, rid in (("bookmark_bar", 1), ("other", 2), ("synced", 3)):
            if isinstance(roots.get(key), dict):
                walk(roots[key], rid, (), ())
    return items


def read_history(con):
    rows = con.execute("SELECT url, title, visit_count, typed_count, last_visit_time FROM urls "
                       "WHERE hidden = 0 ORDER BY last_visit_time DESC LIMIT ?", (MAX_HISTORY,)).fetchall()
    return [(r["url"], r["title"] or "", r["visit_count"] or 0, r["typed_count"] or 0, win_to_ms(r["last_visit_time"]))
            for r in rows if r["url"] and not r["url"].startswith(("chrome:", "chrome-extension:", "data:"))]


def read_topsites(prof, tmp, history):
    con = copy_db(os.path.join(prof, "Top Sites"), tmp)
    sites = []
    if con:
        try:
            for r in con.execute("SELECT url, title, url_rank FROM top_sites ORDER BY url_rank"):
                sites.append((r["url"], r["title"] or "", r["url_rank"]))
        except sqlite3.Error:
            pass
        con.close()
    if not sites:
        ranked = sorted(history, key=lambda h: -h[2])
        seen = set()
        for url, title, visits, _t, _l in ranked:
            host = re.sub(r"^https?://(www\.)?", "", url).split("/")[0]
            if host in seen or not url.startswith("http"):
                continue
            seen.add(host)
            sites.append((url.split("?")[0], title, len(sites)))
            if len(sites) >= 12:
                break
    return sites[:12]


def fix_template(url):
    if not url:
        return ""
    if "{google:baseURL}" in url:
        return "https://www.google.com/search?q=%s"
    url = url.replace("{searchTerms}", "%s").replace("{inputEncoding}", "UTF-8").replace("{outputEncoding}", "UTF-8")
    url = re.sub(r"\{google:[^}]*\}", "", url)
    url = re.sub(r"\{[^}]*\?\}", "", url)
    url = url.replace("&&", "&").replace("?&", "?")
    return url if "%s" in url and url.startswith("http") else ""


def read_engines(prof, tmp):
    con = copy_db(os.path.join(prof, "Web Data"), tmp)
    engines, default = [], None
    if not con:
        return engines, default
    try:
        did = None
        try:
            r = con.execute("SELECT value FROM meta WHERE key = 'Default Search Provider ID'").fetchone()
            did = int(r[0]) if r else None
        except (sqlite3.Error, ValueError, TypeError):
            pass
        for r in con.execute("SELECT id, short_name, keyword, url FROM keywords"):
            u = fix_template(r["url"])
            if not u:
                continue
            e = {"keyword": r["keyword"] or "", "name": r["short_name"] or r["keyword"], "url": u}
            engines.append(e)
            if did is not None and r["id"] == did:
                default = e
    except sqlite3.Error:
        pass
    con.close()
    try:
        with open(os.path.join(prof, "Preferences"), encoding="utf-8") as f:
            pref = json.load(f)
        t = ((pref.get("default_search_provider_data") or {}).get("template_url_data") or {})
        u = fix_template(t.get("url", ""))
        if u:
            default = {"keyword": t.get("keyword", ""), "name": t.get("short_name", ""), "url": u}
    except (OSError, ValueError):
        pass
    return engines, default


def read_passwords(prof, tmp, dec):
    logins, never = [], []
    for name in ("Login Data", "Login Data For Account"):
        con = copy_db(os.path.join(prof, name), tmp)
        if not con:
            continue
        try:
            cols = {c[1] for c in con.execute("PRAGMA table_info(logins)")}
            changed = "date_password_modified" if "date_password_modified" in cols else "0"
            for r in con.execute("SELECT origin_url, signon_realm, username_value, password_value, blacklisted_by_user, "
                                 "MAX(date_created, %s) AS changed FROM logins" % changed):
                origin = r["origin_url"] or r["signon_realm"] or ""
                if not origin.startswith("http"):
                    continue
                host = re.sub(r"^https?://", "", origin).split("/")[0].lower()
                if r["blacklisted_by_user"]:
                    never.append(host)
                    continue
                pw = dec.decrypt(r["password_value"])
                if pw is None:
                    continue
                try:
                    pw = pw.decode("utf-8")
                except UnicodeDecodeError:
                    continue
                if not pw:
                    continue
                m = re.match(r"^(https?://[^/]+)", origin)
                logins.append({"origin": m.group(1) if m else origin, "host": host,
                               "username": r["username_value"] or "", "password": pw,
                               "updated": win_to_ms(r["changed"])})
        except sqlite3.Error:
            pass
        con.close()
    return logins, never


def read_cookies(prof, tmp, dec):
    path = os.path.join(prof, "Network", "Cookies")
    if not os.path.exists(path):
        path = os.path.join(prof, "Cookies")
    con = copy_db(path, tmp)
    if not con:
        return []
    meta_version = 0
    try:
        r = con.execute("SELECT value FROM meta WHERE key = 'version'").fetchone()
        meta_version = int(r[0]) if r else 0
    except (sqlite3.Error, ValueError, TypeError):
        pass
    now_ms = int(time.time() * 1000)
    cookies = []
    try:
        cols = {c[1] for c in con.execute("PRAGMA table_info(cookies)")}
        same = "samesite" if "samesite" in cols else "-1 AS samesite"
        for r in con.execute("SELECT host_key, name, value, encrypted_value, path, expires_utc, is_secure, is_httponly, "
                             "%s, has_expires, is_persistent FROM cookies" % same):
            value = r["value"] or ""
            if not value and r["encrypted_value"]:
                raw = dec.decrypt(r["encrypted_value"])
                if raw is None:
                    continue
                # Chrome 130+ puts a SHA-256 of the domain in front of the value.
                if meta_version >= 24 and len(raw) >= 32 and raw[:32] == hashlib.sha256(r["host_key"].encode()).digest():
                    raw = raw[32:]
                try:
                    value = raw.decode("utf-8")
                except UnicodeDecodeError:
                    continue
            exp = 0
            if r["has_expires"] and r["expires_utc"]:
                exp = (int(r["expires_utc"]) - WIN_EPOCH_US) // 1000
                if exp < now_ms:
                    continue            # already expired
            cookies.append({"domain": r["host_key"], "name": r["name"], "value": value, "path": r["path"] or "/",
                            "expires": exp, "secure": bool(r["is_secure"]), "httpOnly": bool(r["is_httponly"]),
                            "sameSite": int(r["samesite"]) if r["samesite"] is not None else -1})
    except sqlite3.Error:
        pass
    con.close()
    return cookies


# --- open tabs: Chrome's session file (SNSS) ---
def _pickle_string(buf, off):
    n = struct.unpack_from("<i", buf, off)[0]
    off += 4
    s = buf[off:off + n]
    return s.decode("utf-8", "replace"), off + ((n + 3) & ~3)


def _pickle_string16(buf, off):
    n = struct.unpack_from("<i", buf, off)[0]
    off += 4
    s = buf[off:off + n * 2]
    return s.decode("utf-16-le", "replace"), off + ((n * 2 + 3) & ~3)


def read_session(prof):
    d = os.path.join(prof, "Sessions")
    files = []
    if os.path.isdir(d):
        files = [os.path.join(d, f) for f in os.listdir(d) if f.startswith("Session_")]
    for old in ("Current Session", "Last Session"):
        if os.path.exists(os.path.join(prof, old)):
            files.append(os.path.join(prof, old))
    if not files:
        return []
    path = max(files, key=os.path.getmtime)
    with open(path, "rb") as f:
        data = f.read()
    if data[:4] != b"SNSS":
        return []
    tabs, windows_closed, win_sel = {}, set(), {}

    def tab(tid):
        return tabs.setdefault(tid, {"win": 0, "index": 0, "navs": {}, "sel": -1, "pinned": False, "closed": False})
    off = 8
    while off + 3 <= len(data):
        size = struct.unpack_from("<H", data, off)[0]
        if size == 0 or off + 2 + size > len(data):
            break
        cid = data[off + 2]
        p = data[off + 3:off + 2 + size]
        off += 2 + size
        try:
            if cid == 0 and len(p) >= 8:                       # tab -> window
                w, t = struct.unpack_from("<ii", p)
                tab(t)["win"] = w
            elif cid == 2 and len(p) >= 8:                     # tab's place in the window
                t, i = struct.unpack_from("<ii", p)
                tab(t)["index"] = i
            elif cid == 6 and len(p) >= 12:                    # a page in a tab's history
                t, i = struct.unpack_from("<ii", p, 4)
                url, o = _pickle_string(p, 12)
                title, o = _pickle_string16(p, o)
                tab(t)["navs"][i] = (url, title)
            elif cid == 7 and len(p) >= 8:                     # which page the tab is on
                t, i = struct.unpack_from("<ii", p)
                tab(t)["sel"] = i
            elif cid == 12 and len(p) >= 5:
                t = struct.unpack_from("<i", p)[0]
                tab(t)["pinned"] = bool(p[4])
            elif cid == 16 and len(p) >= 4:
                tab(struct.unpack_from("<i", p)[0])["closed"] = True
            elif cid == 17 and len(p) >= 4:
                windows_closed.add(struct.unpack_from("<i", p)[0])
            elif cid == 8 and len(p) >= 8:
                w, i = struct.unpack_from("<ii", p)
                win_sel[w] = i
        except (struct.error, IndexError):
            continue
    result = []
    for tid, t in sorted(tabs.items(), key=lambda kv: (kv[1]["win"], kv[1]["index"])):
        if t["closed"] or t["win"] in windows_closed or not t["navs"]:
            continue
        nav = t["navs"].get(t["sel"]) or t["navs"][max(t["navs"])]
        url = nav[0]
        if not url.startswith(("http://", "https://")):
            continue
        result.append({"url": url, "title": nav[1], "pinned": t["pinned"]})
    return result[:60]


# --- extensions: Chrome keeps each one unpacked in <profile>/Extensions/<id>/<version> ---
def _ext_name(d, manifest):
    name = manifest.get("name", "")
    m = re.match(r"^__MSG_(.+)__$", name)
    if m:
        key = m.group(1).lower()
        for loc in (manifest.get("default_locale") or "en", "en", "en_US", "en_GB"):
            try:
                with open(os.path.join(d, "_locales", loc, "messages.json"), encoding="utf-8-sig") as f:
                    msgs = {k.lower(): v for k, v in json.load(f).items()}
                if key in msgs:
                    return msgs[key].get("message", name)
            except (OSError, ValueError, AttributeError):
                continue
    return name


def read_extensions(prof):
    base = os.path.join(prof, "Extensions")
    disabled = set()
    try:
        with open(os.path.join(prof, "Secure Preferences"), encoding="utf-8") as f:
            sp = json.load(f)
        for eid, st in ((sp.get("extensions") or {}).get("settings") or {}).items():
            if st.get("state") == 0 or st.get("disable_reasons"):
                disabled.add(eid)
    except (OSError, ValueError, AttributeError):
        pass
    result = []
    if not os.path.isdir(base):
        return result
    for eid in sorted(os.listdir(base)):
        if eid == "Temp" or eid in disabled:
            continue
        vers = [v for v in os.listdir(os.path.join(base, eid)) if os.path.isfile(os.path.join(base, eid, v, "manifest.json"))]
        if not vers:
            continue
        ver = sorted(vers, key=lambda v: [int(x) if x.isdigit() else 0 for x in re.split(r"[._]", v)])[-1]
        d = os.path.join(base, eid, ver)
        try:
            with open(os.path.join(d, "manifest.json"), encoding="utf-8-sig") as f:
                manifest = json.load(f)
        except (OSError, ValueError):
            continue
        if manifest.get("theme"):
            continue            # Chrome themes don't apply here: Alloy has its own look
        result.append({"id": eid, "name": _ext_name(d, manifest) or eid, "version": manifest.get("version", ""),
                       "path": d, "mv": manifest.get("manifest_version", 2)})
    return result


# ---------------------------------------------------------------- keyring for our passwords
def keyring_load():
    if not shutil.which("secret-tool"):
        return None
    try:
        p = subprocess.run(["secret-tool", "lookup"] + KEYRING_ATTRS, capture_output=True, text=True, timeout=40)
    except (OSError, subprocess.SubprocessError):
        return None
    if p.returncode != 0 or not p.stdout.strip():
        # Nothing saved yet, or the keyring is locked? "search" lists the entry without
        # opening it. Taking a locked one for empty would overwrite every saved password.
        try:
            s = subprocess.run(["secret-tool", "search"] + KEYRING_ATTRS, capture_output=True, text=True, timeout=40)
        except (OSError, subprocess.SubprocessError):
            return None
        return None if "vertex-browser" in s.stdout + s.stderr else {}
    try:
        store = json.loads(p.stdout)
        return store if isinstance(store, dict) else None
    except ValueError:
        return None


def keyring_save(store):
    if not shutil.which("secret-tool"):
        return False
    try:
        p = subprocess.run(["secret-tool", "store", "--label", "Alloy Browser saved passwords"] + KEYRING_ATTRS,
                           input=json.dumps(store, separators=(",", ":")), text=True, capture_output=True, timeout=40)
    except (OSError, subprocess.SubprocessError):
        return False
    return p.returncode == 0


def login_key(origin, username):
    return origin + "\n" + username


# ---------------------------------------------------------------- import
def import_bookmarks(con, prof):
    """Mirror Chrome's bookmarks (bar, other, mobile) into ours; your own stay put.
    Chrome's are replaced as a whole each time, so nothing is ever doubled."""
    items = read_bookmarks(prof)
    if items is None:
        return con.execute("SELECT COUNT(*) FROM bookmarks WHERE source = 'chrome' AND folder = 0").fetchone()[0]
    # Your own bookmarks that you put inside one of Chrome's folders: remember which,
    # as that folder is about to be replaced by a new copy of itself.
    rows = {r[0]: r[1:] for r in con.execute("SELECT id, parent, title, source FROM bookmarks")}

    def folder_path(i):
        names = []
        while i in rows and i > 3:
            names.insert(0, rows[i][1])
            i = rows[i][0]
        return (i if i in (1, 2, 3) else 1, tuple(names))
    mine = [(i, folder_path(parent)) for i, (parent, _t, source) in rows.items()
            if source != "chrome" and i > 3 and (rows.get(parent) or (0, "", "chrome"))[2] == "chrome"]
    con.execute("DELETE FROM bookmarks WHERE source = 'chrome'")
    idmap = {}
    paths = {}
    n = 0
    base = con.execute("SELECT COALESCE(MAX(pos), 0) FROM bookmarks").fetchone()[0] + 1
    for k, (rid, parents, i, node) in enumerate(items):
        parent = idmap[parents[-1]] if parents else rid
        is_folder = node.get("type") == "folder"
        cur = con.execute("INSERT INTO bookmarks(parent, folder, title, url, pos, source) VALUES(?, ?, ?, ?, ?, 'chrome')",
                          (parent, 1 if is_folder else 0, node.get("name", ""), "" if is_folder else node.get("url", ""),
                           base + i))
        idmap[k] = cur.lastrowid
        if is_folder:
            paths[(rid, tuple(items[p][3].get("name", "") for p in parents) + (node.get("name", ""),))] = cur.lastrowid
        if not is_folder:
            n += 1
    for i, (root, names) in mine:
        con.execute("UPDATE bookmarks SET parent = ? WHERE id = ?", (paths.get((root, names), root), i))
    return n


def cmd_bookmarks(profile=None):
    """2.2.2: bookmarks only, quietly, every time Alloy Browser opens.
    No passwords or sign-ins, so it never asks KDE Wallet for anything."""
    root = chrome_root()
    if not root:
        return out({"ok": True, "skipped": "no-chrome", "bookmarks": 0})
    found, last = profiles(root)
    prof = os.path.join(root, profile or last)
    if not bookmark_files(prof):
        return out({"ok": True, "skipped": "no-bookmarks", "bookmarks": 0})
    con = db_open()
    try:
        n = import_bookmarks(con, prof)
        con.commit()
    finally:
        con.close()
    return out({"ok": True, "bookmarks": n})


def cmd_import(profile=None):
    root = chrome_root()
    if not root:
        return fail("Chrome isn't on this PC, or it has never been opened.")
    found, last = profiles(root)
    profile = profile or last
    prof = os.path.join(root, profile)
    if not os.path.isdir(prof):
        return fail("That Chrome profile wasn't found.")
    notes = []
    counts = {}
    dec = Decryptor()
    con = db_open()
    tmp = tempfile.mkdtemp(prefix="vertex-browser-")
    os.chmod(tmp, 0o700)
    tabs, cookies, engine, extensions = [], [], None, []
    try:
        # bookmarks
        counts["bookmarks"] = import_bookmarks(con, prof)
        con.commit()        # between steps: the browser waits for this file while a step is half done

        # history
        hcon = copy_db(os.path.join(prof, "History"), tmp)
        history = []
        if hcon:
            try:
                history = read_history(hcon)
            except sqlite3.Error:
                notes.append("History couldn't be read.")
            hcon.close()
        con.executemany(
            "INSERT INTO history(url, title, visits, typed, last) VALUES(?, ?, ?, ?, ?) "
            "ON CONFLICT(url) DO UPDATE SET title = CASE WHEN excluded.last > history.last THEN excluded.title ELSE history.title END, "
            "visits = MAX(history.visits, excluded.visits), typed = MAX(history.typed, excluded.typed), "
            "last = MAX(history.last, excluded.last)", history)
        counts["history"] = len(history)

        sites = read_topsites(prof, tmp, history)
        con.execute("DELETE FROM topsites")
        con.executemany("INSERT OR REPLACE INTO topsites(url, title, rank) VALUES(?, ?, ?)", sites)
        counts["topsites"] = len(sites)

        engines, engine = read_engines(prof, tmp)
        for e in engines:
            con.execute("INSERT OR REPLACE INTO engines(keyword, name, url) VALUES(?, ?, ?)", (e["keyword"], e["name"], e["url"]))
        if engine:
            con.execute("INSERT OR REPLACE INTO settings(key, value) VALUES('engine', ?)", (json.dumps(engine),))
        counts["engines"] = len(engines)
        con.commit()

        # passwords
        logins, never = read_passwords(prof, tmp, dec)
        for h in never:
            con.execute("INSERT OR IGNORE INTO never(host) VALUES(?)", (h,))
        con.commit()        # the keyring may ask you something next, and take its time
        counts["passwords"] = 0
        if logins:
            store = keyring_load()
            if store is None:
                notes.append("Passwords weren't brought over: this PC's keyring is locked or isn't available.")
            else:
                # one you changed here since Chrome saved it stays the way you changed it
                have = {(o, u): t or 0 for o, u, t in con.execute("SELECT origin, username, updated FROM logins")}
                logins = [lg for lg in logins if have.get((lg["origin"], lg["username"]), 0) <= lg["updated"]
                          or login_key(lg["origin"], lg["username"]) not in store]
                for lg in logins:
                    store[login_key(lg["origin"], lg["username"])] = lg["password"]
                if keyring_save(store):
                    for lg in logins:
                        con.execute("INSERT INTO logins(origin, host, username, updated) VALUES(?, ?, ?, ?) "
                                    "ON CONFLICT(origin, username) DO UPDATE SET updated = excluded.updated",
                                    (lg["origin"], lg["host"], lg["username"], lg["updated"]))
                    con.commit()
                    counts["passwords"] = len(logins)
                else:
                    notes.append("Passwords weren't brought over: the keyring said no.")
        cookies = read_cookies(prof, tmp, dec)
        counts["cookies"] = len(cookies)
        if dec.failed:
            notes.append("%d saved passwords or sign-ins couldn't be unlocked (Chrome's key wasn't found in KDE Wallet)."
                         % dec.failed)

        try:
            tabs = read_session(prof)
        except (OSError, struct.error):
            tabs = []
        counts["tabs"] = len(tabs)
        extensions = read_extensions(prof)
        counts["extensions"] = len(extensions)

        con.execute("INSERT OR REPLACE INTO settings(key, value) VALUES('imported', ?)",
                    (json.dumps({"time": int(time.time() * 1000), "profile": profile, "counts": counts}),))
        con.commit()
    finally:
        con.close()
        shutil.rmtree(tmp, ignore_errors=True)
    if chrome_running():
        notes.append("Chrome was open, so the last few minutes of it may be missing. Close Chrome and import again to top up.")
    notes.append("Google sync, payment cards and Netflix-style protected video stay in Chrome.")
    return out({"ok": True, "counts": counts, "cookies": cookies, "tabs": tabs, "engine": engine,
                "extensions": extensions, "notes": notes})


# ---------------------------------------------------------------- passwords
def cmd_password_get(lid):
    con = db_open()
    r = con.execute("SELECT origin, username FROM logins WHERE id = ?", (int(lid),)).fetchone()
    con.close()
    if not r:
        return fail("That password isn't saved any more.")
    store = keyring_load()
    if store is None:
        return fail("The keyring is locked or isn't available.")
    pw = store.get(login_key(r[0], r[1]))
    if pw is None:
        return fail("That password isn't in the keyring.")
    return out({"ok": True, "password": pw})


def cmd_password_save():
    try:
        req = json.loads(sys.stdin.read())
        origin, username, password = req["origin"], req.get("username", ""), req["password"]
    except (ValueError, KeyError, TypeError):
        return fail("Bad request.")
    m = re.match(r"^(https?://[^/]+)", origin or "")
    if not m or not password:
        return fail("Bad request.")
    origin = m.group(1).lower()
    store = keyring_load()
    if store is None:
        return fail("The keyring is locked or isn't available, so the password wasn't saved.")
    store[login_key(origin, username)] = password
    if not keyring_save(store):
        return fail("The keyring said no, so the password wasn't saved.")
    con = db_open()
    host = re.sub(r"^https?://", "", origin)
    con.execute("INSERT INTO logins(origin, host, username, updated) VALUES(?, ?, ?, ?) "
                "ON CONFLICT(origin, username) DO UPDATE SET updated = excluded.updated",
                (origin, host, username, int(time.time() * 1000)))
    con.commit()
    lid = con.execute("SELECT id FROM logins WHERE origin = ? AND username = ?", (origin, username)).fetchone()[0]
    con.close()
    return out({"ok": True, "id": lid})


def cmd_password_delete(lid):
    con = db_open()
    r = con.execute("SELECT origin, username FROM logins WHERE id = ?", (int(lid),)).fetchone()
    if r:
        store = keyring_load()
        if store is None and shutil.which("secret-tool"):
            con.close()
            return fail("The keyring is locked, so the password wasn't deleted.")
        if store and store.pop(login_key(r[0], r[1]), None) is not None and not keyring_save(store):
            con.close()
            return fail("The keyring said no, so the password wasn't deleted.")
        con.execute("DELETE FROM logins WHERE id = ?", (int(lid),))
        con.commit()
    con.close()
    return out({"ok": True})


# ---------------------------------------------------------------- default browser
DESKTOP = "vertex-browser.desktop"


def is_default():
    try:
        p = subprocess.run(["xdg-settings", "get", "default-web-browser"], capture_output=True, text=True, timeout=20)
        return p.stdout.strip() == DESKTOP
    except (OSError, subprocess.SubprocessError):
        return False


def cmd_make_default():
    try:
        subprocess.run(["xdg-settings", "set", "default-web-browser", DESKTOP], capture_output=True, timeout=20)
        for mime in ("x-scheme-handler/http", "x-scheme-handler/https", "text/html", "application/xhtml+xml"):
            subprocess.run(["xdg-mime", "default", DESKTOP, mime], capture_output=True, timeout=20)
    except (OSError, subprocess.SubprocessError):
        pass
    return out({"ok": True, "isDefault": is_default()})


def main(argv):
    if not argv:
        return fail(__doc__.strip().splitlines()[0])
    cmd, args = argv[0], argv[1:]
    try:
        if cmd == "find":
            return cmd_find()
        if cmd == "import":
            return cmd_import(args[0] if args else None)
        if cmd == "bookmarks":
            return cmd_bookmarks(args[0] if args else None)
        if cmd == "db-init":
            db_open().close()
            return out({"ok": True, "path": db_path()})
        if cmd == "password-get" and args:
            return cmd_password_get(args[0])
        if cmd == "password-save":
            return cmd_password_save()
        if cmd == "password-delete" and args:
            return cmd_password_delete(args[0])
        if cmd == "is-default":
            return out({"ok": True, "isDefault": is_default()})
        if cmd == "make-default":
            return cmd_make_default()
    except (OSError, sqlite3.Error, ValueError) as e:
        return fail("Something went wrong: %s" % e.__class__.__name__)
    return fail("Unknown command.")


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
