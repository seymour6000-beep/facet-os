pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "lib/logic.js" as Logic

// Monitors: size, refresh rate and scale (through facet-display / kscreen-doctor).
Singleton {
    id: disp

    property var outputs: []
    property bool busy: false
    property string message: ""

    function refresh() {
        if (!listProc.running) listProc.running = true;
    }
    function run(args) {
        if (actProc.running) return;
        busy = true;
        message = "";
        actProc.command = ["facet-display"].concat(args);
        actProc.running = true;
    }
    function setScale(name, value) { run(["scale", "--", name, String(value)]); }
    function setMode(name, id) { run(["mode", "--", name, String(id)]); }
    function auto() { run(["auto"]); }
    function setHdr(name, on) { run(["hdr", "--", name, on ? "on" : "off"]); }

    Process {
        id: listProc
        command: ["facet-display", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                var r = Logic.parse(this.text, null);
                if (r && r.outputs) disp.outputs = r.outputs.filter(o => o.enabled);
            }
        }
    }
    Process {
        id: actProc
        stdout: StdioCollector {
            onStreamFinished: {
                var r = Logic.parse(this.text, { ok: false, message: "No answer from the display service." });
                disp.message = r.message || "";
                disp.busy = false;
                disp.refresh();
            }
        }
    }

    // Monitors plugged in or out: Quickshell's screen list changes.
    Connections {
        target: Quickshell
        function onScreensChanged() { hotplug.restart(); }
    }
    Timer {
        id: hotplug
        interval: 2500
        // New monitor: give it the sharpest settings once, then refresh the list.
        onTriggered: { Quickshell.execDetached(["facet-display", "auto", "--only-new"]); disp.refresh(); }
    }
    Component.onCompleted: refresh()
}
