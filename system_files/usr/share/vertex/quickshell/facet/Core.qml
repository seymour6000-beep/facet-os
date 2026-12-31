pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// 6.0: the shell's line to Alloy Core (alloy-core.service). One socket stays open;
// Core sends its state whenever it changes, and the weather and warnings when it has them.
// `on` is false when Core isn't there; then the shell asks for things itself, as before 6.0.
Singleton {
    id: core

    readonly property bool possible: Quickshell.env("VERTEX_COMPOSITOR") === "niri" && Quickshell.env("FACET_LIVE") !== "1"
    readonly property bool on: sock.connected && st !== null
    property var st: null
    readonly property var parts: st && st.parts ? st.parts : []
    readonly property var log: st && st.log ? st.log : []
    readonly property var rules: st && st.rules ? st.rules : []
    readonly property var games: st && st.games ? st.games : ({})
    readonly property var check: st && st.check ? st.check : null
    signal weather(var now)
    signal alerts(var now)
    signal undoChanged()
    signal copiesChanged()                 // 3.2: a game's saves were just copied

    property int lastId: 0
    property var waiting: ({})          // id: what to do with the answer

    // ask({do: "games"}, r => …): the answer is an object with `ok`, and `error` when it didn't work
    function ask(q, then) {
        if (!sock.connected) { if (then) then({ ok: false, error: "Alloy Core isn't running." }); return; }
        lastId += 1;
        q.id = lastId;
        if (then) waiting[lastId] = then;
        sock.write(JSON.stringify(q) + "\n");
        sock.flush();
    }
    function heard(line) {
        var m = null;
        try { m = JSON.parse(line); } catch (e) { return; }
        if (m.event === "state") st = m;
        else if (m.event === "weather") weather(m.now);
        else if (m.event === "alerts") alerts(m.now);
        else if (m.event === "undo") undoChanged();
        else if (m.event === "copies") copiesChanged();
        else if (m.id && waiting[m.id]) { var f = waiting[m.id]; delete waiting[m.id]; f(m); }
    }
    function gone() {
        st = null;
        var w = waiting;
        waiting = ({});
        for (var k in w) w[k]({ ok: false, error: "Alloy Core stopped before it answered." });
    }

    Socket {
        id: sock
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/alloy/core.sock"
        connected: core.possible
        parser: SplitParser { onRead: line => core.heard(line) }
        onConnectionStateChanged: {
            if (sock.connected) { sock.write('{"do": "watch"}\n'); sock.flush(); }
            else core.gone();
        }
    }
    // it may start after the shell, or start again
    Timer {
        interval: 5000
        running: core.possible && !sock.connected
        repeat: true
        onTriggered: { sock.connected = false; sock.connected = true; }
    }
}
