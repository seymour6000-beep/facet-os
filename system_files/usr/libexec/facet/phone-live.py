#!/usr/bin/python3
"""What's on your phone while its window is open (Alloy 2.10): phone-live.py ID

Talks to KDE Connect on the session bus and prints one JSON object a line:
  {"t":"signal", "net", "bars"}                      "5G" and 0-4 (-1: not known)
  {"t":"chats", "ready", "list":[{id, name, text, time, mine, unread, group}]}      newest first
  {"t":"talk", "id", "name", "more", "list":[{id, text, mine, time, who, pics, state}]}      oldest first
  {"t":"notes", "list":[{id, app, title, text, icon, answer, close}]}
  {"t":"song", "title", "artist", "app", "playing", "art"}
  {"t":"photos", "state":"looking|ok|none|off", "list":[file, ...]}                 copies kept on this PC
  {"t":"said", "id", "ok", "why"}
and takes one a line on its input:
  {"c":"talk","id"}  {"c":"older","id"}  {"c":"say","id","text"}  {"c":"answer","id","text"}
  {"c":"clear","id"}  {"c":"song","do":"PlayPause|Next|Previous"}  {"c":"photos"}
It ends when its input closes (the window shut). Your messages are only shown, never kept on
this PC; the newest photos are copied to ~/.cache/facet/phone so they come up at once.
"""
import json
import os
import re
import shutil
import sys
import threading
import time

BUS = "org.kde.kdeconnect"
DEV = BUS + ".device"
ID_RE = re.compile(r"^[A-Za-z0-9_{}-]{4,80}$")
INBOX, SENT, DRAFT, OUTBOX, FAILED, QUEUED = 1, 2, 3, 4, 5, 6
PHOTOS = 8
PICTURE = (".jpg", ".jpeg", ".png", ".webp")
PAGE = 40
SONG_DO = ("PlayPause", "Next", "Previous")


# ── people ──
def number_key(address):
    """The part of a phone number that's the same however it's written ("+1 (902) 555-0142" and "9025550142")."""
    a = (address or "").strip()
    if "@" in a:
        return a.lower()
    d = re.sub(r"\D", "", a)
    return d[-10:] if len(d) >= 7 else d or a.lower()


def _quoted(text):
    out = bytearray()
    i = 0
    raw = text.encode("utf-8", "replace")
    while i < len(raw):
        if raw[i] == 0x3D and re.fullmatch(rb"[0-9A-Fa-f]{2}", raw[i + 1:i + 3]):
            out.append(int(raw[i + 1:i + 3], 16))
            i += 3
        else:
            out.append(raw[i])
            i += 1
    return out.decode("utf-8", "replace")


def read_card(text):
    """(name, [numbers]) from one contact card."""
    text = re.sub(r"\r?\n[ \t]", "", text)                      # a folded line
    text = re.sub(r"=\r?\n(?=[^\n]*)", "", text) if "QUOTED-PRINTABLE" in text.upper() else text
    name, numbers = "", []
    for line in text.splitlines():
        head, sep, value = line.partition(":")
        if not sep:
            continue
        key = head.split(";")[0].split(".")[-1].upper()
        if "QUOTED-PRINTABLE" in head.upper():
            value = _quoted(value)
        value = re.sub(r"\\([,;\\])", r"\1", value).strip()
        if key == "FN" and value:
            name = value
        elif key in ("TEL", "EMAIL") and value:
            numbers.append(value[4:] if value.lower().startswith("tel:") else value)
    return name, numbers


