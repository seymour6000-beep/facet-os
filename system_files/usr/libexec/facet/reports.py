#!/usr/bin/python3 -I
"""Vertex: send bug reports without the browser, and see what became of them (4.1).

  reports.py status            {"connected": bool}
  reports.py connect           a GitHub token on stdin (one line); checked, then kept in the keyring
  reports.py disconnect        forget it
  reports.py send TITLE [PICTURE]   the report's text on stdin -> {"ok", "number"} or {"ok": false, "why"}
  reports.py list              your reports, newest first: {"ok", "items": [{number, title, when, state, version}]}
                               state: sent, fixing (a fix is being tested), fixed or closed
  reports.py opened            one was opened in Chrome instead: look for it
  reports.py check             (every 15 min, asks at most once an hour) a pop-up when one gets fixed

Reports are public GitHub issues. facet-report has already taken the personal
details out of the text before it gets here. The token is one Greg makes himself
that can only read and write issues in this one repository: it can't change
Vertex, publish anything or see anything else, so all-powerful kinds (ghp_, gho_)
are turned away. It's kept in the system keyring, only read when a report is
sent, only ever goes to api.github.com, and is never printed or logged.
Looking up reports needs no token at all.
"""
import base64
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime

OWNER, REPO = "seymour6000-beep", "facet-os"
LABEL = "auto-report"
TOKEN_RE = re.compile(r"^github_pat_[A-Za-z0-9_]{20,250}$")
ATTRS = ["service", "vertex-reports", "account", "github"]
MAX_BODY = 60000            # GitHub allows 65536 characters
MAX_PICTURE = 45000         # bytes; written as text it has to fit one comment
FIXED_RE = re.compile(r"\bfixed in\b[^.\n]{0,40}?\b(\d+\.\d+\.\d+)\b", re.I)


def api_base():
    b = os.environ.get("FACET_GITHUB_API", "")          # tests: a server on this PC
    return b if re.fullmatch(r"http://127\.0\.0\.1:\d+", b) else "https://api.github.com"


def out(o):
    print(json.dumps(o))
    return 0


def state_dir():
    d = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "facet")
    os.makedirs(d, exist_ok=True)
    return d


def marker():
    return os.path.join(state_dir(), "reports-connected")


def load_cache():
    try:
        with open(os.path.join(state_dir(), "reports.json"), encoding="utf-8") as f:
            c = json.load(f)
        if isinstance(c, dict) and isinstance(c.get("items"), list):
            c["items"] = [i for i in c["items"] if isinstance(i, dict) and isinstance(i.get("number"), int)]
            return c
    except (OSError, ValueError):
        pass
    return {"items": [], "checked": 0, "seeded": False}


def save_cache(c):
    p = os.path.join(state_dir(), "reports.json")
    with open(p + ".tmp", "w", encoding="utf-8") as f:
        json.dump(c, f)
    os.replace(p + ".tmp", p)


# ---------------------------------------------------------------- keyring
def token_save(tok):
    try:
        return subprocess.run(["secret-tool", "store", "--label", "Vertex bug reports"] + ATTRS,
                              input=tok, text=True, capture_output=True, timeout=60).returncode == 0
    except (OSError, subprocess.SubprocessError):
        return False


def token_load():
    try:
        p = subprocess.run(["secret-tool", "lookup"] + ATTRS, capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.SubprocessError):
        return ""
    t = p.stdout.strip()
    return t if p.returncode == 0 and TOKEN_RE.match(t) else ""


def token_clear():
    try:
        subprocess.run(["secret-tool", "clear"] + ATTRS, capture_output=True, timeout=60)
    except (OSError, subprocess.SubprocessError):
        pass
    try:
        os.unlink(marker())
    except OSError:
        pass


# ---------------------------------------------------------------- GitHub
class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *a, **k):        # the token never follows a redirect anywhere
        return None


def call(method, path, data=None, token=""):
    """(status, answer); status 0 when GitHub can't be reached."""
    req = urllib.request.Request(api_base() + "/repos/%s/%s/%s" % (OWNER, REPO, path), method=method,
                                 data=None if data is None else json.dumps(data).encode())
    req.add_header("Accept", "application/vnd.github+json")
    req.add_header("User-Agent", "Vertex-OS")
    if data is not None:
        req.add_header("Content-Type", "application/json")
    if token:
        req.add_header("Authorization", "Bearer " + token)
    try:
        with urllib.request.build_opener(NoRedirect).open(req, timeout=15) as r:
            return r.status, json.loads(r.read(8_000_000) or b"null")
    except urllib.error.HTTPError as e:
        # "too many for now" also comes as 403: that's no reason to forget the token
        h = e.headers or {}
        busy = e.code == 403 and (h.get("Retry-After") or h.get("X-RateLimit-Remaining") == "0")
        return (429 if busy else e.code), None
    except (OSError, ValueError):
        return 0, None


