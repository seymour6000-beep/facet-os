pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Weather on the taskbar (1.6.0). facet-weather does the fetching and caching;
// this asks it every 15 minutes, and again right after the PC wakes up.
Singleton {
    id: w

    property var data: null
    property bool enabled: true
    readonly property bool has: data !== null && data.ok === true
    readonly property bool stale: has && data.stale === true
    readonly property string unitMark: has && data.unit === "f" ? "°F" : "°C"
    readonly property string updatedText: has ? Qt.formatDateTime(new Date(data.updated * 1000), Theme.timeFormat) : ""
    property real lastTick: Date.now()

    function refresh(force) {
        if (fetcher.running) return;
        fetcher.command = force ? ["facet-weather", "now", "--force"] : ["facet-weather", "now"];
        fetcher.running = true;
    }
    function setEnabled(on) {
        enabled = on;
        if (!on) Ui.weatherOpen = false;
        Quickshell.execDetached(["facet-weather", "set", "enabled", on ? "on" : "off"]);
        if (on) later.restart();
    }

    Process {
        id: fetcher
        stdout: StdioCollector {
            onStreamFinished: {
                var d = null;
                try { d = JSON.parse(this.text); } catch (e) { d = null; }
                if (!d) return;
                if (d.enabled === false) { w.enabled = false; w.data = null; return; }
                w.enabled = true;
                if (d.ok) w.data = d;          // a failed first try keeps the item hidden
            }
        }
    }

    // First reading a few seconds after sign-in, then every 15 minutes.
    Timer { id: later; interval: 4000; running: true; onTriggered: w.refresh(false) }
    Timer { interval: 15 * 60 * 1000; running: true; repeat: true; onTriggered: w.refresh(true) }
    // Woke from sleep: the minute timer jumps ahead, so fetch straight away.
    Timer {
        interval: 60 * 1000
        running: true
        repeat: true
        onTriggered: {
            var now = Date.now();
            if (now - w.lastTick > 5 * 60 * 1000) later.restart();
            w.lastTick = now;
        }
    }

    IpcHandler {
        target: "weather"
        function open(): void { Ui.closeAll(); Ui.weatherOpen = true; w.refresh(false); }
        function close(): void { Ui.weatherOpen = false; }
        function refresh(): void { w.refresh(true); }
    }
}
