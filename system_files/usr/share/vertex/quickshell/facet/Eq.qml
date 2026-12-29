pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// 6.1: the equalizer (eq.py), for Settings > Equalizer and the control deck. `open` keeps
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
    property var next: []
    function send(q) {
        if (!edit.running) { next = [q]; edit.running = true; idle.restart(); return; }
        if (!open) idle.restart();
        if (busy) { next = next.filter(x => what(x) !== what(q)).concat([q]); return; }
        busy = true;
        edit.write(JSON.stringify(q) + "\n");
    }
    // the newest place of each slider is all that matters
    function what(q) { return Object.keys(q).filter(k => k !== "gain").map(k => k === "band" || k === "tone" ? k + q[k] : k).join(); }
    // from the control deck: no page is open, so let go of it a little later
    Timer { id: idle; interval: 15000; onTriggered: if (!eq.open) edit.running = false }
    function look() { if (!edit.running) lookProc.running = true; }
    function took(text) {
        try { var r = JSON.parse(text); if (r.bands) st = r; error = r.ok ? "" : r.error; } catch (e) {}
    }
    Process {
        id: edit
        command: ["/usr/libexec/facet/eq.py", "edit"]
        stdinEnabled: true
        onStarted: { eq.busy = true; edit.write("{}\n"); }
        onExited: { eq.busy = false; eq.next = []; }
        stdout: SplitParser {
            onRead: line => {
                eq.busy = false;
                if (eq.next.length === 0) { eq.took(line); return; }
                var q = eq.next[0];
                eq.next = eq.next.slice(1);
                eq.send(q);
            }
        }
    }
    Process {
        id: lookProc
        command: ["/usr/libexec/facet/eq.py", "status"]
        stdout: StdioCollector { onStreamFinished: eq.took(this.text) }
    }

    // 2.1: finding your headphones among some 6000 (eq.py phones)
    property var found: null                 // null: not looked yet
    property bool finding: false
    property string findError: ""
    function find(words) { ask(["find", words]); }
    function usePhones(id) { ask(["use", id]); }
    function ask(a) {
        if (finding || a[1].trim() === "") return;
        finding = true; findError = "";
        phonesProc.command = ["/usr/libexec/facet/eq.py", "phones"].concat(a);
        phonesProc.running = true;
    }
    function heard(text) {
        finding = false;
        try {
            var r = JSON.parse(text);
            if (!r.ok) findError = r.error;
            else if (r.found) found = r.found;
            else { st = r; found = null; }
        } catch (e) { findError = "That didn't work. Try again."; }
    }
    Process { id: phonesProc; stdout: StdioCollector { onStreamFinished: eq.heard(this.text) } }

    // 2.1: what's playing, band by band (0..1), only while the page shows it
    property var levels: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    Process {
        id: meter
        running: eq.open && eq.ready
        command: ["/usr/libexec/facet/eq.py", "meter"]
        onExited: eq.levels = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
        stdout: SplitParser {
            // up at once, down a little slower
            onRead: line => { try { var n = JSON.parse(line); eq.levels = n.map((v, i) => Math.max(v, eq.levels[i] - 0.07)); } catch (e) {} }
        }
    }
    function remeter() { if (meter.running) { meter.running = false; again.restart(); } }       // other speakers
    Timer { id: again; interval: 700; onTriggered: meter.running = Qt.binding(() => eq.open && eq.ready) }
    Component.onCompleted: lookProc.running = true
}
