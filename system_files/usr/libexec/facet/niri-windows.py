#!/usr/bin/python3
"""Vertex 3 (Niri): taskbar windows bridge.

Does on Niri what KWin's facetwindows script does on KDE, so the taskbar, the
windows service (windows.py) and facet-windows stay exactly the same:

  * follows `niri msg --json event-stream` and sends the list of open windows
    to org.facet.Windows with Update() (ids, app names and titles; 4.0) and
    your virtual desktops with Desktops();
  * long-polls Next() for taskbar requests and carries them out with
    `niri msg action ...`.

Niri window ids are numbers; the taskbar expects KWin-style ids, so a window
with Niri id 42 is shown as {00000000-0000-4000-8000-000000000042}.

Vertex 4.0: minimised windows live on their own named workspace,
"vertex-hidden" (config.kdl), so the other workspaces are free to be your
virtual desktops (the switcher on the taskbar, Super+Ctrl+Left/Right). The
taskbar list also carries each window's title (for the hover previews; the file
is private to you and never goes into problem reports), its desktop and, for
windows on the desktop you are looking at, where it is on the screen. "Show
desktop" (Super+D) minimises every window on your desktop and brings the same
ones back when pressed again. Without a "vertex-hidden" workspace (an older
config) it falls back to the 3.x way: anything off your workspace is minimised.
"""
import json
import os
import re
import subprocess
import sys
import time

HIDDEN = "99"     # 3.x fallback: Niri clamps a too-big index to its last (empty) workspace
HIDDEN_NAME = "vertex-hidden"
NIRI = os.environ.get("VERTEX_NIRI", "niri")
UUID_RE = re.compile(r"^\{00000000-0000-4000-8000-([0-9]{12})\}$")
APP_RE = re.compile(r"[^A-Za-z0-9 ._+-]")
CTRL_RE = re.compile(r"[\x00-\x1f\x7f]")
MAX_DESKTOPS = 9


def to_uuid(n):
    n = int(n)
    if n < 0 or n > 999999999999:
        raise ValueError("window id out of range")
    return "{00000000-0000-4000-8000-%012d}" % n


def from_uuid(u):
    m = UUID_RE.match(str(u))
    return int(m.group(1)) if m else None


def clean_app(s):
    return APP_RE.sub("", str(s or ""))[:128]


def clean_title(s):
    return CTRL_RE.sub("", str(s or ""))[:160]


def _num(v):
    try:
        return int(round(float(v)))
    except (TypeError, ValueError):
        return None


def focus_time(w):
    """When you last used it (Niri puts that one in front), as something to sort by."""
    t = w.get("focus_timestamp")
    if isinstance(t, dict):
        return (_num(t.get("secs")) or 0, _num(t.get("nanos")) or 0, w.get("id") or 0)
    return (0, 0, w.get("id") or 0)


