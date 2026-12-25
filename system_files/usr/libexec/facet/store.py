#!/usr/bin/python3 -I
"""Vertex Store's helper (5.3): what's on Flathub, what you have, and installing it.

  store.py home                    {pick, popular, trending, fresh}: each a list of apps
  store.py category NAME [PAGE]    {apps, more}     (game, audiovideo, graphics, office…)
  store.py search TEXT             {apps, more}
  store.py app ID                  everything about one app
  store.py installed               [{id, name, version, size, scope}]
  store.py updates                 [ID…] that have a newer version
  store.py install ID              progress, a line of JSON each: {step, pct} … {done, ok, error}
  store.py remove ID [data]        the same ("data": its settings and files too)
  store.py update ID|all           the same

An app in a list is {id, name, summary, icon, dev, verified}. Answers from Flathub are kept
for a few hours, and used when the internet is down.
"""
import errno
import hashlib
import html
import json
import os
import pty
import re
import signal
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

API = os.environ.get("VERTEX_STORE_API", "https://flathub.org/api/v2")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "facet", "store")
ID = re.compile(r"^[A-Za-z_][A-Za-z0-9_-]*(\.[A-Za-z0-9_-]+){2,}$")
CATEGORIES = {"audiovideo", "development", "education", "game", "graphics", "healthfitness", "network", "office", "science", "system", "utility"}
FRESH = 3 * 3600
PAGE = 48


class Offline(Exception):
    pass


def get(path, body=None, keep=FRESH):
    """JSON from Flathub, through the cache."""
    data = None if body is None else json.dumps(body).encode()
    f = os.path.join(CACHE, hashlib.sha256((path + "\0").encode() + (data or b"")).hexdigest()[:32] + ".json")

    def cached(age):
        try:
            if time.time() - os.stat(f).st_mtime < age:
                with open(f, encoding="utf-8") as h:
                    return json.load(h)
        except (OSError, ValueError):
            pass
        return None
    c = cached(keep)
    if c is not None:
        return c
    req = urllib.request.Request(API + path, data=data, headers={"User-Agent": "VertexStore", "Accept": "application/json", **({"Content-Type": "application/json"} if data else {})})
    try:
        with urllib.request.urlopen(req, timeout=12) as r:
            raw = r.read(20_000_000)
        out = json.loads(raw)
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return None
        old = cached(90 * 86400)
        if old is None:
            raise Offline(str(e)) from e
        return old
    except (OSError, ValueError) as e:
        old = cached(90 * 86400)
        if old is None:
            raise Offline(str(e)) from e
        return old
    try:
        os.makedirs(CACHE, mode=0o700, exist_ok=True)
        with open(f + ".tmp", "wb") as h:
            h.write(raw)
        os.replace(f + ".tmp", f)
    except OSError:
        pass
    return out


def tidy_cache():
    try:
        for n in os.listdir(CACHE):
            p = os.path.join(CACHE, n)
            if time.time() - os.stat(p).st_mtime > 30 * 86400:
                os.unlink(p)
    except OSError:
        pass


def link(u):
    """Pictures come from Flathub and nowhere else."""
    if not isinstance(u, str):
        return ""
    h = urllib.parse.urlsplit(u)
    host = (h.hostname or "").lower()
    return u if h.scheme == "https" and (host == "flathub.org" or host.endswith(".flathub.org")) else ""


def words(s, n=400):
    return re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]*>", " ", str(s or "")))).strip()[:n]


def text(s):
    """A description's HTML as plain text: paragraphs, and dots for lists."""
    s = re.sub(r"\s+", " ", str(s or ""))
    s = re.sub(r"<li[^>]*>\s*", "\n•  ", s, flags=re.I)
    s = re.sub(r"</?(p|ul|ol|h\d|div)[^>]*>|<br[^>]*>", "\n\n", s, flags=re.I)
    s = html.unescape(re.sub(r"<[^>]*>", "", s))
    s = re.sub(r"[ \t]*\n[ \t]*", "\n", s)
    s = re.sub(r"\n{3,}", "\n\n", s)
    return re.sub(r"\n\n(?=•)", "\n", s).strip()[:12000]


def app(h):
    i = h.get("app_id") or h.get("id") or ""
    if not ID.match(i):
        return None
    return {"id": i, "name": words(h.get("name"), 80) or i, "summary": words(h.get("summary"), 200), "icon": link(h.get("icon")),
            "dev": words(h.get("developer_name"), 80), "verified": h.get("verification_verified") is True}


def apps(r):
    """The apps in an answer: programs only (no add-ons), and only ones this kind of PC runs."""
    out = []
    for h in (r or {}).get("hits") or []:
        if not isinstance(h, dict) or h.get("type") not in (None, "desktop-application", "desktop", "console-application"):
            continue
        if h.get("arches") and "x86_64" not in h["arches"]:
            continue
        a = app(h)
        if a:
            out.append(a)
    return out


