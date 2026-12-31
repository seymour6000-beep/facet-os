pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// 3.1: the logbook for American Truck Simulator (and Euro Truck Simulator 2). A small add-on
// in the game's folder writes down every delivery (truck.py, build_files/alloy-truck); this
// reads them and opens the Logbook when you quit the game after delivering something.
// Nothing here runs while you drive.
Singleton {
    id: truck
    property bool open: false               // the window is up (Logbook.qml)
    property var book: null                 // what truck.py says
    property bool busy: false
    property string error: ""
    readonly property bool on: book !== null && book.on === true
    readonly property var game: book && book.games.length > 0 ? book.games[0] : null
    function isTruck(appid) { return appid === "270880" || appid === "227300"; }
    function start() { if (game) { open = false; Ui.run(["facet-open", "steam", "steam://rungameid/" + game.appid]); } }
    function look() { if (!proc.running) proc.running = true; }
    function turn(yes) { if (busy) return; busy = true; error = ""; turner.command = ["/usr/libexec/facet/truck.py", yes ? "on" : "off"]; turner.running = true; }

    property int seen: -1                   // how many trips there were when the game started
    readonly property bool playing: Core.st !== null && Core.st.gaming === true
    onPlayingChanged: {
        if (playing) return;
        after.restart();
    }
    // (the game writes the last delivery down before it's gone)
    Timer { id: after; interval: 1500; onTriggered: { proc.pop = true; truck.look(); } }
    Component.onCompleted: look()
    Process {
        id: proc
        property bool pop: false
        command: ["/usr/libexec/facet/truck.py", "book"]
        stdout: StdioCollector {
            onStreamFinished: {
                var b = null;
                try { b = JSON.parse(this.text); } catch (e) { return; }
                var more = truck.seen >= 0 && b.count > truck.seen;
                truck.book = b;
                truck.seen = b.count;
                // you're back at the desktop with something delivered: show it
                if (proc.pop && more && !truck.playing) truck.open = true;
                proc.pop = false;
            }
        }
    }
    Process {
        id: turner
        stderr: StdioCollector { id: turnerSays }
        onExited: code => { truck.busy = false; truck.error = code === 0 ? "" : (String(turnerSays.text).trim() || "That didn't work."); truck.look(); }
    }

    // ── 3.3: the dashboard on a tablet: a page on your home network while this is on ──
    property bool dash: false
    property string dashAt: ""              // its address
    function setDash(yes) { dash = yes; dashFile.setText(yes ? "on\n" : "off\n"); if (yes) where.running = true; }
    FileView {
        id: dashFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/facet/truck-dash"
        printErrors: false
        onLoaded: { truck.dash = text().trim() === "on"; if (truck.dash) where.running = true; }
    }
    Process { id: dashProc; running: truck.dash; command: ["/usr/libexec/facet/dash.py", "serve"]; onExited: if (truck.dash) dashAgain.restart() }
    Timer { id: dashAgain; interval: 15000; onTriggered: dashProc.running = Qt.binding(() => truck.dash) }
    Process { id: where; command: ["/usr/libexec/facet/dash.py", "where"]; stdout: StdioCollector { onStreamFinished: { try { truck.dashAt = JSON.parse(this.text).address.replace("http://", ""); } catch (e) {} } } }

    // ── words ──
    function money(t) { return t.money + String(Math.round(t.pay)).replace(/\B(?=(\d{3})+(?!\d))/g, ","); }
    function many(n) { return String(Math.round(n)).replace(/\B(?=(\d{3})+(?!\d))/g, ","); }
    function time(m) { return m >= 60 ? Math.floor(m / 60) + " h " + (m % 60 < 10 ? "0" : "") + (m % 60) : m + " min"; }
    function day(s) {
        var d = new Date(s * 1000);
        var now = new Date();
        var days = Math.round((new Date(now.getFullYear(), now.getMonth(), now.getDate()) - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / 86400000);
        if (days <= 0) return d.getHours() >= 18 ? "tonight" : "today";
        if (days === 1) return "yesterday";
        return days < 7 ? d.toLocaleDateString(Qt.locale("en_US"), "dddd") : d.toLocaleDateString(Qt.locale("en_US"), "MMMM d");
    }
    function what(t) { return many(t.weight) + (t.miles ? " lb" : " t") + (t.cargo !== "" ? " of " + t.cargo : "") + ", " + (t.damage < 0.1 ? "no damage" : t.damage + "% damaged"); }
    function fuel(t) {
        if (t.fuel === null) return "";
        var w = book.week[t.game];
        return t.fuel + (t.miles ? " miles to the gallon" : " L per 100 km") + (w && w.best && w.best[1] === t.id && w.trips > 1 ? ", your best this week" : "");
    }
    // a picture for the place, the same one every time
    function picture(t) {
        var l = ["redrock", "dunes", "nighthaul", "firstlight"], n = 0, s = t ? t.to : "";
        for (var i = 0; i < s.length; i++) n = (n * 31 + s.charCodeAt(i)) % 9973;
        return l[n % l.length];
    }

    onOpenChanged: if (open) { Ui.closeAll(); Ui.settingsOpen = false; Scenes.open = false; error = ""; look(); if (dash) where.running = true; }
    IpcHandler {
        target: "logbook"
        function toggle(): void { truck.open = !truck.open; }
        function open(): void { truck.open = true; }
        function close(): void { truck.open = false; }
        function dash(on: string): void { truck.setDash(on === "on"); }
    }
}