class State:
    """Windows and workspaces as Niri reports them through the event stream."""

    def __init__(self):
        self.windows = {}      # id -> window dict from Niri
        self.workspaces = {}   # id -> workspace dict from Niri
        self.focused = None
        self.overview = False      # Niri's overview: windows aren't where they say then
        self.last_desktop = None   # the last workspace you used that isn't the hidden one
        self.desk_hidden = []      # windows "Show desktop" put away, to bring back

    def apply(self, ev):
        """Apply one event; returns True if the taskbar list may have changed."""
        if not isinstance(ev, dict) or len(ev) != 1:
            return False
        kind, body = next(iter(ev.items()))
        body = body if isinstance(body, dict) else {}
        if kind == "OverviewOpenedOrClosed":
            self.overview = body.get("is_open") is True
            return True
        if kind == "WindowFocusTimestampChanged":
            w = self.windows.get(body.get("id"))
            if w is None:
                return False
            w["focus_timestamp"] = body.get("focus_timestamp")
            return True
        if kind == "WindowsChanged":
            self.windows = {w["id"]: w for w in body.get("windows", []) if isinstance(w, dict) and "id" in w}
            self.focused = None
            for w in self.windows.values():
                if w.get("is_focused"):
                    self.focused = w["id"]
            return True
        if kind == "WindowOpenedOrChanged":
            w = body.get("window")
            if isinstance(w, dict) and "id" in w:
                self.windows[w["id"]] = w
                if w.get("is_focused"):
                    self.focused = w["id"]
                return True
            return False
        if kind == "WindowClosed":
            self.windows.pop(body.get("id"), None)
            if self.focused == body.get("id"):
                self.focused = None
            return True
        if kind == "WindowFocusChanged":
            # Focus going to nothing (the taskbar, a pop-up or a notification
            # took the keyboard) keeps the last window as the "front" one, as
            # KDE's taskbar did: clicking that app on the taskbar minimises it.
            if body.get("id") is not None:
                self.focused = body.get("id")
            return True
        if kind == "WindowLayoutsChanged":
            # 4.0: positions for the hover previews
            for pair in body.get("changes", []) or []:
                if isinstance(pair, list) and len(pair) == 2 and pair[0] in self.windows and isinstance(pair[1], dict):
                    self.windows[pair[0]]["layout"] = pair[1]
            return True
        if kind == "WorkspacesChanged":
            self.workspaces = {w["id"]: w for w in body.get("workspaces", []) if isinstance(w, dict) and "id" in w}
            self._remember_desktop()
            return True
        if kind == "WorkspaceActivated":
            wid = body.get("id")
            target = self.workspaces.get(wid)
            if target is not None:
                # the newly active workspace is active on its own screen
                for w in self.workspaces.values():
                    if w.get("output") == target.get("output"):
                        w["is_active"] = w["id"] == wid
            if body.get("focused"):
                for w in self.workspaces.values():
                    w["is_focused"] = w["id"] == wid
            self._remember_desktop()
            return True
        return False

    # ---- workspaces
    def hidden_id(self):
        """The "vertex-hidden" workspace (minimised windows), or None on an older config."""
        for w in self.workspaces.values():
            if str(w.get("name") or "").lower() == HIDDEN_NAME:
                return w["id"]
        return None

    def active_id(self):
        """The workspace you are looking at."""
        for w in self.workspaces.values():
            if w.get("is_focused"):
                return w["id"]
        for w in self.workspaces.values():
            if w.get("is_active"):
                return w["id"]
        return None

    def _remember_desktop(self):
        a = self.active_id()
        if a is not None and a != self.hidden_id():
            self.last_desktop = a

    def desktop_id(self):
        """The desktop you are on (never the hidden workspace)."""
        a = self.active_id()
        if a is not None and a != self.hidden_id():
            return a
        if self.last_desktop in self.workspaces:
            return self.last_desktop
        d = self.desktops()
        return d[0]["id"] if d else None

    def idx_of(self, wsid):
        w = self.workspaces.get(wsid)
        return str((w or {}).get("idx") or 1)

    def active_workspace(self):
        """The desktop you are on, as a reference for niri msg (its index)."""
        d = self.desktop_id()
        return self.idx_of(d) if d is not None else "1"

    def _output_of_desktop(self):
        # (not desktop_id(): with no desktop known yet, as at sign-in, that asks desktops(), which asks this)
        a = self.active_id()
        if a == self.hidden_id() and self.last_desktop in self.workspaces:
            a = self.last_desktop
        return (self.workspaces.get(a) or {}).get("output")

    def _desk_workspaces(self):
        """Every workspace on your screen except the hidden one, top to bottom."""
        out, hid = self._output_of_desktop(), self.hidden_id()
        ws = [w for w in self.workspaces.values()
              if w["id"] != hid and (out is None or w.get("output") == out)]
        return sorted(ws, key=lambda w: w.get("idx") or 0)

    def desktops(self):
        """Your virtual desktops: workspaces with windows, plus the one you are on.
        Niri keeps one empty workspace at the end; that is the "new desktop"."""
        cur = self.active_id()
        busy = {w.get("workspace_id") for w in self.windows.values()}
        out = []
        for w in self._desk_workspaces():
            if w["id"] in busy or w["id"] == cur or w["id"] == self.last_desktop:
                out.append({"id": w["id"], "idx": w.get("idx") or 1})
        return out[:MAX_DESKTOPS]

    def desktop_list(self):
        """For the taskbar switcher: [{n, active, count}]."""
        cur = self.desktop_id()
        out = []
        for n, d in enumerate(self.desktops(), 1):
            count = sum(1 for w in self.windows.values() if w.get("workspace_id") == d["id"])
            out.append({"n": n, "active": d["id"] == cur, "count": count})
        return out

    def new_desktop_idx(self):
        """The empty workspace Niri keeps at the end of your screen."""
        busy = {w.get("workspace_id") for w in self.windows.values()}
        ws = self._desk_workspaces()
        for w in reversed(ws):
            if w["id"] not in busy and w["id"] != self.desktop_id():
                return str(w.get("idx") or 1)
        return str((ws[-1].get("idx") or 0) + 1 if ws else 2)

    def desktop_ref(self, n):
        """niri msg reference for desktop number n (1-based); one past the end is a new one."""
        d = self.desktops()
        if 1 <= n <= len(d):
            return str(d[n - 1]["idx"])
        if n == len(d) + 1 and len(d) < MAX_DESKTOPS:
            return self.new_desktop_idx()
        return None

    def desktop_number(self):
        cur = self.desktop_id()
        for n, d in enumerate(self.desktops(), 1):
            if d["id"] == cur:
                return n
        return 1

    # ---- windows
    def _minimised(self, w):
        hid = self.hidden_id()
        if hid is not None:
            return w.get("workspace_id") == hid
        a = self.active_id()
        return a is not None and w.get("workspace_id") is not None and w.get("workspace_id") != a

    def _desk_of(self, w):
        for n, d in enumerate(self.desktops(), 1):
            if d["id"] == w.get("workspace_id"):
                return n
        return 0

    def _geometry(self, w):
        """Where the window is on its screen (logical pixels), if Niri says."""
        lay = w.get("layout") or {}
        pos, off, size = lay.get("tile_pos_in_workspace_view"), lay.get("window_offset_in_tile"), lay.get("window_size")
        if not (isinstance(pos, (list, tuple)) and isinstance(size, (list, tuple)) and len(pos) == 2 and len(size) == 2):
            return None
        off = off if isinstance(off, (list, tuple)) and len(off) == 2 else (0, 0)
        g = [_num(pos[0]), _num(pos[1]), _num(size[0]), _num(size[1])]
        ox, oy = _num(off[0]) or 0, _num(off[1]) or 0
        if None in g or g[2] <= 0 or g[3] <= 0:
            return None
        return [g[0] + ox, g[1] + oy, g[2], g[3]]

    def taskbar_list(self):
        out = []
        cur = self.desktop_id()
        order = {wid: n for n, wid in enumerate(sorted(self.windows, key=lambda i: focus_time(self.windows[i])), 1)}
        for wid in sorted(self.windows):
            w = self.windows[wid]
            app = clean_app(w.get("app_id"))
            here = w.get("workspace_id") == cur
            item = {
                "id": to_uuid(wid),
                "app": app,
                "cls": app,
                "min": self._minimised(w),
                "active": wid == self.focused,
                "title": clean_title(w.get("title")),
                "desk": self._desk_of(w),
                "here": here,
            }
            g = self._geometry(w) if here else None
            if g and not self.overview:
                item["g"] = g
                item["z"] = order.get(wid, 0)       # 4.3: which is in front (the snow on top of them)
            out.append(item)
        return out

    def is_minimised(self, wid):
        w = self.windows.get(wid)
        return bool(w) and self._minimised(w)

    def hide_ref(self):
        return HIDDEN_NAME if self.hidden_id() is not None else HIDDEN


