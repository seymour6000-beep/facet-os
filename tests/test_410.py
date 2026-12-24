"""Vertex 4.1: Big screen, the quick report and Your reports."""
import base64
import http.server
import importlib.machinery
import importlib.util
import json
import os
import subprocess
import tempfile
import threading
import time
import unittest

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
USR = os.path.join(ROOT, "system_files", "usr")
LIB = os.path.join(USR, "libexec", "facet")
BIN = os.path.join(USR, "bin")
QS = os.path.join(USR, "share", "vertex", "quickshell", "facet")
TOKEN = "github_pat_" + "A1b2C3d4E5" * 4


def load(path, name):
    spec = importlib.util.spec_from_loader(name, importlib.machinery.SourceFileLoader(name, path))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def read(*p):
    with open(os.path.join(*p), encoding="utf-8") as f:
        return f.read()


class GitHub(http.server.BaseHTTPRequestHandler):
    """Just enough of api.github.com."""
    def log_message(self, *a):
        pass

    def answer(self, code, obj=None, headers=()):
        self.send_response(code)
        for k, v in headers:
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(json.dumps(obj).encode())

    def do_GET(self):
        s = self.server
        s.seen.append(("GET", self.path, self.headers.get("Authorization")))
        p = self.path.split("/repos/seymour6000-beep/facet-os/")[1]
        if p.startswith("issues?"):
            return self.answer(200, s.issues)
        if p.startswith("pulls?"):
            return self.answer(200, s.pulls)
        n = int(p.split("/")[1])
        if not p.split("?")[0].endswith("/comments"):
            one = s.single.get(n)
            return self.answer(one if isinstance(one, int) else 200 if one else 404, one)
        self.answer(200, s.comments.get(n, []))

    def do_POST(self):
        s = self.server
        data = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        auth = self.headers.get("Authorization")
        s.seen.append(("POST", self.path, auth, data))
        if s.redirect:
            return self.answer(307, None, [("Location", s.redirect)])
        if auth != "Bearer " + TOKEN:
            return self.answer(401)
        if s.forbid:
            return self.answer(403, None, [("Retry-After", "60")] if s.forbid == "busy" else [])
        if self.path.endswith("/comments"):
            return self.answer(201, {})
        if not data.get("title"):
            return self.answer(422)
        self.answer(201, {"number": 72})