def cmd_connect():
    tok = sys.stdin.readline(1000).strip()
    if re.match(r"^gh[a-z]_", tok):
        return out({"ok": False, "message": "That kind of token can do far too much. Use the page the button opens."})
    if not TOKEN_RE.match(tok):
        return out({"ok": False, "message": "That doesn't look like the token. It starts with github_pat_."})
    # an empty report is refused either way: 422 = allowed to write them, 403/404 = not
    code, _ = call("POST", "issues", {}, tok)
    if code == 0:
        return out({"ok": False, "message": "Couldn't reach GitHub. Are you online?"})
    if code == 401:
        return out({"ok": False, "message": "GitHub doesn't know that token. Copy it again."})
    if code != 422:
        return out({"ok": False, "message": "That token can't send reports. Check step 2: choose facet-os."})
    if not token_save(tok):
        return out({"ok": False, "message": "The keyring is locked or isn't available, so it wasn't saved."})
    open(marker(), "w").close()
    return out({"ok": True})


def picture_comment(path):
    """The screen picture as text (GitHub has no way to send a file with this token)."""
    try:
        with open(path, "rb") as f:
            raw = f.read(MAX_PICTURE + 1)
    except OSError:
        return None
    if not raw.startswith(b"\xff\xd8\xff") or len(raw) > MAX_PICTURE:
        return None
    return ("<details><summary>Picture of the screen (JPEG, base64)</summary>\n\n```\n"
            + base64.b64encode(raw).decode() + "\n```\n</details>")


def cmd_send(title, picture=""):
    body = sys.stdin.read(400000)
    title = re.sub(r"\s+", " ", title).strip()[:120] or "Problem report"
    if len(body) > MAX_BODY:
        body = body[:MAX_BODY] + "\n…(log trimmed to fit)\n```\n"
    if not os.path.exists(marker()):
        return out({"ok": False, "why": "not-connected"})
    tok = token_load()
    if not tok:
        return out({"ok": False, "why": "keyring"})
    code, r = call("POST", "issues", {"title": title, "body": body, "labels": [LABEL]}, tok)
    if code == 0:
        return out({"ok": False, "why": "offline"})
    if code in (401, 403, 404):
        token_clear()               # expired or taken back
        return out({"ok": False, "why": "expired"})
    if code != 201 or not isinstance(r, dict) or not isinstance(r.get("number"), int):
        return out({"ok": False, "why": "refused"})
    n, pic = r["number"], None
    if picture:
        text = picture_comment(picture)
        pic = bool(text) and call("POST", "issues/%d/comments" % n, {"body": text}, tok)[0] == 201
    c = load_cache()
    c["items"] = [{"number": n, "title": title, "when": int(time.time()), "state": "sent", "version": ""}] + \
                 [i for i in c["items"] if i["number"] != n]
    save_cache(c)
    return out({"ok": True, "number": n, "picture": pic})


def epoch(s):
    try:
        return int(datetime.fromisoformat(str(s).replace("Z", "+00:00")).timestamp())
    except ValueError:
        return 0