def _move(wid, ref, focus=False):
    return [NIRI, "msg", "action", "move-window-to-workspace", "--window-id", str(wid),
            "--focus", "true" if focus else "false", str(ref)]


def _ints(v, lo, hi):
    try:
        n = int(v)
    except (TypeError, ValueError):
        return None
    return n if lo <= n <= hi else None


def actions_for(cmd, state):
    """The `niri msg action` commands for one taskbar request (a list of argv lists)."""
    a = cmd.get("a")
    ids = [from_uuid(u) for u in str(cmd.get("ids", "")).split(",") if u]
    ids = [i for i in ids if i is not None and i in state.windows]
    out = []
    if a == "activate":
        for wid in ids[-1:]:
            if state.is_minimised(wid):
                out.append(_move(wid, state.active_workspace()))
            elif wid == state.focused and state.windows[wid].get("workspace_id") == state.desktop_id():
                # clicking the open app that is in front minimises it, as on KDE
                out.append(_move(wid, state.hide_ref()))
                continue
            elif state.windows[wid].get("workspace_id") != state.desktop_id():
                # 4.0: a window on another desktop: go to that desktop
                out.append([NIRI, "msg", "action", "focus-workspace",
                            state.idx_of(state.windows[wid].get("workspace_id"))])
            out.append([NIRI, "msg", "action", "focus-window", "--id", str(wid)])
    elif a == "minimize":
        for wid in ids:
            if not state.is_minimised(wid):
                out.append(_move(wid, state.hide_ref()))
    elif a == "close":
        for wid in ids[-1:]:
            out.append([NIRI, "msg", "action", "close-window", "--id", str(wid)])
    elif a == "closeall":
        for wid in ids:
            out.append([NIRI, "msg", "action", "close-window", "--id", str(wid)])
    elif a == "showdesktop":
        # 4.0: Super+D / "Show desktop": put every window on this desktop away;
        # pressing it again (with nothing new opened) brings the same ones back.
        cur = state.desktop_id()
        here = [wid for wid in sorted(state.windows)
                if state.windows[wid].get("workspace_id") == cur and not state.is_minimised(wid)]
        if here:
            # the focused window last, so it comes back on top
            here.sort(key=lambda wid: wid == state.focused)
            state.desk_hidden = here
            for wid in here:
                out.append(_move(wid, state.hide_ref()))
        else:
            back = [wid for wid in state.desk_hidden if wid in state.windows and state.is_minimised(wid)]
            state.desk_hidden = []
            for wid in back:
                out.append(_move(wid, state.active_workspace()))
            if back:
                out.append([NIRI, "msg", "action", "focus-window", "--id", str(back[-1])])
    elif a in ("desk", "deskstep"):
        n = _ints(cmd.get("x"), -MAX_DESKTOPS, MAX_DESKTOPS + 1)
        if n is not None:
            if a == "deskstep":
                n = state.desktop_number() + (1 if n > 0 else -1)
            ref = state.desktop_ref(n) if n >= 1 else None
            if ref is not None:
                out.append([NIRI, "msg", "action", "focus-workspace", ref])
    elif a in ("movedesk", "movestep"):
        n = _ints(cmd.get("x"), -MAX_DESKTOPS, MAX_DESKTOPS + 1)
        # (the last window you used may be minimised by now: the keys leave that one alone)
        front = state.focused in state.windows and not state.is_minimised(state.focused)
        targets = ids or ([state.focused] if front else [])
        if n is not None and targets:
            if a == "movestep":
                n = state.desktop_number() + (1 if n > 0 else -1)
            ref = state.desktop_ref(n) if n >= 1 else None
            if ref is not None:
                follow = a == "movestep"     # the keys take you along with the window
                for wid in targets[-1:]:
                    out.append(_move(wid, ref, focus=follow))
    # "peek" / "unpeek" (KWin's live previews): the Vertex shell draws its own on Niri.
    return out


