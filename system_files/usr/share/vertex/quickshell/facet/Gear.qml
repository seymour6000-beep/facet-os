pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// 6.2: the Corsair mouse and keyboard (gear.py), for Settings > Corsair, rules and games.
// `open` keeps gear.py answering while the page is showing, so changes are seen at once.
Singleton {
    id: gear
    property var st: null                    // gear.py status
    property bool open: false
    property string error: ""
    readonly property bool any: st !== null && st.plugged.length > 0
    readonly property bool on: any && st.use
    readonly property var effects: st ? st.effects : []
    onOpenChanged: if (open) { error = ""; edit.running = true; } else edit.running = false

    // what a game or a rule can pick, and its name
    readonly property var picks: [{ id: "off", name: "Off" }, { id: "accent", name: "My accent" }, { id: "#ff0000", name: "Red" }, { id: "#ff5a00", name: "Orange" }, { id: "#00ff3c", name: "Green" },
        { id: "#00c8ff", name: "Light blue" }, { id: "#0040ff", name: "Blue" }, { id: "#9000ff", name: "Purple" }, { id: "#ffffff", name: "White" }, { id: "rainbow", name: "Rainbow" }]
    readonly property var dpis: [400, 800, 1200, 1600, 2400, 3200, 4800, 6400]
    function pickName(id) {
        if (id === "mine") return "My own";
        var p = picks.concat(effects).filter(x => x.id === id)[0];
        return p ? p.name : id;
    }

    // one answer at a time. Requests wait in line; a newer drag of the same thing replaces the older one
    property bool busy: false
    property var line: []
    property var then: null
    function send(q, done) {
        var kind = Object.keys(q).join() + (q.lights ? Object.keys(q.lights).join() : q.set ? Object.keys(q.set).join() : "");
        var l = line.slice();
        if (done === undefined && l.length > 0 && l[l.length - 1].kind === kind && (q.lights || q.set)) l.pop();
        l.push({ q: q, kind: kind, done: done || null });
        line = l;
        if (edit.running) flow(); else edit.running = true;
    }
    function flow() {
        if (busy || line.length === 0) return;
        var n = line[0];
        line = line.slice(1);
        busy = true;
        then = n.done;
        edit.write(JSON.stringify(n.q) + "\n");
    }
    function look() { if (!edit.running) lookProc.running = true; }
    function took(text, answer) {
        try {
            var r = JSON.parse(text);
            if (line.length === 0 || answer) st = r;
            error = r.ok ? "" : r.error;
            return r;
        } catch (e) { return null; }
    }
    Process {
        id: edit
        command: ["/usr/libexec/facet/gear.py", "edit"]
        stdinEnabled: true
        onStarted: { gear.busy = false; gear.send({}); }
        onExited: { gear.busy = false; gear.line = []; gear.then = null; }
        stdout: SplitParser {
            onRead: text => {
                var done = gear.then, r = gear.took(text, done !== null);
                gear.busy = false;
                gear.then = null;
                if (done && r) done(r);
                gear.flow();
            }
        }
    }
    // battery, DPI step and what's plugged in, while you look
    Timer { interval: 700; repeat: true; running: gear.open && edit.running; onTriggered: if (!gear.busy && gear.line.length === 0) gear.send({}) }
    Process {
        id: lookProc
        command: ["/usr/libexec/facet/gear.py", "status"]
        stdout: StdioCollector { onStreamFinished: gear.took(this.text, false) }
    }

    // "Match my accent": the accent that's showing, holidays too (red at Christmas)
    readonly property string accent: String(Theme.pal.a).toLowerCase()
    function tellAccent() { if (/^#[0-9a-f]{6}$/.test(accent)) { sayProc.command = ["/usr/libexec/facet/gear.py", "accent", accent]; sayProc.running = true; } }
    onAccentChanged: again.restart()
    Timer { id: again; interval: 300; onTriggered: if (sayProc.running) restart(); else gear.tellAccent() }
    Process { id: sayProc }
    Component.onCompleted: { lookProc.running = true; again.restart(); }
}