def listing(path, body=None):
    r = get(path, body)
    page, pages = (r or {}).get("page") or 1, (r or {}).get("totalPages") or 1
    return {"apps": apps(r), "more": page < pages}


def home():
    q = "?page=1&per_page=24&locale=en"
    pop = listing("/collection/popular" + q)["apps"]
    trend = listing("/collection/trending" + q)["apps"]
    fresh = listing("/collection/recently-added" + q)["apps"]
    pick = None
    try:
        d = get("/app-picks/app-of-the-day/" + time.strftime("%Y-%m-%d", time.gmtime()))
        a = details(d["app_id"]) if d and ID.match(str(d.get("app_id"))) else None
        if a and a["shots"]:
            pick = {k: a[k] for k in ("id", "name", "summary", "icon", "dev", "verified")}
            pick["shot"] = a["shots"][0]["big"]
    except (Offline, KeyError, TypeError):
        pass
    tidy_cache()
    return {"pick": pick, "popular": pop, "trending": trend, "fresh": fresh}


def shots(l):
    out = []
    for s in l or []:
        sizes = []
        for z in s.get("sizes") or []:
            try:
                u = link(z.get("src"))
                if u and str(z.get("scale") or "1") in ("1", "1x"):
                    sizes.append((int(z["width"]), int(z["height"]), u))
            except (KeyError, ValueError, TypeError):
                continue
        if not sizes:
            continue
        sizes.sort()
        small = next((z for z in sizes if z[0] >= 600), sizes[-1])
        out.append({"small": small[2], "big": sizes[-1][2], "w": sizes[-1][0], "h": sizes[-1][1], "caption": words(s.get("caption"), 200)})
    return out[:12]


def can(meta):
    """What it may touch, in plain words."""
    p = (meta or {}).get("permissions") or {}
    fs = [str(x).split(":")[0] for x in p.get("filesystems") or []]
    # (its own settings and the desktop's plumbing aren't your files)
    fs = [f for f in fs if f and not f.startswith(("!", "xdg-run", "xdg-config", "xdg-cache", "/run", "/tmp", "/etc", "/sys", "/usr", "/dev"))]
    out = []
    if any(f in ("host", "home", "~", "/", "/home", "/var/home") for f in fs):
        out.append("Can open all your files")
    elif fs:
        out.append("Can open some of your folders")
    if "network" in (p.get("shared") or []):
        out.append("Uses the internet")
    if "all" in (p.get("devices") or []):
        out.append("Can use your devices (like webcams and controllers)")
    return out or ["Kept apart from your files"]


def details(i):
    if not ID.match(i):
        return None
    a = get("/appstream/" + i + "?locale=en")
    if not a:
        return None
    try:
        s = get("/summary/" + i) or {}
    except Offline:
        s = {}
    try:
        v = get("/verification/" + i + "/status") or {}
    except Offline:
        v = {}
    out = app(dict(a, app_id=i))
    rel = next((r for r in a.get("releases") or [] if isinstance(r, dict)), {})
    try:
        when = time.strftime("%B %-d, %Y", time.gmtime(int(rel.get("timestamp") or 0))) if rel.get("timestamp") else ""
    except (ValueError, OverflowError, OSError):
        when = ""
    urls = a.get("urls") or {}
    page = str(urls.get("homepage") or "")
    out.update({"verified": v.get("verified") is True, "text": text(a.get("description")), "shots": shots(a.get("screenshots")), "version": words(rel.get("version"), 40), "updated": when, "news": text(rel.get("description"))[:3000],
                "download": s.get("download_size") or 0, "size": s.get("installed_size") or 0, "free": a.get("is_free_license") is True, "license": words(a.get("project_license"), 80),
                "homepage": page if re.match(r"^https?://[^\s\"'<>]+$", page) else "", "can": can(s.get("metadata")), "ended": a.get("is_eol") is True,
                "addon": a.get("type") not in ("desktop-application", "desktop", "console-application")})
    return out


# ---- this PC ----
def flatpak(*args, timeout=60):
    try:
        r = subprocess.run(["flatpak", *args], capture_output=True, text=True, timeout=timeout, env=dict(os.environ, LC_ALL="C.UTF-8", LANGUAGE="C"))
        return r.stdout if r.returncode == 0 else None
    except (OSError, subprocess.SubprocessError):
        return None


def installed():
    out = []
    text = flatpak("list", "--app", "--columns=application,name,version,size,installation")
    if text is None:
        raise Offline("flatpak")
    for line in text.splitlines():
        f = line.split("\t")
        if len(f) >= 5 and ID.match(f[0]):
            out.append({"id": f[0], "name": f[1] or f[0], "version": f[2], "size": f[3].replace("\u00a0", " "), "scope": "user" if f[4].strip() == "user" else "system"})
    return sorted(out, key=lambda a: a["name"].lower())


