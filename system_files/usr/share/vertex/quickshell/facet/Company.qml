pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// 3.3: your Software Inc. company on the desktop. A small add-on in the game says how it's
// doing once a month (company.py); CompanyWindow.qml shows it. Nothing runs while you play.
Singleton {
    id: co
    property bool open: false
    property var book: null
    property bool busy: false
    property string error: ""
    readonly property var it: book ? book.company : null
    readonly property bool on: book !== null && book.on === true
    readonly property bool here: book !== null && book.installed === true
    function look() { if (!proc.running) proc.running = true; }
    function turn(yes) { if (busy) return; busy = true; error = ""; turner.command = ["/usr/libexec/facet/company.py", yes ? "on" : "off"]; turner.running = true; }
    function start() { open = false; Ui.run(["facet-open", "steam", "steam://rungameid/362620"]); }
    readonly property bool playing: Core.st !== null && Core.st.gaming === true
    onPlayingChanged: if (!playing) after.restart()
    Timer { id: after; interval: 2500; onTriggered: co.look() }
    Component.onCompleted: look()
    Process {
        id: proc
        command: ["/usr/libexec/facet/company.py", "book"]
        stdout: StdioCollector { onStreamFinished: { try { co.book = JSON.parse(this.text); } catch (e) {} } }
    }
    Process {
        id: turner
        stderr: StdioCollector { id: says }
        onExited: code => { co.busy = false; co.error = code === 0 ? "" : (String(says.text).trim() || "That didn't work."); co.look(); }
    }
    function many(n) { return (n < 0 ? "-" : "") + String(Math.abs(Math.round(n))).replace(/\B(?=(\d{3})+(?!\d))/g, ","); }
    function money(n) { return (n < 0 ? "-$" : "$") + many(Math.abs(n)); }
    onOpenChanged: if (open) { Ui.closeAll(); Ui.settingsOpen = false; Scenes.open = false; error = ""; look(); }
    IpcHandler {
        target: "company"
        function toggle(): void { co.open = !co.open; }
        function open(): void { co.open = true; }
        function close(): void { co.open = false; }
    }
}