def bounce_for(state):
    """You never stay on the hidden workspace (Niri's overview or a stray key
    can land there): a minimised window you picked comes back to your desktop,
    otherwise you go back to the desktop you were on."""
    hid = state.hidden_id()
    if hid is None or state.active_id() != hid:
        return []
    back = state.idx_of(state.last_desktop) if state.last_desktop in state.workspaces else None
    if back is None:
        d = [w for w in state._desk_workspaces()]
        back = str(d[0].get("idx") or 1) if d else None
    if back is None:
        return []
    f = state.windows.get(state.focused)
    if f is not None and f.get("workspace_id") == hid:
        return [_move(state.focused, back, focus=True)]
    return [[NIRI, "msg", "action", "focus-workspace", back]]


# ---------------------------------------------------------------- runtime
# One thread, one D-Bus connection, GLib's main loop: Niri's events are read as
# they arrive and taskbar requests come back as replies to Next(). (3.0.0 used
# two threads on one connection, which could lose a click.)

class Bridge:
    bounce_wait = False

    def __init__(self):
        import dbus
        import dbus.mainloop.glib
        from gi.repository import GLib
        self.dbus, self.GLib = dbus, GLib
        dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
        self.state = State()
        self.iface = None
        self.proc = None
        self.buf = b""
        self.last_desks = None
        self.last_bounce = 0.0
        self.bounce_later = False
        self.loop = GLib.MainLoop()

    def connect(self):
        try:
            self.iface = self.dbus.Interface(
                self.dbus.SessionBus().get_object("org.facet.Windows", "/org/facet/Windows"), "org.facet.Windows")
        except Exception:
            self.iface = None
            self.GLib.timeout_add_seconds(1, self._retry_connect)
            return
        self.ask()
        self.push()

    def _retry_connect(self):
        self.connect()
        return False

    # taskbar requests
    def ask(self):
        if self.iface is None:
            return
        self.iface.Next(timeout=30, reply_handler=self.on_request, error_handler=self.on_error)

    def on_error(self, _e):
        self.GLib.timeout_add_seconds(1, self._retry_ask)

    def _retry_ask(self):
        # The windows service may have restarted: self.iface still points at the
        # old one, so look it up again and send it the list.
        self.last_desks = None
        self.connect()
        return False

    def on_request(self, text):
        text = str(text)
        if text:
            print("niri-windows: request " + text[:200], file=sys.stderr, flush=True)
            try:
                cmd = json.loads(text)
            except ValueError:
                cmd = None
            if isinstance(cmd, dict):
                try:
                    self.run_actions(actions_for(cmd, self.state))
                except Exception as e:      # one odd request must not end all taskbar clicks
                    print("niri-windows: request failed: %r" % e, file=sys.stderr, flush=True)
        self.ask()

    # Niri's events
    def push(self):
        if self.iface is None:
            return
        self.iface.Update(json.dumps(self.state.taskbar_list()),
                          reply_handler=lambda *a: None, error_handler=lambda *a: None)
        desks = json.dumps(self.state.desktop_list())
        if desks != self.last_desks:
            self.last_desks = desks
            # an older windows service has no Desktops(): forget, so it's tried again later
            self.iface.Desktops(desks, reply_handler=lambda *a: None,
                                error_handler=lambda *a: setattr(self, "last_desks", None))

    def run_actions(self, argvs):
        for argv in argvs:
            try:
                r = subprocess.run(argv, timeout=5, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
            except (OSError, subprocess.TimeoutExpired) as e:
                print("niri-windows: %s failed: %s" % (" ".join(argv[3:]), e), file=sys.stderr, flush=True)
                continue
            if r.returncode != 0:
                print("niri-windows: %s failed: %s" % (" ".join(argv[3:]), r.stderr.strip()),
                      file=sys.stderr, flush=True)

    def bounce_soon(self):
        """Niri says "that workspace" and "that window" separately: a moment for the
        second, or Alt+Tab to a minimised window would take you back without it."""
        if not self.bounce_wait and bounce_for(self.state):
            self.bounce_wait = True
            self.GLib.timeout_add(40, self._bounce_now)

    def _bounce_now(self):
        self.bounce_wait = False
        self.bounce()
        return False

    def bounce(self):
        """Never stay on the hidden workspace (at most once a second)."""
        now = time.monotonic()
        acts = bounce_for(self.state)
        if not acts:
            return
        if now - self.last_bounce < 1.0:
            if not self.bounce_later:      # Niri may send nothing more: look again in a moment
                self.bounce_later = True
                self.GLib.timeout_add(1100, self._bounce_again)
            return
        self.last_bounce = now
        self.run_actions(acts)

    def _bounce_again(self):
        self.bounce_later = False
        self.bounce()
        return False

    def start_events(self):
        try:
            self.proc = subprocess.Popen([NIRI, "msg", "--json", "event-stream"], stdout=subprocess.PIPE)
        except OSError:
            self.GLib.timeout_add_seconds(2, self._restart_events)
            return
        os.set_blocking(self.proc.stdout.fileno(), False)
        self.GLib.io_add_watch(self.proc.stdout.fileno(), self.GLib.PRIORITY_DEFAULT,
                               self.GLib.IOCondition.IN | self.GLib.IOCondition.HUP, self.on_events)

    def _restart_events(self):
        sock = os.environ.get("NIRI_SOCKET")
        if sock and not os.path.exists(sock):
            self.loop.quit()          # Niri has closed: stop, don't linger
            return False
        self.start_events()
        return False

    def on_events(self, fd, cond):
        try:
            chunk = os.read(fd, 65536)
        except BlockingIOError:
            return True
        except OSError:
            chunk = b""
        if not chunk:
            self.proc.wait()
            self.buf = b""
            self.GLib.timeout_add_seconds(2, self._restart_events)
            return False
        self.buf += chunk
        changed = False
        while b"\n" in self.buf:
            line, self.buf = self.buf.split(b"\n", 1)
            try:
                changed = self.state.apply(json.loads(line)) or changed
            except Exception as e:          # an event we can't read: skip it, keep listening
                print("niri-windows: event skipped: %r" % e, file=sys.stderr, flush=True)
        if changed:
            try:
                self.push()
                self.bounce_soon()
            except Exception as e:
                print("niri-windows: update failed: %r" % e, file=sys.stderr, flush=True)
        return True

    def run(self):
        self.start_events()
        self.connect()
        self.loop.run()


def main():
    Bridge().run()
    return 0


if __name__ == "__main__":
    sys.exit(main())
