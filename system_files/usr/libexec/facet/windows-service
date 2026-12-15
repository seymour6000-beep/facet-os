#!/usr/bin/python3
"""Vertex taskbar windows service (1.7.1), on the session bus as org.facet.Windows.

KWin's facetwindows script sends the list of open windows (ids and app names, no
titles) with Update(); the taskbar sends requests with Command(); the script
picks them up with Next(), a long poll answered as soon as a request arrives.
Only fixed actions and well-formed window ids get through. The list is kept in
$XDG_RUNTIME_DIR/facet/windows.json (private to you) for the taskbar to read.
"""
import json
import os
import re
import sys

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

NAME = "org.facet.Windows"
PATH = "/org/facet/Windows"
IFACE = "org.facet.Windows"
UUID = re.compile(r"^\{[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\}$")
APP = re.compile(r"^[A-Za-z0-9 ._+-]{0,128}$")
ACTIONS = ("peek", "unpeek", "activate", "close", "closeall")
MAX_IDS = 32
WAIT_S = 20


def out_file():
    base = os.environ.get("XDG_RUNTIME_DIR") or "/run/user/%d" % os.getuid()
    d = os.path.join(base, "facet")
    os.makedirs(d, mode=0o700, exist_ok=True)
    return os.path.join(d, "windows.json")


def clean_list(text):
    """The window list from KWin, reduced to known keys and checked."""
    data = json.loads(text)
    if not isinstance(data, list):
        raise ValueError("not a list")
    out = []
    for w in data[:200]:
        if not isinstance(w, dict) or not UUID.match(str(w.get("id", ""))):
            continue
        app, cls = str(w.get("app", "")), str(w.get("cls", ""))
        out.append({
            "id": w["id"],
            "app": app if APP.match(app) else "",
            "cls": cls if APP.match(cls) else "",
            "min": w.get("min") is True,
            "active": w.get("active") is True,
        })
    return out


def clean_command(action, ids, x, y):
    """A taskbar request, or None if it isn't one of the fixed actions."""
    action = str(action)
    if action not in ACTIONS:
        return None
    parts = [p for p in str(ids).split(",") if p] if ids else []
    if len(parts) > MAX_IDS or not all(UUID.match(p) for p in parts):
        return None
    if action != "unpeek" and not parts:
        return None
    return {"a": action, "ids": ",".join(parts),
            "x": max(-100000, min(100000, int(x))), "y": max(-100000, min(100000, int(y)))}


class Service(dbus.service.Object):
    def __init__(self, bus, path, out):
        super().__init__(bus, path)
        self.out = out
        self.queue = []
        self.waiter = None  # (reply, timeout source)

    def _deliver(self):
        if self.waiter and self.queue:
            reply, src = self.waiter
            self.waiter = None
            GLib.source_remove(src)
            reply(json.dumps(self.queue.pop(0)))

    def _timeout(self):
        if self.waiter:
            reply, _ = self.waiter
            self.waiter = None
            reply("")
        return False

    @dbus.service.method(IFACE, in_signature="s", out_signature="")
    def Update(self, text):
        try:
            data = clean_list(text)
        except (ValueError, TypeError):
            return
        tmp = self.out + ".tmp"
        with open(tmp, "w") as f:
            json.dump(data, f)
        os.replace(tmp, self.out)

    @dbus.service.method(IFACE, in_signature="", out_signature="s",
                         async_callbacks=("reply", "error"))
    def Next(self, reply, error):
        if self.queue:
            reply(json.dumps(self.queue.pop(0)))
            return
        if self.waiter:  # only one listener: the newest one wins
            self._timeout()
        self.waiter = (reply, GLib.timeout_add_seconds(WAIT_S, self._timeout))

    @dbus.service.method(IFACE, in_signature="ssii", out_signature="b")
    def Command(self, action, ids, x, y):
        cmd = clean_command(action, ids, x, y)
        if cmd is None:
            return False
        # Only the newest peek/unpeek matters; keep the queue short.
        if cmd["a"] in ("peek", "unpeek"):
            self.queue = [c for c in self.queue if c["a"] not in ("peek", "unpeek")]
        self.queue = (self.queue + [cmd])[-16:]
        self._deliver()
        return True


def main():
    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    bus = dbus.SessionBus()
    name = dbus.service.BusName(NAME, bus, do_not_queue=True)  # noqa: F841 (keeps the name)
    Service(bus, PATH, out_file())
    GLib.MainLoop().run()


if __name__ == "__main__":
    sys.exit(main())