def refresh():
    """Bring the list up to date; None when GitHub can't be reached (the old list stays)."""
    # (not by label: reports sent from the web page don't have it. Pull requests come along
    # in the same list and are left out below.)
    code, issues = call("GET", "issues?state=all&creator=%s&per_page=100" % OWNER)
    if code != 200 or not isinstance(issues, list):
        return None
    c = load_cache()
    old = {i["number"]: i for i in c["items"]}
    # one still waiting that has dropped out of the newest hundred: ask for it by itself
    full = len(issues) >= 100
    listed = {i.get("number") for i in issues if isinstance(i, dict)}
    first = min([n for n in listed if isinstance(n, int)] or [0])
    gone, unsure = set(), set()
    for n in [n for n, i in old.items() if n not in listed and i.get("state") in ("sent", "fixing")][:8]:
        code, one = call("GET", "issues/%d" % n)
        if code == 200 and isinstance(one, dict) and one.get("number") == n:
            issues.append(one)
        elif code in (404, 410):
            gone.add(n)
        else:
            unsure.add(n)
    fixing = set()
    if any(isinstance(i, dict) and i.get("state") == "open" for i in issues):
        _, pulls = call("GET", "pulls?state=open&per_page=50")
        for p in pulls if isinstance(pulls, list) else []:
            text = "%s\n%s" % (p.get("title"), p.get("body"))
            fixing |= {int(n) for n in re.findall(r"(?i)\bfix(?:es|ed)?\s+#(\d{1,7})\b", text)}
    items, asked = [], 0
    for i in issues:
        if not isinstance(i, dict) or "pull_request" in i or not isinstance(i.get("number"), int):
            continue
        n = i["number"]
        was = old.get(n) or {}
        state, version = "sent", was.get("version") or ""
        if i.get("state") == "closed":
            state = "fixed" if i.get("state_reason") in (None, "completed") else "closed"
            # (the "Fixed in" note may come a while after it's closed)
            fresh = time.time() - epoch(i.get("closed_at")) < 2 * 86400
            if state == "fixed" and not version and (was.get("state") != "fixed" or fresh) \
                    and asked < 12 and len(items) < 40:
                asked += 1
                _, comments = call("GET", "issues/%d/comments?per_page=50" % n)
                for m in comments if isinstance(comments, list) else []:
                    if isinstance(m, dict) and (m.get("user") or {}).get("login") == OWNER:
                        hit = FIXED_RE.search(str(m.get("body") or ""))
                        version = hit.group(1) if hit else version
        elif n in fixing:
            state = "fixing"
        items.append({"number": n, "title": re.sub(r"\s+", " ", str(i.get("title") or "")).strip()[:160] or "Problem report",
                      "when": epoch(i.get("created_at")), "state": state, "version": version})
    # one that was sent a moment ago may not be in GitHub's list yet
    have = {i["number"] for i in items}
    items = [i for i in c["items"] if i["number"] not in have and time.time() - i.get("when", 0) < 600] + items
    # older than GitHub's newest hundred: as we last saw them
    have = {i["number"] for i in items} | gone
    items += [i for i in c["items"] if i["number"] not in have
              and (i["number"] in unsure or full and i["number"] < first)]
    items = sorted(items, key=lambda i: -i["number"])[:40]
    c.update(items=items, checked=int(time.time()))
    return c, old


def cmd_list():
    r = refresh()
    if r is None:
        return out({"ok": False, "items": load_cache()["items"]})
    c, old = r
    # one fixed since the last look is still announced by "check"
    c["news"] = sorted(set(c.get("news") or []) | news(c, old))
    c["seeded"] = True
    save_cache(c)
    return out({"ok": True, "items": c["items"]})


def news(c, old):
    if not c.get("seeded"):
        return set()                # the first look: what was fixed long ago isn't news
    return {i["number"] for i in c["items"] if i["state"] == "fixed"
            and i["number"] in old and old[i["number"]].get("state") != "fixed"}


def cmd_check():
    c = load_cache()
    waiting = any(i.get("state") in ("sent", "fixing") for i in c["items"])
    # Nothing known to be waiting: still look now and then, as one may have been sent
    # from the web page. Hourly for two days after "opened".
    now = time.time()
    often = waiting or not c.get("seeded") or now - (c.get("opened") or 0) < 2 * 86400
    if now - (c.get("checked") or 0) >= (3300 if often else 6 * 3600):
        r = refresh()
        if r is not None:
            c, old = r
            c["news"] = sorted(set(c.get("news") or []) | news(c, old))
            c["seeded"] = True
    todo = set(c.get("news") or [])
    if todo or c != load_cache():
        c["news"] = []
        save_cache(c)
    for i in c["items"]:
        if i["number"] in todo and i.get("state") == "fixed":
            v = "Fixed in Vertex OS %s. " % i["version"] if i.get("version") else ""
            try:
                subprocess.run(["notify-send", "-a", "Vertex OS", "-i", "dialog-ok", "--", "Fixed: " + i["title"],
                                v + "Your PC gets it by itself."], capture_output=True, timeout=15)
            except (OSError, subprocess.SubprocessError):
                pass
    return 0


def main(argv):
    cmd, args = (argv[0] if argv else ""), argv[1:]
    if cmd == "status":
        return out({"connected": os.path.exists(marker())})
    if cmd == "connect":
        return cmd_connect()
    if cmd == "disconnect":
        token_clear()
        return out({"ok": True})
    if cmd == "send" and args:
        return cmd_send(args[0], args[1] if len(args) > 1 else "")
    if cmd == "list":
        return cmd_list()
    if cmd == "opened":
        c = load_cache()
        c["opened"] = int(time.time())
        save_cache(c)
        return out({"ok": True})
    if cmd == "check":
        return cmd_check()
    print(__doc__.strip(), file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