class Case(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        t = self.t = self.tmp.name
        self.bin = t + "/bin"
        os.makedirs(self.bin)
        os.symlink(os.path.join(ROOT, "tests", "fake", "secret-tool"), self.bin + "/secret-tool")
        self.gh = http.server.ThreadingHTTPServer(("127.0.0.1", 0), GitHub)
        for k, v in dict(seen=[], issues=[], pulls=[], comments={}, single={}, redirect="", forbid=False).items():
            setattr(self.gh, k, v)
        threading.Thread(target=self.gh.serve_forever, daemon=True).start()
        self.addCleanup(self.gh.server_close)
        self.addCleanup(self.gh.shutdown)
        self.env = dict(os.environ, PATH=self.bin + ":" + os.environ["PATH"], HOME=t, XDG_STATE_HOME=t + "/state", XDG_RUNTIME_DIR=t + "/run",
                        FAKE_KEYRING=t + "/keys.json", FACET_GITHUB_API="http://127.0.0.1:%d" % self.gh.server_port)
        os.makedirs(t + "/run")
        self.log = t + "/log"
        self.mk("notify-send", 'printf "%s|" "$@" >> "' + self.log + '"; echo >> "' + self.log + '"')

    def mk(self, name, body):
        with open(os.path.join(self.bin, name), "w") as f:
            f.write("#!/bin/sh\n" + body + "\n")
        os.chmod(os.path.join(self.bin, name), 0o755)

    def logged(self):
        return read(self.log) if os.path.exists(self.log) else ""

    def reports(self, *args, stdin="", **env):
        r = subprocess.run(["python3", "-I", LIB + "/reports.py"] + list(args), input=stdin, capture_output=True, text=True,
                           env=dict(self.env, **env), timeout=60)
        self.assertNotIn(TOKEN, r.stdout + r.stderr)
        return json.loads(r.stdout) if r.stdout.strip() else {}

    def connect(self):
        self.assertEqual(self.reports("connect", stdin=TOKEN + "\n"), {"ok": True})


class Token(Case):
    def test_connect_checks_the_token_without_making_a_report(self):
        self.assertFalse(self.reports("status")["connected"])
        self.connect()
        self.assertTrue(self.reports("status")["connected"])
        self.assertEqual([s[3] for s in self.gh.seen], [{}])                # an empty one: refused, so nothing appears
        self.assertIn(TOKEN, read(self.t + "/keys.json"))
        for d, _, files in os.walk(self.t + "/state"):                     # only in the keyring
            for f in files:
                self.assertNotIn(TOKEN, read(d, f))
        self.reports("disconnect")
        self.assertFalse(self.reports("status")["connected"])

    def test_all_powerful_tokens_are_turned_away(self):
        for t in ("ghp_" + "a1B2" * 9, "gho_" + "a1B2" * 9):
            r = self.reports("connect", stdin=t + "\n")
            self.assertIn("far too much", r["message"])
        self.assertFalse(self.reports("connect", stdin="hello\n")["ok"])
        self.assertEqual(self.gh.seen, [])                                  # never even sent

    def test_wrong_repository_says_so(self):
        self.gh.forbid = True
        self.assertIn("step 2", self.reports("connect", stdin=TOKEN + "\n")["message"])
        self.assertFalse(self.reports("status")["connected"])

    def test_locked_keyring(self):
        self.assertIn("keyring", self.reports("connect", stdin=TOKEN + "\n", FAKE_KEYRING_DOWN="1")["message"])

    def test_token_never_follows_a_redirect_or_an_odd_address(self):
        other = http.server.ThreadingHTTPServer(("127.0.0.1", 0), GitHub)
        for k, v in dict(seen=[], issues=[], pulls=[], comments={}, single={}, redirect="", forbid=False).items():
            setattr(other, k, v)
        threading.Thread(target=other.serve_forever, daemon=True).start()
        self.gh.redirect = "http://127.0.0.1:%d/repos/seymour6000-beep/facet-os/issues" % other.server_port
        self.assertFalse(self.reports("connect", stdin=TOKEN + "\n")["ok"])
        self.assertEqual(other.seen, [])
        other.shutdown()
        other.server_close()
        m = load(LIB + "/reports.py", "reports410")
        old = os.environ.get("FACET_GITHUB_API")
        try:
            for bad in ("http://evil.example", "http://127.0.0.1:80@evil.example", "https://127.0.0.1:1"):
                os.environ["FACET_GITHUB_API"] = bad
                self.assertEqual(m.api_base(), "https://api.github.com")
        finally:
            os.environ.pop("FACET_GITHUB_API") if old is None else os.environ.__setitem__("FACET_GITHUB_API", old)


class Send(Case):
    def test_send_with_and_without_a_picture(self):
        self.assertEqual(self.reports("send", "Sound: none", stdin="body")["why"], "not-connected")
        self.connect()
        pic = self.t + "/s.jpg"
        open(pic, "wb").write(b"\xff\xd8\xff" + b"x" * 500)
        self.gh.seen.clear()
        self.assertEqual(self.reports("send", "Sound: none", pic, stdin="body"), {"ok": True, "number": 72, "picture": True})
        issue, comment = [s[3] for s in self.gh.seen]
        self.assertEqual((issue["title"], issue["body"], issue["labels"]), ("Sound: none", "body", ["auto-report"]))
        b64 = comment["body"].split("```")[1].strip()
        self.assertEqual(base64.b64decode(b64), open(pic, "rb").read())
        self.gh.seen.clear()
        self.reports("send", "Sound: none", stdin="body")
        self.assertEqual(len(self.gh.seen), 1)
        # something that isn't a small JPEG is never sent as one
        self.gh.seen.clear()
        self.assertFalse(self.reports("send", "x", "/etc/passwd", stdin="b")["picture"])
        self.assertEqual(len(self.gh.seen), 1)

    def test_an_expired_token_asks_to_connect_again(self):
        self.connect()
        self.gh.forbid = True
        self.assertEqual(self.reports("send", "x", stdin="b")["why"], "expired")
        self.assertFalse(self.reports("status")["connected"])

    def test_too_many_for_now_keeps_the_token(self):
        self.connect()
        self.gh.forbid = "busy"
        self.assertEqual(self.reports("send", "x", stdin="b")["why"], "refused")
        self.assertTrue(self.reports("status")["connected"])

    def test_offline_and_locked_keep_the_connection(self):
        self.connect()
        self.assertEqual(self.reports("send", "x", stdin="b", FACET_GITHUB_API="http://127.0.0.1:9")["why"], "offline")
        self.assertEqual(self.reports("send", "x", stdin="b", FAKE_KEYRING_LOCKED="1")["why"], "keyring")
        self.assertTrue(self.reports("status")["connected"])

    def facet_report(self, *args, **env):
        for n in ("rpm-ostree", "lspci", "facet-display", "plasmashell", "hostname", "journalctl", "qs"):
            self.mk(n, "exit 0" if n != "qs" else "exit 1")
        self.mk("nmcli", "echo The Winter Family Network" if env.pop("NET", "") else "echo MyHomeWifi")
        self.mk("facet-chrome", 'printf "%s\\n" "$1" > "' + self.t + '/chrome"')
        return subprocess.run(["bash", BIN + "/facet-report"] + list(args), capture_output=True, text=True, timeout=60,
                              env=dict(self.env, FACET_REDACT=LIB + "/redact.py", FACET_REPORTS_PY=LIB + "/reports.py", FACET_REPORT_REALNAME="Greg Smith", **env))

    def test_quick_send_hides_personal_details(self):
        self.connect()
        self.gh.seen.clear()
        r = self.facet_report("quick-send", "Internet", "Greg Smith can't join MyHomeWifi at 192.168.1.20\nsecond line")
        self.assertEqual(json.loads(r.stdout)["number"], 72, r.stderr)
        d = self.gh.seen[0][3]
        self.assertTrue(d["title"].startswith("Internet: "), d["title"])
        self.assertIn("second line", d["body"])
        self.assertIn("## About this PC", d["body"])
        for secret in ("Smith", "MyHomeWifi", "192.168.1.20"):
            self.assertNotIn(secret, d["title"] + d["body"])

    def test_not_connected_opens_the_page_as_before(self):
        r = self.facet_report("quick-send", "Sound", "No sound from my headset")
        self.assertEqual(json.loads(r.stdout), {"ok": True, "browser": True})
        for _ in range(50):
            if os.path.exists(self.t + "/chrome") and read(self.t + "/chrome").strip():
                break
            time.sleep(0.1)
        self.assertIn("issues/new?title=Sound%3A+No+sound", read(self.t + "/chrome"))
        self.assertEqual(self.gh.seen, [])

    def test_quick_title_is_short(self):
        self.connect()
        self.gh.seen.clear()
        self.facet_report("quick-send", "", "word " * 60)
        self.assertLessEqual(len(self.gh.seen[0][3]["title"]), 91)

    def test_a_long_network_name_is_never_cut_in_half(self):
        self.connect()
        self.gh.seen.clear()
        r = self.facet_report("quick-send", "Internet", "my laptop drops off all the time and the screen says it is The Winter Family Network again", NET="1")
        t = self.gh.seen[0][3]["title"]
        self.assertNotIn("Winter", t, r.stderr)

    def test_screen_picture_is_small_private_and_only_one(self):
        self.mk("grim", 'for a; do f="$a"; done; echo "$@" >> "' + self.log + '"; if [ "$2" = 0.4 ]; then head -c 90000 /dev/zero > "$f"; else head -c 30000 /dev/zero > "$f"; fi')
        for _ in range(2):
            self.facet_report("quick")
        d = self.t + "/run/facet/report"
        self.assertEqual(len(os.listdir(d)), 1)
        self.assertEqual(os.stat(d).st_mode & 0o777, 0o700)
        self.assertLessEqual(os.path.getsize(os.path.join(d, os.listdir(d)[0])), 45000)


def issue(n, state="open", reason=None, title="T", **k):
    return dict({"number": n, "title": title, "state": state, "state_reason": reason, "created_at": "2026-12-23T22:41:59Z"}, **k)


class List(Case):
    def test_states(self):
        self.gh.issues = [issue(72), issue(70, title="a\nb"), issue(65, "closed", "completed"), issue(60, "closed", "not_planned"), issue(66, pull_request={})]
        self.gh.pulls = [{"title": "Vertex OS 4.0.2", "body": "Fixes #70\nsee #72"}]
        me = {"login": "seymour6000-beep"}
        self.gh.comments = {65: [{"user": {"login": "someone"}, "body": "Fixed in 9.9.9"}, {"user": me, "body": "Fixed in Vertex OS 4.0.1 — your PC gets it"}]}
        r = self.reports("list")
        self.assertEqual([(i["number"], i["state"], i["version"]) for i in r["items"]],
                         [(72, "sent", ""), (70, "fixing", ""), (65, "fixed", "4.0.1"), (60, "closed", "")])
        self.assertEqual(r["items"][1]["title"], "a b")
        self.assertTrue(all(s[2] is None for s in self.gh.seen))           # looking needs no token
        n = len(self.gh.seen)
        self.reports("list")
        self.assertEqual(len(self.gh.seen) - n, 2)                          # the version is remembered

    def test_reports_without_the_label_are_found_and_old_ones_stay(self):
        self.gh.issues = [issue(65), issue(20, "closed", "completed")]
        self.reports("list")
        self.assertTrue(all("labels=" not in s[1] for s in self.gh.seen))
        self.gh.issues = [issue(n, pull_request={}) for n in range(170, 70, -1)]        # a hundred newer pull requests
        self.gh.single = {65: 503}                                                        # GitHub is having a moment
        self.assertEqual([i["number"] for i in self.reports("list")["items"]], [65, 20])
        self.gh.single = {65: issue(65)}
        self.assertEqual([i["number"] for i in self.reports("list")["items"]], [65, 20])
        self.gh.single = {65: issue(65, "closed", "completed", "Crash")}
        self.later()
        self.reports("check")                                                              # and its pop-up still comes
        self.assertIn("Fixed: Crash|", self.logged())
        self.gh.issues, self.gh.single = [issue(20, "closed", "completed")], {}            # 65 was deleted
        self.assertEqual([i["number"] for i in self.reports("list")["items"]], [20])

    def test_offline_shows_the_last_list(self):
        self.gh.issues = [issue(72)]
        self.reports("list")
        r = self.reports("list", FACET_GITHUB_API="http://127.0.0.1:9")
        self.assertEqual((r["ok"], [i["number"] for i in r["items"]]), (False, [72]))

    def later(self, ago=10 ** 9):
        p = self.t + "/state/facet/reports.json"
        c = json.loads(read(p))
        c["checked"] = max(0, int(time.time()) - ago)
        json.dump(c, open(p, "w"))

    def test_pop_up_once_when_one_is_fixed(self):
        self.gh.issues = [issue(72, title="No sound"), issue(35, "closed", "completed", "Old one")]
        self.reports("check")
        self.assertEqual(self.logged(), "")                                 # old news isn't news
        n = len(self.gh.seen)
        self.reports("check")
        self.assertEqual(len(self.gh.seen), n)                              # at most once an hour
        self.gh.issues[0] = issue(72, "closed", "completed", "No sound")
        self.gh.comments = {72: [{"user": {"login": "seymour6000-beep"}, "body": "Fixed in Vertex OS 4.1.1"}]}
        self.reports("list")                                                # seeing it in the list first doesn't lose the pop-up
        self.later()
        self.reports("check")
        self.assertIn("Fixed: No sound|Fixed in Vertex OS 4.1.1.", self.logged())
        n = len(self.gh.seen)
        self.later(4000)
        self.reports("check")
        self.assertEqual(self.logged().count("Fixed: "), 1)
        self.assertEqual(len(self.gh.seen), n)                              # nothing waiting: only every six hours

    def test_pop_up_for_one_sent_from_the_web_page(self):
        self.gh.issues = [issue(35, "closed", "completed", "Old one")]
        self.reports("check")
        self.reports("opened")                                              # Chrome opened with a new one
        self.gh.issues.insert(0, issue(73, title="From Chrome"))
        self.later(4000)
        self.reports("check")
        self.gh.issues[0] = issue(73, "closed", "completed", "From Chrome")
        self.later(4000)
        self.reports("check")
        self.assertIn("Fixed: From Chrome|", self.logged())
        self.assertNotIn("Old one", self.logged())

    def test_version_noted_after_closing_is_found(self):
        now = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
        self.gh.issues = [issue(72, "closed", "completed", closed_at=now)]
        self.assertEqual(self.reports("list")["items"][0]["version"], "")
        self.gh.comments = {72: [{"user": {"login": "seymour6000-beep"}, "body": "Fixed in Vertex OS 4.1.1"}]}
        self.assertEqual(self.reports("list")["items"][0]["version"], "4.1.1")

    def test_service_runs_it(self):
        s = read(USR, "lib/systemd/user/facet-report.service")
        self.assertIn("ExecStart=-/usr/libexec/facet/reports.py check", s)
        self.assertLess(s.index("facet-report detect"), s.index("reports.py check"))


class Gamepad(unittest.TestCase):
    def setUp(self):
        self.g = load(LIB + "/gamepad.py", "gamepad410")
        self.said = []
        self.p = self.g.Pads(self.said.append)

    def test_only_controllers(self):
        pad = {1: [304, 305, 307, 310], 3: [(0, None), (1, None), (16, None)]}
        self.assertTrue(self.g.is_pad(pad))
        self.assertFalse(self.g.is_pad({1: list(range(1, 128))}))                                # keyboard
        self.assertFalse(self.g.is_pad({1: [272, 273], 3: []}))                                   # mouse
        self.assertFalse(self.g.is_pad({1: [272, 304, 330], 3: [(0, None), (1, None)]}))          # touchpad

    def test_buttons_and_steams_second_copy(self):
        self.p.key(304, 1, 1.00, "real")
        self.p.key(304, 1, 1.03, "steam")
        self.p.key(304, 0, 1.10, "real")
        self.p.key(304, 1, 1.50, "real")
        self.p.key(311, 1, 1.60, "real")
        self.assertEqual(self.said, ["ok", "ok", "next"])

    def test_stick_moves_once_then_repeats_while_held(self):
        a = lambda v, now: self.p.axis("d", 0, v, -32768, 32767, now)
        a(9000, 0)                      # a small wobble
        a(30000, 1.0)
        a(25000, 1.05)
        self.assertEqual(self.said, ["right"])
        self.p.tick(1.2)
        self.assertEqual(self.said, ["right"])
        self.p.tick(1.45)
        self.p.tick(1.60)
        self.assertEqual(self.said, ["right"] * 3)
        a(0, 1.7)
        self.p.tick(3)
        self.assertEqual(self.said, ["right"] * 3)
        a(-32768, 4)
        self.assertEqual(self.said[-1], "left")

    def test_unplugged_while_held_stops(self):
        self.p.axis("d", 17, 1, -1, 1, 1.0)
        self.p.gone("d")
        self.p.tick(9)
        self.assertEqual(self.said, ["down"])

    def test_flat_axis_is_no_problem(self):
        self.p.axis("d", 0, 0, 0, 0, 1.0)
        self.assertEqual(self.said, [])


class Steam(unittest.TestCase):
    def test_hours_hero_and_never_played(self):
        m = load(BIN + "/facet-steam-recent", "steam410")
        with tempfile.TemporaryDirectory() as h:
            st = h + "/.local/share/Steam"
            os.makedirs(st + "/steamapps")
            os.makedirs(st + "/userdata/1/config")
            os.makedirs(st + "/appcache/librarycache/20/abc123")
            open(st + "/appcache/librarycache/20/abc123/library_hero.jpg", "w").close()
            for i, n in (("20", "House Flipper 2"), ("30", "Zebra"), ("40", "Apple"), ("1493710", "Proton Experimental")):
                open(st + "/steamapps/appmanifest_%s.acf" % i, "w").write('"AppState" { "appid" "%s" "name" "%s" }' % (i, n))
            open(st + "/userdata/1/config/localconfig.vdf", "w").write(
                '"UserLocalConfigStore" { "Software" { "Valve" { "Steam" { "apps" { "20" { "LastPlayed" "1700000000" "Playtime" "2520" } "30" { "Playtime" "x" } } } } } }')
            r = m.recent(h, 60, now=1700003600, everything=True)
            self.assertEqual([(g["name"], g["minutes"], g["when"]) for g in r],
                             [("House Flipper 2", 2520, "1 h ago"), ("Apple", 0, ""), ("Zebra", 0, "")])
            self.assertTrue(r[0]["hero"].endswith("library_hero.jpg"))
            self.assertEqual([g["name"] for g in m.recent(h, 60, now=1700003600)], ["House Flipper 2"])       # the start menu's list as before


class Screens(unittest.TestCase):
    def test_token_only_goes_through_stdin(self):
        q = read(QS, "ReportQuick.qml")
        self.assertIn('write(secret + "\\n"); secret = ""; stdinEnabled = false;', q)
        self.assertIn('command: ["/usr/libexec/facet/reports.py", "connect"]', q)
        self.assertIn("expires_in=366&issues=write", q)
        self.assertNotIn("contents=", q)

    def test_picture_is_off_until_you_turn_it_on(self):
        q = read(QS, "ReportQuick.qml")
        self.assertIn("property bool withPicture: false", q)
        self.assertIn("withPicture = false;", q)
        self.assertIn('if (withPicture && Ui.reportPicture !== "") c.push(Ui.reportPicture);', q)

    def test_big_screen(self):
        b = read(QS, "BigScreen.qml")
        self.assertIn("running: win.visible\n        command: [\"/usr/libexec/facet/gamepad.py\"]\n        stdinEnabled: true", b)
        self.assertIn("/^[0-9]+$/.test(String(g.appid))", b)
        self.assertIn('"bigscreen" "toggle"', read(USR, "share/vertex/niri/config.kdl"))
        for n in ("BigScreen", "ReportQuick", "ReportsWindow"):
            self.assertIn(n + " {}", read(QS, "shell.qml"))

    def test_every_steam_page_it_asks_for_gets_there(self):
        import re
        verbs = set(re.findall(r'"(steam://[a-z/]+/)"', read(QS, "BigScreen.qml")))
        self.assertEqual(len(verbs), 3)
        with tempfile.TemporaryDirectory() as d:
            open(d + "/steam", "w").write('#!/bin/sh\necho "[$*]"\n')
            os.chmod(d + "/steam", 0o755)
            go = lambda u: subprocess.run(["bash", BIN + "/facet-open", "steam", u], capture_output=True, text=True, env=dict(os.environ, PATH=d + ":" + os.environ["PATH"])).stdout.strip()
            for v in verbs:
                self.assertEqual(go(v + "20"), "[%s20]" % v)
                for bad in ("", "20/x", "20 -shutdown", "x"):
                    self.assertEqual(go(v + bad), "[]")
            self.assertEqual(go("steam://uninstall/20"), "[]")

    def test_connecting_leaves_chrome_usable(self):
        q = read(QS, "ReportQuick.qml")
        self.assertIn("mask: Region { item: win.aside ? card : whole }", q)
        self.assertIn("aside ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive", q)
        self.assertIn('step !== "sending" && step !== "connect") step = "write"', q)
        self.assertIn("if (!win.aside) Ui.reportQuick = false", q)

    def test_no_games_behind_the_lock(self):
        k = read(QS, "LockScreen.qml")
        self.assertLess(k.index("Ui.bigOpen = false"), k.index("lockObj.locked = true"))

    def test_desktop_menu_is_as_it_was(self):
        m = read(QS, "Menus.qml")
        desk = m[m.index('"Change background'):]
        self.assertNotIn("openBig", desk)


if __name__ == "__main__":
    unittest.main()