def updates():
    have = {a["id"] for a in installed()}
    text = flatpak("remote-ls", "--updates", "--app", "--columns=application", timeout=90)
    if text is None:
        raise Offline("updates")
    return sorted({line.strip() for line in text.splitlines()} & have)


def say(**kw):
    print(json.dumps(kw), flush=True)


ANSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]|\x1b[()][A-Z0-9]|\x1b[78=>]")
ERRORS = (
    (r"No space left|not enough (disk )?space", "There isn't enough free space on the drive."),
    (r"[Nn]ot authorized|[Aa]uthenticat|[Dd]eauthorized|Flatpak system operation .* not allowed", "It needs your password, and that was cancelled."),
    (r"[Uu]nable to load summary|[Cc]ould ?n[o']t resolve|[Cc]an't resolve|[Tt]imed? ?out|[Nn]etwork is unreachable|[Cc]onnection", "Flathub couldn't be reached. Check your internet, then try again."),
    (r"[Nn]othing matches|not found in remote|No remote refs found", "That app isn't on Flathub any more."),
    (r"is running|currently running", "Close the app first, then try again."),
)


def explain(tail):
    for pat, msg in ERRORS:
        if re.search(pat, tail):
            return msg
    return "That didn't work. Try again in a few minutes."


def watch(cmd, step):
    """Runs flatpak where it shows its progress (it only does that on a terminal), and passes
    it on: how far all its parts are together."""
    say(step=step, pct=0)
    pid, fd = pty.fork()
    if pid == 0:
        try:
            null = os.open("/dev/null", os.O_RDONLY)
            os.dup2(null, 0)
            os.execvpe("flatpak", ["flatpak", *cmd], dict(os.environ, LC_ALL="C.UTF-8", LANGUAGE="C", TERM="xterm", COLUMNS="100"))
        except OSError:
            pass
        os._exit(127)

    def stop(*_):
        try:
            os.kill(pid, signal.SIGINT)
        except OSError:
            pass
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    tail, last = "", -1
    while True:
        try:
            b = os.read(fd, 4096)
        except InterruptedError:
            continue
        except OSError as e:
            if e.errno == errno.EIO:
                break
            raise
        if not b:
            break
        tail = (tail + ANSI.sub("", b.decode("utf-8", "replace")))[-4000:]
        # "Installing 2/3… ████ 45%  3 MB/s": the part and how far it is, from one and the same line
        seen = re.findall(r"(?:Installing|Updating|Uninstalling)(?: (\d+)/(\d+))?(?:…|\.\.\.)[^\r\n%]*?(\d{1,3})%", tail)
        if seen:
            n, of, pct = int(seen[-1][0] or 1), int(seen[-1][1] or 1), int(seen[-1][2])
            now = int(100 * (n - 1 + min(100, pct) / 100) / of) if 0 < n <= of else 0
            if now > last:                          # never backwards
                last = now
                say(step=step, pct=min(99, now))
    _, status = os.waitpid(pid, 0)
    ok = os.waitstatus_to_exitcode(status) == 0
    say(done=True, ok=ok, error="" if ok else explain(tail))
    return 0 if ok else 1


def scope_of(i):
    try:
        return next(("--" + a["scope"] for a in installed() if a["id"] == i), "--system")
    except Offline:
        return "--system"


def main(a):
    if a and a[0] in ("install", "remove", "update") and len(a) >= 2 and (ID.match(a[1]) or a == ["update", "all"]):
        if a[0] == "install" and len(a) == 2:
            return watch(["install", "--system", "-y", "flathub", a[1]], "Installing")
        if a[0] == "remove" and (len(a) == 2 or a[2:] == ["data"]):
            return watch(["uninstall", scope_of(a[1]), "-y", *(["--delete-data"] if len(a) == 3 else []), a[1]], "Removing")
        if a == ["update", "all"]:
            return watch(["update", "-y"], "Updating")
        if a[0] == "update" and len(a) == 2:
            return watch(["update", scope_of(a[1]), "-y", a[1]], "Updating")
    try:
        if a == ["home"]:
            r = home()
        elif len(a) in (2, 3) and a[0] == "category" and a[1] in CATEGORIES and (len(a) == 2 or a[2].isdigit()):
            r = listing("/collection/category/%s?page=%d&per_page=%d&locale=en&sort_by=installs_last_month" % (a[1], int(a[2]) if len(a) == 3 else 1, PAGE))
        elif len(a) == 2 and a[0] == "search" and a[1].strip():
            r = listing("/search?locale=en", {"query": a[1].strip()[:100], "hits_per_page": PAGE, "page": 1})
        elif len(a) == 2 and a[0] == "app" and ID.match(a[1]):
            r = details(a[1])
            r = r or {"error": "gone"}
        elif a == ["installed"]:
            r = installed()
        elif a == ["updates"]:
            r = updates()
        else:
            print(__doc__.strip(), file=sys.stderr)
            return 2
    except Offline:
        r = {"error": "offline"}
    print(json.dumps(r))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
