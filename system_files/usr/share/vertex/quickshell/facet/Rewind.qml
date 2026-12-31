pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// 3.2: the Time machine: every game's copies, and going back to one. Alloy Core makes them and
// brings them back (build_files/alloy-core/src/saves.rs). RewindWindow.qml draws it.
Singleton {
    id: rw
    property bool open: false
    property bool ready: false
    property bool on: true                  // Core makes copies at all
    property string playing: ""
    property var games: []                  // [{id, name, here, found, copies, when, hero}] last played first
    property string said: ""                // what just happened
    property bool bad: false
    property string busy: ""                // the copy that's being brought back
    property var recent: []

    function look() { if (!proc.running) proc.running = true; }
    function ask() {
        Core.ask({ do: "points", games: recent.map(r => r.appid) }, r => {
            if (!r.ok) { rw.said = r.error || "Alloy Core isn't answering."; rw.bad = true; rw.ready = true; return; }
            rw.on = r.on;
            rw.playing = r.playing || "";
            var order = rw.recent.map(x => x.appid);
            var l = r.games.map(g => { var x = rw.recent[order.indexOf(g.id)] || {}; return Object.assign({ when: x.when || "", hero: x.hero || "", art: x.art || "" }, g); });
            l = l.filter(g => g.copies.length > 0 || (g.here && order.indexOf(g.id) >= 0));
            var at = g => { var i = order.indexOf(g.id); return i < 0 ? 999 : i; };
            // games with nothing kept yet go last
            l.sort((x, v) => (v.copies.length > 0) - (x.copies.length > 0) || at(x) - at(v));
            rw.games = l;
            rw.ready = true;
        });
    }
    function back(g, c, onlySave) {
        if (busy !== "") return;
        busy = c.copy;
        said = "";
        bad = false;
        Core.ask({ do: "saves-back", game: g.id, copy: c.copy, only: onlySave ? "save" : "all" }, r => {
            rw.busy = "";
            rw.bad = !r.ok;
            rw.said = !r.ok ? r.error : g.name + " is back to " + rw.day(c.made).replace(/^(Tonight|Today|Yesterday)$/, m => m.toLowerCase()) + ", " + rw.time(c.made)
                + (r.left > 0 ? ". " + r.left + (r.left === 1 ? " mod file" : " mod files") + " couldn't be put back" : "") + ". The newest plate is what you had before. If Steam asks, choose the files on this PC.";
            rw.ask();
        });
    }
    function keep(g, c, yes) { Core.ask({ do: "saves-keep", game: g.id, copy: c.copy, value: yes }, r => { if (!r.ok) { rw.said = r.error; rw.bad = true; } rw.ask(); }); }
    function turnOn() { Core.ask({ do: "set", key: "saves", value: true }, () => rw.ask()); }

    function day(s) {
        var d = new Date(s * 1000);
        var now = new Date();
        var days = Math.round((new Date(now.getFullYear(), now.getMonth(), now.getDate()) - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / 86400000);
        if (days <= 0) return d.getHours() >= 18 ? "Tonight" : "Today";
        if (days === 1) return "Yesterday";
        return d.toLocaleDateString(Qt.locale("en_US"), days < 7 ? "dddd" : "MMM d");
    }
    function time(s) { return new Date(s * 1000).toLocaleTimeString(Qt.locale("en_US"), Theme.timeFormat); }
    function why(c) {
        if (c.why === "Before going back") return "What you had before going back";
        if (c.why === "You asked for it") return "You made this one";
        var p = c.played;
        if (p === null || p === undefined || p < 1) return c.why;
        return (c.why === "While playing" ? "While playing, after " : "After playing for ") + (p >= 60 ? Math.floor(p / 60) + " h" + (p % 60 ? " " + (p % 60 < 10 ? "0" : "") + (p % 60) : "") : p + " min");
    }

    onOpenChanged: if (open) { Ui.closeAll(); Ui.settingsOpen = false; Scenes.open = false; Truck.open = false; said = ""; bad = false; look(); }
    Process {
        id: proc
        command: ["facet-steam-recent", "--limit", "14"]
        stdout: StdioCollector { onStreamFinished: { try { rw.recent = JSON.parse(this.text); } catch (e) {} rw.ask(); } }
    }
    Connections { target: Core; function onCopiesChanged() { if (rw.open && rw.busy === "") rw.ask(); } }
    IpcHandler {
        target: "timemachine"
        function toggle(): void { rw.open = !rw.open; }
        function open(): void { rw.open = true; }
        function close(): void { rw.open = false; }
    }
}
