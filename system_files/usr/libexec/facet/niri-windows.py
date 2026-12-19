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

Niri has no "minimise". Vertex minimises a window by moving it to a named,
never-shown workspace (HIDDEN) and brings it back to the workspace you are on
when you click it on the taskbar.
"""
import json
import os
import re
import subprocess
import sys
import threading
import time

HIDDEN = "vertex-minimised"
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
            self.focused = body.get("id")
            return True
        if kind == "WorkspacesChanged":
            self.workspaces = {w["id"]: w for w in body.get("workspaces", []) if isinstance(w, dict) and "id" in w}
            return True
        if kind == "WorkspaceActivated":
            return True
        return False

    def hidden_ids(self):
        return {wid for wid, w in self.workspaces.items() if w.get("name") == HIDDEN}

    def active_workspace(self):
        """Name or index of the workspace you are looking at (for un-minimising)."""
        for w in self.workspaces.values():
            if w.get("is_focused") and w.get("name") != HIDDEN:
                return str(w.get("name") or w.get("idx") or 1)
        for w in self.workspaces.values():
            if w.get("is_active") and w.get("name") != HIDDEN:
                return str(w.get("name") or w.get("idx") or 1)
        return "1"

    def taskbar_list(self):
        hidden = self.hidden_ids()
        out = []
        for wid in sorted(self.windows):
            w = self.windows[wid]
            app = clean_app(w.get("app_id"))
            out.append({
                "id": to_uuid(wid),
                "app": app,
                "cls": app,
                "min": w.get("workspace_id") in hidden,
                "active": wid == self.focused,
            })
        return out

    def is_minimised(self, wid):
        w = self.windows.get(wid)
        return bool(w) and w.get("workspace_id") in self.hidden_ids()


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

def _bus():
    import dbus
    return dbus.Interface(dbus.SessionBus().get_object("org.facet.Windows", "/org/facet/Windows"),
                          "org.facet.Windows")


def follow_events(state, lock, push):
    while True:
        try:
            p = subprocess.Popen([NIRI, "msg", "--json", "event-stream"], stdout=subprocess.PIPE, text=True)
            for line in p.stdout:
                try:
                    ev = json.loads(line)
                except ValueError:
                    continue
                with lock:
                    changed = state.apply(ev)
                    data = state.taskbar_list() if changed else None
                if data is not None:
                    push(data)
            p.wait()
        except OSError:
            pass
        time.sleep(2)


def main():
    state, lock = State(), threading.Lock()
    iface = None
    while iface is None:
        try:
            iface = _bus()
        except Exception:
            time.sleep(1)

    def push(data):
        try:
            iface.Update(json.dumps(data))
        except Exception:
            pass

    threading.Thread(target=follow_events, args=(state, lock, push), daemon=True).start()
    while True:
        try:
            text = str(iface.Next(timeout=30))
        except Exception:
            time.sleep(1)
            continue
        if not text:
            continue
        try:
            cmd = json.loads(text)
        except ValueError:
            continue
        with lock:
            argvs = actions_for(cmd, state)
        for argv in argvs:
            subprocess.run(argv, timeout=5, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


if __name__ == "__main__":
    sys.exit(main())
