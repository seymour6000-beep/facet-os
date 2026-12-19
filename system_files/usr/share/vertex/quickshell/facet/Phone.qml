pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Phone link (1.4.0): your paired phones from KDE Connect, via `facet-phone status`.
Singleton {
    id: phone

    property var list: []          // [{id, name, type, reachable, battery, charging, notifications}]
    property bool home: false
    property string network: ""
    property var shown: ({})       // phone id -> true while its Phone link window is open

    function refresh() { if (!proc.running) proc.running = true; }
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
                try {
                    var data = JSON.parse(this.text);
                    phone.list = data.phones || [];
                    phone.home = data.home === true;
                    phone.network = data.network || "";
                } catch (e) { }
            }
        }
    }
    Timer {
        interval: 8000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: phone.refresh()
    }
}
