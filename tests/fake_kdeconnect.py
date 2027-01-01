#!/usr/bin/python3
"""A stand-in phone for the tests: KDE Connect's own bus names, paths and message layout
(models/conversationmessage.h, 2026-12), with made-up people. fake_kdeconnect.py ID FOLDER
FOLDER is the phone's storage. What it's asked to do is written to FOLDER/../asked."""
import os
import subprocess
import sys
import time

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

BUS = "org.kde.kdeconnect"
D = BUS + ".device"
PID, STORE = sys.argv[1], sys.argv[2]
AT = "/modules/kdeconnect/devices/" + PID
NOW = int(time.time() * 1000)
MIN = 60000


def msg(body, who, ago, kind, thread, uid, read=1, pics=0):
    return dbus.Struct((dbus.Int32(1), dbus.String(body), dbus.Array([dbus.Struct((dbus.String(w),), signature="s") for w in who], signature="(s)"),
                        dbus.Int64(NOW - ago * MIN), dbus.Int32(kind), dbus.Int32(read), dbus.Int64(thread), dbus.Int32(uid), dbus.Int64(-1),
                        dbus.Array([dbus.Struct((dbus.Int64(i), "image/jpeg", "", "p%d" % i), signature="xsss") for i in range(pics)], signature="(xsss)")),
                       signature="isa(s)xiixixa(xsss)", variant_level=1)


SAM, MOM, DAVE = "+1 (902) 555-0142", "9025550177", "902-555-0119"
TALKS = {
    11: [msg("You still coming tonight?", [SAM], 40, 1, 11, 101), msg("Yep, leaving in five", [SAM], 38, 2, 11, 102),
         msg("Running ten minutes late. Can you save me a seat near the front?", [SAM], 3, 1, 11, 103, 0)],
    12: [msg("Supper is at six on Sunday", [MOM], 45, 1, 12, 120, 0)],
    13: [msg("That last lap was unreal", [DAVE], 141, 1, 13, 130)],
    14: [msg("Ice time moved to 9", [DAVE, SAM, "9025550133"], 2900, 1, 14, 140)],
    15: [msg("", ["88811"], 9000, 1, 15, 150, 1, 1)],
}


def asked(what):
    with open(os.path.join(os.path.dirname(STORE), "asked"), "a") as f:
        f.write(what + "\n")


class Props(dbus.service.Object):
    iface, data = "", {}

    @dbus.service.method("org.freedesktop.DBus.Properties", in_signature="s", out_signature="a{sv}")
    def GetAll(self, i):
        return dbus.Dictionary(self.data if i == self.iface else {}, signature="sv")

    @dbus.service.method("org.freedesktop.DBus.Properties", in_signature="ss", out_signature="v")
    def Get(self, i, k):
        return self.data[k]

    @dbus.service.method("org.freedesktop.DBus.Properties", in_signature="ssv")
    def Set(self, i, k, v):
        asked("set %s %s" % (k, v))
        self.data[k] = v


class Phone(dbus.service.Object):
    @dbus.service.method(D + ".conversations", out_signature="av")
    def activeConversations(self):
        return dbus.Array([TALKS[t][-1] for t in (12, 13)], signature="v")

    @dbus.service.method(D + ".conversations")
    def requestAllConversationThreads(self):
        for t in TALKS:
            self.conversationCreated(TALKS[t][-1])

    @dbus.service.method(D + ".conversations", in_signature="xii")
    def requestConversation(self, t, start, end):
        for m in reversed(TALKS.get(int(t), [])):
            self.conversationUpdated(m)
        self.conversationLoaded(t, len(TALKS.get(int(t), [])))

    @dbus.service.method(D + ".conversations", in_signature="xsav")
    def replyToConversation(self, t, text, files):
        asked("sms %d %s" % (t, text))
        m = msg(str(text), [str(a[0]) for a in TALKS[int(t)][0][2]], -1, 2, int(t), 900 + len(TALKS[int(t)]))
        TALKS[int(t)].append(m)
        GLib.timeout_add(700, lambda: self.conversationUpdated(m) and False)

    @dbus.service.signal(D + ".conversations", signature="v")
    def conversationCreated(self, m): pass

    @dbus.service.signal(D + ".conversations", signature="v")
    def conversationUpdated(self, m): pass

    @dbus.service.signal(D + ".conversations", signature="xt")
    def conversationLoaded(self, t, n): pass