def contacts(pid, base=None):
    d = os.path.join(base or os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"), "kpeoplevcard", "kdeconnect-" + pid)
    names = {}
    try:
        files = [e.path for e in os.scandir(d) if e.name.lower().endswith((".vcf", ".vcard"))]
    except OSError:
        return names
    for f in files[:5000]:
        try:
            with open(f, encoding="utf-8", errors="replace") as h:
                name, numbers = read_card(h.read(400000))
        except OSError:
            continue
        for n in numbers:
            if name:
                names[number_key(n)] = name
    return names


# ── messages ──
def message(m):
    """KDE Connect's (event, body, addresses, date, type, read, thread, id, sim, attachments)."""
    try:
        return {"body": str(m[1]), "who": [str(a[0]) for a in m[2]], "date": int(m[3]), "type": int(m[4]), "read": int(m[5]),
                "thread": str(int(m[6])), "id": int(m[7]), "pics": len(m[9]) if len(m) > 9 else 0}
    except (TypeError, ValueError, IndexError):
        return None


class Talks:
    """Every message seen so far, by conversation."""

    def __init__(self):
        self.threads = {}
        self.names = {}

    def add(self, m):
        if not m or m["type"] == DRAFT:
            return False
        t = self.threads.setdefault(m["thread"], {})
        same = t.get(m["id"])
        t[m["id"]] = m
        return same != m

    def name(self, address):
        return self.names.get(number_key(address)) or address or "Unknown"

    def title(self, m):
        who = [self.name(a) for a in m["who"]]
        if len(who) > 1:
            first = [w.split(" ")[0] if not w[:1].isdigit() and w[:1] != "+" else w for w in who]
            return ", ".join(first[:3]) + (" and %d more" % (len(first) - 3) if len(first) > 3 else "")
        return who[0] if who else "Unknown"

    def order(self, thread):
        return sorted(self.threads.get(thread, {}).values(), key=lambda m: (m["date"], m["id"]))

    def chats(self, top=40):
        out = []
        for t in self.threads:
            all_ = self.order(t)
            if not all_:
                continue
            m = all_[-1]
            text = " ".join(m["body"].split())[:160] or ("Picture" if m["pics"] else "")
            out.append({"id": t, "name": self.title(m), "text": text, "time": m["date"], "mine": m["type"] != INBOX,
                        "unread": m["type"] == INBOX and m["read"] == 0, "group": len(m["who"]) > 1})
        out.sort(key=lambda c: -c["time"])
        return out[:top]

    def talk(self, thread, top):
        out = []
        for m in self.order(thread)[-top:]:
            mine = m["type"] != INBOX
            state = "failed" if m["type"] == FAILED else "sending" if m["type"] in (OUTBOX, QUEUED) else ""
            who = self.name(m["who"][0]) if not mine and len(m["who"]) > 1 else ""
            out.append({"id": m["id"], "text": m["body"][:4000], "mine": mine, "time": m["date"], "who": who, "pics": m["pics"], "state": state})
        return out


# ── photos ──
def newest(folders, want=PHOTOS):
    """The newest pictures in these folders. Asking a phone the age of each of its photos takes
    minutes, so go by the date cameras put in the name; only a few are asked."""
    dated, other = [], []
    for d in folders:
        try:
            with os.scandir(d) as it:
                for e in it:
                    if e.name.startswith(".") or not e.name.lower().endswith(PICTURE):
                        continue
                    m = re.search(r"(20\d{2})[-_]?(\d{2})[-_]?(\d{2})[-_. at]*(\d{2})?[-_.:]?(\d{2})?[-_.:]?(\d{2})?", e.name)
                    (dated if m else other).append(("".join(x or "00" for x in m.groups()) if m else "", e.path))
        except OSError:
            continue
    dated.sort(reverse=True)
    pick = [p for _, p in dated[:want * 2]] + [p for _, p in other[-60:]]

    def age(p):
        try:
            return os.stat(p).st_mtime
        except OSError:
            return 0
    return sorted(pick, key=age, reverse=True)[:want]


def photo_folders(mount, listed):
    """Where a phone keeps pictures you took: its camera folders and screenshots."""
    tops = [mount] + [d for d in listed if d.startswith(mount)]
    out = []
    for t in tops:
        for sub in ("", "DCIM", "DCIM/Camera", "DCIM/100ANDRO", "DCIM/Screenshots", "Pictures/Screenshots", "Camera"):
            d = os.path.normpath(os.path.join(t, sub))
            if d != os.path.normpath(mount) and (sub or re.search(r"camera|dcim|screenshot", d, re.I)) and d not in out and os.path.isdir(d):
                out.append(d)
    return out


def keep_copies(files, folder, tell, stop=lambda: False):
    """Copy them here one by one, telling after each; what's no longer among them goes."""
    os.makedirs(folder, mode=0o700, exist_ok=True)
    have = []
    for f in files:
        if stop():
            return have
        try:
            st = os.stat(f)
            if st.st_size > 60_000_000:
                continue
            to = os.path.join(folder, "%d-%s" % (int(st.st_mtime), re.sub(r"[^\w.-]", "_", os.path.basename(f))[-90:]))
            if not (os.path.isfile(to) and os.path.getsize(to) == st.st_size):
                shutil.copyfile(f, to + ".part")
                os.replace(to + ".part", to)
            have.append(to)
            tell(list(have))
        except OSError:
            continue
    for e in os.scandir(folder):
        if e.is_file() and e.path not in have:
            try:
                os.unlink(e.path)
            except OSError:
                pass
    return have


class Live:
    def __init__(self, pid):
        import dbus
        import dbus.mainloop.glib
        from gi.repository import GLib
        dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
        self.dbus, self.glib = dbus, GLib
        self.bus = dbus.SessionBus()
        self.loop = GLib.MainLoop()
        self.pid = pid
        self.path = "/modules/kdeconnect/devices/" + pid
        self.talks = Talks()
        self.open = None                       # the conversation on show
        self.top = PAGE
        self.said = {}                         # what you sent, till the phone shows it: conversation -> [(text, when)]
        self.wait = {}
        self.ready = False
        self.photos_busy = False
        self.cache = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "facet", "phone", pid)

    # ── the bus ──
    def call(self, sub, iface, method, *args, reply=None, fail=None, timeout=25):
        try:
            o = self.bus.get_object(BUS, self.path + sub, introspect=False)
            o.get_dbus_method(method, iface)(*args, reply_handler=reply or (lambda *a: None), error_handler=fail or (lambda e: None), timeout=timeout)
        except self.dbus.DBusException as e:
            if fail:
                fail(e)

    def props(self, sub, iface, done, fail=None):
        self.call(sub, "org.freedesktop.DBus.Properties", "GetAll", iface, reply=done, fail=fail, timeout=6)

    def tell(self, what):
        try:
            sys.stdout.write(json.dumps(what) + "\n")
            sys.stdout.flush()
        except (BrokenPipeError, ValueError):
            os._exit(0)

    def soon(self, key, fn, ms=150):
        """Many changes at once: say it one time, when they're done."""
        if key in self.wait:
            return

        def go():
            self.wait.pop(key, None)
            fn()
            return False
        self.wait[key] = self.glib.timeout_add(ms, go)

    def listen(self, sub, iface, signal, fn):
        self.bus.add_signal_receiver(fn, signal_name=signal, dbus_interface=iface, path=self.path + sub)

    def start(self):
        d = self.dbus
        conv, note, song, net = DEV + ".conversations", DEV + ".notifications", DEV + ".mprisremote", DEV + ".connectivity_report"
        for s in ("conversationCreated", "conversationUpdated"):
            self.listen("", conv, s, self.got)
        self.listen("", conv, "conversationLoaded", self.loaded)
        for s in ("notificationPosted", "notificationRemoved", "notificationUpdated", "allNotificationsRemoved"):
            self.listen("/notifications", note, s, lambda *a: self.soon("notes", self.notes, 250))
        self.listen("/mprisremote", song, "propertiesChanged", lambda *a: self.soon("song", self.song))
        self.listen("/connectivity_report", net, "refreshed", lambda *a: self.soon("signal", self.signal))
        self.listen("/contacts", DEV + ".contacts", "localCacheSynchronized", lambda *a: self.soon("names", self.people, 400))
        self.people()
        self.call("/contacts", DEV + ".contacts", "synchronizeRemoteWithLocal")
        self.call("", conv, "activeConversations", reply=self.first)
        self.call("", conv, "requestAllConversationThreads")
        self.call("/mprisremote", song, "requestPlayerList")
        self.signal()
        self.notes()
        self.song()
        self.shown_photos()
        self.photos()
        self.glib.timeout_add(9000, self.settle)
        self.glib.timeout_add(4000, self.unsure)
        self.glib.io_add_watch(sys.stdin.fileno(), self.glib.IO_IN | self.glib.IO_HUP | self.glib.IO_ERR, self.asked)
        self.loop.run()

    # ── messages ──
    def people(self):
        self.talks.names = contacts(self.pid)
        self.chats()
        self.talk()

    def first(self, all_):
        for m in all_:
            self.talks.add(message(m))
        if len(all_):
            self.ready = True
        self.chats()

    def got(self, m, *_):
        m = message(m)
        if self.talks.add(m):
            if m["type"] != INBOX:
                mine = self.said.get(m["thread"], [])
                hit = next((s for s in mine if s[0].strip() == m["body"].strip()), None)
                if hit:
                    mine.remove(hit)
            self.ready = True
            self.soon("chats", self.chats)
        if m and m["thread"] == self.open:
            self.soon("talk", self.talk)

    def loaded(self, thread, count, *_):
        if str(int(thread)) == self.open:
            self.soon("talk", self.talk)

    def settle(self):                          # nothing came: the phone doesn't let KDE Connect read them
        self.ready = True
        self.chats()
        return False

    def chats(self):
        self.tell({"t": "chats", "ready": self.ready, "list": self.talks.chats()})

    def talk(self):
        if self.open is None:
            return
        l = self.talks.talk(self.open, self.top)
        for i, (text, when) in enumerate(self.said.get(self.open, [])):
            l.append({"id": -1 - i, "text": text, "mine": True, "time": int(when * 1000), "who": "", "pics": 0, "state": "sending" if time.time() - when < 25 else "unsure"})
        all_ = self.talks.order(self.open)
        self.tell({"t": "talk", "id": self.open, "name": self.talks.title(all_[-1]) if all_ else "", "more": len(all_) >= self.top, "list": l})

    def unsure(self):
        if self.open is not None and self.said.get(self.open):
            self.talk()
        return True

    def ask(self, n):
        self.call("", DEV + ".conversations", "requestConversation", self.dbus.Int64(int(self.open)), self.dbus.Int32(0), self.dbus.Int32(n))

    def say(self, thread, text):
        d = self.dbus

        def ok(*_):
            self.said.setdefault(thread, []).append((text, time.time()))
            self.tell({"t": "said", "id": thread, "ok": True, "why": ""})
            self.talk()

        def bad(e):
            self.tell({"t": "said", "id": thread, "ok": False, "why": "Your phone didn't take it."})
        self.call("", DEV + ".conversations", "replyToConversation", d.Int64(int(thread)), d.String(text), d.Array([], signature="v"), reply=ok, fail=bad)

    # ── everything else ──
    def signal(self):
        self.props("/connectivity_report", DEV + ".connectivity_report", lambda p: self.tell({
            "t": "signal", "net": str(p.get("cellularNetworkType", "")).replace("Unknown", ""), "bars": max(-1, min(4, int(p.get("cellularNetworkStrength", -1))))}))

    def notes(self):
        def ids(l):
            l = [str(i) for i in l][:40]
            left, got = [len(l)], {}
            if not l:
                self.tell({"t": "notes", "list": []})

            def done(i, p=None):
                if p is not None:
                    got[i] = {"id": i, "app": str(p.get("appName", ""))[:60], "title": str(p.get("title", ""))[:200], "text": str(p.get("text", ""))[:600],
                              "icon": str(p.get("iconPath", "")) if p.get("hasIcon") else "", "answer": str(p.get("replyId", "")) != "", "close": bool(p.get("dismissable"))}
                left[0] -= 1
                if left[0] == 0:
                    self.tell({"t": "notes", "list": [got[i] for i in reversed(l) if i in got and (got[i]["title"] or got[i]["text"])]})
            for i in l:
                if not re.fullmatch(r"\w{1,40}", i):
                    done(i)
                    continue
                self.props("/notifications/" + i, DEV + ".notifications.notification", lambda p, i=i: done(i, p), lambda e, i=i: done(i))
        self.call("/notifications", DEV + ".notifications", "activeNotifications", reply=ids, fail=lambda e: self.tell({"t": "notes", "list": []}))

    def song(self):
        def got(p):
            player, players = str(p.get("player", "")), [str(x) for x in p.get("playerList", [])]
            if player == "" and players:
                self.call("/mprisremote", "org.freedesktop.DBus.Properties", "Set", DEV + ".mprisremote", "player", self.dbus.String(players[0]))
                self.soon("song", self.song, 700)
            art = str(p.get("localAlbumArtUrl", ""))
            self.tell({"t": "song", "title": str(p.get("title", ""))[:200], "artist": str(p.get("artist", ""))[:200], "app": player[:60],
                       "playing": bool(p.get("isPlaying")), "art": art if art.startswith("file://") else ""})
        self.props("/mprisremote", DEV + ".mprisremote", got)

    def shown_photos(self):
        """The ones copied here last time, while the phone is asked for newer ones."""
        try:
            have = sorted((e.path for e in os.scandir(self.cache) if e.name.lower().endswith(PICTURE)), key=lambda p: os.path.basename(p), reverse=True)
        except OSError:
            have = []
        self.tell({"t": "photos", "state": "looking", "list": have[:PHOTOS]})

    def photos(self):
        if self.photos_busy:
            return
        self.photos_busy = True

        def off(*_):
            self.photos_busy = False
            self.tell({"t": "photos", "state": "off", "list": []})

        def up(ok):
            if not ok:
                off()
                return
            self.call("/sftp", DEV + ".sftp", "getDirectories", fail=off, reply=lambda dirs: self.call(
                "/sftp", DEV + ".sftp", "mountPoint", fail=off, reply=lambda at: threading.Thread(target=work, args=(str(at), [str(k) for k in dirs]), daemon=True).start()))

        def work(at, dirs):
            def say(state, l):
                self.glib.idle_add(lambda: self.tell({"t": "photos", "state": state, "list": l}) and False)
            try:
                files = newest(photo_folders(at, dirs))
                l = keep_copies(files, self.cache, lambda l: len(l) in (1, 4) and say("looking", l))
                say("ok" if l else "none", l)
            except Exception:                  # the phone went away half way
                say("off", [])
            self.photos_busy = False
        self.call("/sftp", DEV + ".sftp", "mountAndWait", reply=up, fail=off, timeout=40)

    # ── what the window asks ──
    def asked(self, fd, why):
        if why & (self.glib.IO_HUP | self.glib.IO_ERR) and not why & self.glib.IO_IN:
            os._exit(0)
        data = os.read(fd, 65536)
        if not data:
            os._exit(0)                        # (at once: a phone that left can hold a copy for a minute)
        self.buf = getattr(self, "buf", b"") + data
        while b"\n" in self.buf:
            line, self.buf = self.buf.split(b"\n", 1)
            try:
                self.do(json.loads(line))
            except (ValueError, TypeError, KeyError, AttributeError):
                pass
        return True

    def do(self, a):
        c, i = a.get("c"), str(a.get("id", ""))
        text = str(a.get("text", "")).strip()[:4000]
        if c in ("talk", "older", "say") and i != "" and not re.fullmatch(r"-?\d{1,19}", i):
            return
        if c == "talk":
            self.open, self.top = (i or None), PAGE
            if self.open is not None:
                self.talk()
                self.ask(PAGE)
        elif c == "older" and i == self.open and self.top < 600:
            self.top += PAGE
            self.ask(self.top)
        elif c == "say" and text and i:
            self.say(i, text)
        elif c in ("answer", "clear") and re.fullmatch(r"\w{1,40}", i):
            sub, iface = "/notifications/" + i, DEV + ".notifications.notification"
            if c == "clear":
                self.call(sub, iface, "dismiss")
            elif text:
                self.call(sub, iface, "sendReply", self.dbus.String(text), reply=lambda *_: self.tell({"t": "said", "id": i, "ok": True, "why": ""}),
                          fail=lambda e: self.tell({"t": "said", "id": i, "ok": False, "why": "Your phone didn't take it."}))
        elif c == "song" and a.get("do") in SONG_DO:
            self.call("/mprisremote", DEV + ".mprisremote", "sendAction", self.dbus.String(a["do"]))
        elif c == "photos":
            self.photos()


def main(argv):
    if len(argv) != 2 or not ID_RE.match(argv[1]):
        print(__doc__.strip(), file=sys.stderr)
        return 2
    try:
        Live(argv[1]).start()
    except KeyboardInterrupt:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
