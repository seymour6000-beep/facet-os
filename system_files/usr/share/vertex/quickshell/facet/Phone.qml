pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Phone link (1.4.0): your paired phones from KDE Connect, via `facet-phone status`.
Singleton {
    id: phone

    property var list: []          // [{id, name, type, reachable, battery, charging, notifications}]
    // 4.0: just the ids, so an open Phone link window isn't closed and opened again
    // each time the phone's battery or messages change
    readonly property string idKey: list.map(p => p.id).join("\n")
    readonly property var ids: idKey === "" ? [] : idKey.split("\n")
    function byId(pid) {
        for (var i = 0; i < list.length; i++) if (list[i].id === pid) return list[i];
        return { id: pid, name: "", type: "phone", reachable: false, battery: -1, charging: false, notifications: [] };
    }
    property bool home: false
    property string network: ""
    property var shown: ({})       // phone id -> true while its Phone link window is open

    property bool held: false      // a made-up phone is being shown (the build's own pictures)

    function refresh() { if (!held && !proc.running) proc.running = true; }
    function isShown(pid) { return shown[pid] === true; }
    function toggle(pid) {
        var s = Object.assign({}, shown);
        s[pid] = !(s[pid] === true);
        shown = s;
        refresh();
    }
    function act(args) { Quickshell.execDetached(["facet-phone"].concat(args)); }

    Process {
        id: proc
        command: ["facet-phone", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (phone.held) return;
                try {
                    var data = JSON.parse(this.text);
                    phone.list = data.phones || [];
                    phone.home = data.home === true;
                    phone.network = data.network || "";
                } catch (e) { }
            }
        }
    }
    // 3.6: KDE Connect says when something changes (the phone comes or goes, its battery, a
    // notification); before, it was asked every 8 seconds, all day. Every 2 minutes in case
    // something was missed, and every 8 seconds only while a phone's window is open.
    readonly property bool watching: Object.keys(shown).some(p => shown[p] === true)
    Process {
        id: changes
        running: true
        command: ["gdbus", "monitor", "--session", "--dest", "org.kde.kdeconnect"]
        stdout: SplitParser { onRead: data => { if (!soon.running) soon.start(); } }
        onExited: changesAgain.start()
    }
    Timer { id: changesAgain; interval: 15000; onTriggered: changes.running = true }
    Timer { id: soon; interval: 1500; onTriggered: if (proc.running) restart(); else phone.refresh() }
    Timer {
        interval: phone.watching ? 8000 : 120000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: phone.refresh()
    }
}
