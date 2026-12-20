#!/usr/bin/python3
"""Vertex 3 (Niri): taskbar windows bridge.

Does on Niri what KWin's facetwindows script does on KDE, so the taskbar, the
windows service (windows.py) and facet-windows stay exactly the same:

  * follows `niri msg --json event-stream` and sends the list of open windows
    to org.facet.Windows with Update() (ids and app names only, no titles);
  * long-polls Next() for taskbar requests and carries them out with
    `niri msg action ...`.

Niri window ids are numbers; the taskbar expects KWin-style ids, so a window
with Niri id 42 is shown as {00000000-0000-4000-8000-000000000042}.

Niri has no "minimise". Vertex never switches workspaces, so a window on any
workspace other than the one you are looking at counts as minimised: the
minimise moves it to the empty workspace Niri always keeps below (index 99 is
taken as "the last one"), and clicking it on the taskbar brings it back to the
workspace you are on.
"""
import json
import os
import re
import subprocess
import sys
import time

HIDDEN = "99"     # Niri clamps a too-big index to its last (empty) workspace
NIRI = os.environ.get("VERTEX_NIRI", "niri")
UUID_RE = re.compile(r"^\{00000000-0000-4000-8000-([0-9]{12})\}$")
APP_RE = re.compile(r"[^A-Za-z0-9 ._+-]")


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


class State:
    """Windows and workspaces as Niri reports them through the event stream."""

    def __init__(self):
        self.windows = {}      # id -> window dict from Niri
        self.workspaces = {}   # id -> workspace dict from Niri
        self.focused = None

    def apply(self, ev):
        """Apply one event; returns True if the taskbar list may have changed."""
        if not isinstance(ev, dict) or len(ev) != 1:
            return False
        kind, body = next(iter(ev.items()))
        body = body if isinstance(body, dict) else {}
        if kind == "WindowsChanged":
            self.windows = {w["id"]: w for w in body.get("windows", []) if isinstance(w, dict) and "id" in w}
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
        if kind == "WorkspacesChanged":
            self.workspaces = {w["id"]: w for w in body.get("workspaces", []) if isinstance(w, dict) and "id" in w}
            return True
        if kind == "WorkspaceActivated":
            wid = body.get("id")
            if body.get("focused"):
                for w in self.workspaces.values():
                    w["is_focused"] = w["id"] == wid
            return True
        return False

    def active_id(self):
        """The workspace you are looking at."""
        for w in self.workspaces.values():
            if w.get("is_focused"):
                return w["id"]
        for w in self.workspaces.values():
            if w.get("is_active"):
                return w["id"]
        return None

    def active_workspace(self):
        """The workspace you are looking at, as a reference for niri msg (its index)."""
        a = self.active_id()
        w = self.workspaces.get(a) if a is not None else None
        return str((w or {}).get("idx") or 1)

    def _minimised(self, w):
        a = self.active_id()
        return a is not None and w.get("workspace_id") is not None and w.get("workspace_id") != a

    def taskbar_list(self):
        out = []
        for wid in sorted(self.windows):
            w = self.windows[wid]
            app = clean_app(w.get("app_id"))
            out.append({
                "id": to_uuid(wid),
                "app": app,
                "cls": app,
                "min": self._minimised(w),
                "active": wid == self.focused,
            })
        return out

    def is_minimised(self, wid):
        w = self.windows.get(wid)
        return bool(w) and self._minimised(w)


def actions_for(cmd, state):
    """The `niri msg action` commands for one taskbar request (a list of argv lists)."""
    a = cmd.get("a")
    ids = [from_uuid(u) for u in str(cmd.get("ids", "")).split(",") if u]
    ids = [i for i in ids if i is not None and i in state.windows]
    out = []
    if a == "activate":
        for wid in ids[-1:]:
            if state.is_minimised(wid):
                out.append([NIRI, "msg", "action", "move-window-to-workspace", "--window-id", str(wid),
                            "--focus", "false", state.active_workspace()])
            elif wid == state.focused:
                # clicking the open app that is in front minimises it, as on KDE
                out.append([NIRI, "msg", "action", "move-window-to-workspace", "--window-id", str(wid),
                            "--focus", "false", HIDDEN])
                continue
            out.append([NIRI, "msg", "action", "focus-window", "--id", str(wid)])
    elif a == "close":
        for wid in ids[-1:]:
            out.append([NIRI, "msg", "action", "close-window", "--id", str(wid)])
    elif a == "closeall":
        for wid in ids:
            out.append([NIRI, "msg", "action", "close-window", "--id", str(wid)])
    # "peek" / "unpeek" (live previews) have no Niri equivalent yet: ignored.
    return out


# ---------------------------------------------------------------- runtime
# One thread, one D-Bus connection, GLib's main loop: Niri's events are read as
# they arrive and taskbar requests come back as replies to Next(). (3.0.0 used
# two threads on one connection, which could lose a click.)

class Bridge:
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
        self.ask()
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
                for argv in actions_for(cmd, self.state):
                    r = subprocess.run(argv, timeout=5, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
                    if r.returncode != 0:
                        print("niri-windows: %s failed: %s" % (" ".join(argv[3:]), r.stderr.strip()),
                              file=sys.stderr, flush=True)
        self.ask()

    # Niri's events
    def push(self):
        if self.iface is None:
            return
        self.iface.Update(json.dumps(self.state.taskbar_list()),
                          reply_handler=lambda *a: None, error_handler=lambda *a: None)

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
            self.GLib.timeout_add_seconds(2, self._restart_events)
            return False
        self.buf += chunk
        changed = False
        while b"\n" in self.buf:
            line, self.buf = self.buf.split(b"\n", 1)
            try:
                ev = json.loads(line)
            except ValueError:
                continue
            changed = self.state.apply(ev) or changed
        if changed:
            self.push()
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
