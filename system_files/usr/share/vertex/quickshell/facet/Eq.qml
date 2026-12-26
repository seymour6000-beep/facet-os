pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// 6.1: the equalizer (eq.py), for Settings > Sound and the control deck. `open` keeps
// eq.py answering while a page that needs it is showing, so dragging is heard at once.
Singleton {
    id: eq
    property var st: null                    // eq.py status
    property bool open: false
    property string error: ""
    readonly property bool on: st !== null && st.on
    readonly property bool ready: st !== null && st.device !== ""
    readonly property var choices: st ? st.presets.concat(st.own) : []
    readonly property string label: !on ? "Off" : nameOf(st.use)
    function nameOf(id) {
        if (id === "off") return "Off";
        if (id === "custom") return "Your own";
        var p = choices.filter(x => x.id === id)[0];
        return p ? p.name : "A removed preset";
    }
    onOpenChanged: if (open) { error = ""; edit.running = true; } else edit.running = false

    // one answer at a time: while you drag, only the newest place is sent
    property bool busy: false
    property var next: null
    function send(q) {
        if (!edit.running) { next = q; edit.running = true; idle.restart(); return; }
        if (!open) idle.restart();
        if (busy) { next = next && next.band === undefined && q.band !== undefined ? next : q; return; }
        busy = true;
        edit.write(JSON.stringify(q) + "\n");
    }
    // from the control deck: no page is open, so let go of it a little later
    Timer { id: idle; interval: 15000; onTriggered: if (!eq.open) edit.running = false }
    function look() { if (!edit.running) lookProc.running = true; }
    // off → the first preset → … → off
    function step() {
        var ids = ["off"].concat(choices.map(p => p.id));
        send({ use: ids[(ids.indexOf(on ? st.use : "off") + 1) % ids.length] });
    }
    function took(text) {
        try { var r = JSON.parse(text); if (r.bands) st = r; error = r.ok ? "" : r.error; } catch (e) {}
    }
    Process {
        id: edit
        command: ["/usr/libexec/facet/eq.py", "edit"]
        stdinEnabled: true
        onStarted: { eq.busy = true; edit.write("{}\n"); }
        onExited: { eq.busy = false; eq.next = null; }
        stdout: SplitParser {
            onRead: line => {
                eq.busy = false;
                if (eq.next === null) { eq.took(line); return; }
                var q = eq.next;
                eq.next = null;
                eq.send(q);
            }
        }
    }
    Process {
        id: lookProc
        command: ["/usr/libexec/facet/eq.py", "status"]
        stdout: StdioCollector { onStreamFinished: eq.took(this.text) }
    }
    Component.onCompleted: lookProc.running = true
}