class Note(Props):
    iface = D + ".notifications.notification"

    def __init__(self, bus, i, data):
        self.i, self.data = i, data
        super().__init__(bus, AT + "/notifications/" + i)

    @dbus.service.method(D + ".notifications.notification", in_signature="s")
    def sendReply(self, text):
        asked("answer %s %s" % (self.i, text))

    @dbus.service.method(D + ".notifications.notification")
    def dismiss(self):
        asked("dismiss " + self.i)
        NOTES.pop(self.i, None)
        notes.notificationRemoved(self.i)


NOTES = {}


class Notes(dbus.service.Object):
    @dbus.service.method(D + ".notifications", out_signature="as")
    def activeNotifications(self):
        return list(NOTES)

    @dbus.service.signal(D + ".notifications", signature="s")
    def notificationRemoved(self, i): pass


class Song(Props):
    iface = D + ".mprisremote"
    data = {"player": "Spotify", "playerList": dbus.Array(["Spotify"], signature="s"), "title": "Roll On", "artist": "Alabama", "isPlaying": True, "localAlbumArtUrl": ""}

    @dbus.service.method(D + ".mprisremote")
    def requestPlayerList(self): pass

    @dbus.service.method(D + ".mprisremote", in_signature="s")
    def sendAction(self, a):
        asked("song " + a)
        if a == "PlayPause":
            self.data["isPlaying"] = not self.data["isPlaying"]
        self.propertiesChanged()

    @dbus.service.signal(D + ".mprisremote")
    def propertiesChanged(self): pass


class Signal(Props):
    iface = D + ".connectivity_report"
    data = {"cellularNetworkType": "5G", "cellularNetworkStrength": dbus.Int32(3), "iconName": "x"}


class Sftp(dbus.service.Object):
    @dbus.service.method(D + ".sftp", out_signature="b")
    def mountAndWait(self):
        return os.path.isdir(STORE)

    @dbus.service.method(D + ".sftp", out_signature="a{sv}")
    def getDirectories(self):
        return {STORE + "/storage/emulated/0": "All files", STORE + "/storage/emulated/0/DCIM/Camera": "Camera pictures"}

    @dbus.service.method(D + ".sftp", out_signature="s")
    def mountPoint(self):
        return STORE


class Contacts(dbus.service.Object):
    @dbus.service.method(D + ".contacts")
    def synchronizeRemoteWithLocal(self):
        self.localCacheSynchronized(["1"])

    @dbus.service.signal(D + ".contacts", signature="as")
    def localCacheSynchronized(self, ids): pass


dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
name = None
for left in range(40, 0, -1):   # the real phone link starts itself again when asked for: it may be a moment before us
    try:
        name = dbus.service.BusName(BUS, bus, do_not_queue=True, replace_existing=True, allow_replacement=False)
        break
    except dbus.exceptions.NameExistsException:
        if left == 1:
            raise
        subprocess.run(["pkill", "-x", "kdeconnectd"], check=False)
        time.sleep(0.1)
phone, notes, keep = Phone(bus, AT), Notes(bus, AT + "/notifications"), [Song(bus, AT + "/mprisremote"), Signal(bus, AT + "/connectivity_report"), Sftp(bus, AT + "/sftp"), Contacts(bus, AT + "/contacts")]
for i, a, t, x, r in (("7", "WhatsApp", "Jess", "Are you bringing the trailer?", "r7"), ("8", "Gmail", "Home Depot", "Your order is ready for pickup", "")):
    NOTES[i] = Note(bus, i, {"appName": a, "title": t, "text": x, "replyId": r, "dismissable": True, "hasIcon": False, "iconPath": ""})
print("ready", flush=True)
GLib.MainLoop().run()
