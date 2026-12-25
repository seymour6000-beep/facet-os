#!/usr/bin/python3
"""Vertex 3.0 (Niri): shows the Vertex lock screen whenever the system asks
for the screen to be locked: "loginctl lock-session", your phone's "Lock PC",
and just before the PC goes to sleep (so it is locked when it wakes, like
KDE's "lock on resume"). KDE did this itself; on Niri the shell draws the lock.
"""
import os
import subprocess
import sys

import dbus
import dbus.mainloop.glib
from gi.repository import GLib

LOCK = ["qs", "-p", "/usr/share/vertex/quickshell/facet/shell.qml", "ipc", "call", "lock", "lock"]


def lock(*_):
    try:
        subprocess.run(LOCK, timeout=10, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except (OSError, subprocess.TimeoutExpired):
        pass          # still let go of the sleep hold below


STATE = {"mgr": None, "fd": None}


def take_inhibitor():
    """Hold the PC from sleeping for a moment, until the lock is up."""
    if STATE["fd"] is None and STATE["mgr"] is not None:
        try:
            STATE["fd"] = STATE["mgr"].Inhibit("sleep", "Vertex", "Locking the screen first", "delay")
        except dbus.DBusException:
            STATE["fd"] = None


def before_sleep(going):
    if going:
        lock()
        if STATE["fd"] is not None:
            os.close(STATE["fd"].take())
            STATE["fd"] = None
    else:
        take_inhibitor()     # awake again: ready for the next sleep


def my_session(mgr, bus):
    """Your sign-in. 6.0: Core starts this outside the session itself, so ask three ways."""
    def by_id():
        return mgr.GetSession(os.environ["XDG_SESSION_ID"])

    def by_program():
        return mgr.GetSessionByPID(dbus.UInt32(os.getpid()))

    def by_user():
        user = bus.get_object("org.freedesktop.login1", mgr.GetUser(dbus.UInt32(os.getuid())))
        path = dbus.Interface(user, "org.freedesktop.DBus.Properties").Get("org.freedesktop.login1.User", "Display")[1]
        if str(path) in ("", "/"):
            raise LookupError("nobody is signed in at the screen")
        return path
    for way in (by_id, by_program, by_user):
        try:
            return way()
        except (KeyError, LookupError, dbus.DBusException):
            continue
    raise SystemExit("niri-lock-watch: can't find your sign-in session")


def main():
    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    bus = dbus.SystemBus()
    mgr = dbus.Interface(bus.get_object("org.freedesktop.login1", "/org/freedesktop/login1"),
                         "org.freedesktop.login1.Manager")
    STATE["mgr"] = mgr
    take_inhibitor()
    path = my_session(mgr, bus)
    bus.add_signal_receiver(lock, signal_name="Lock", dbus_interface="org.freedesktop.login1.Session", path=path)
    bus.add_signal_receiver(before_sleep, signal_name="PrepareForSleep",
                            dbus_interface="org.freedesktop.login1.Manager", path="/org/freedesktop/login1")
    loop = GLib.MainLoop()

    def niri_gone():
        sock = os.environ.get("NIRI_SOCKET")
        if sock and not os.path.exists(sock):
            loop.quit()
            return False
        return True
    GLib.timeout_add_seconds(5, niri_gone)
    loop.run()


if __name__ == "__main__":
    sys.exit(main())
