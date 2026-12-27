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
    // 4.0: each kind of weather in its own soft colour (sun amber, rain blue…)
    // (plate: on the taskbar's dark end, whatever the theme)
    function tintOf(icon, plate) {
        var k = String(icon || "");
        var c = skyTint(k);
        return Theme.light && !plate ? Theme.inked(Qt.darker(c, 1.0)) : c;
    }
    function skyTint(k) {
        if (k === "clear") return "#fcd34d";
        if (k === "partly") return "#fde7a3";
        if (k === "clear-night" || k === "partly-night") return "#c7d2fe";
        if (k === "rain" || k === "drizzle") return "#7dbbff";
        if (k === "snow" || k === "sleet") return "#cfe6ff";
        if (k === "storm") return "#c4a7ff";
        return "#d5dcec";
    }
    // 4.4.1: Environment Canada's warnings for your town (facet-weather alerts), worst first
    property var alertInfo: null
    readonly property var alerts: enabled && alertInfo && Array.isArray(alertInfo.alerts) ? alertInfo.alerts : []
    // the one for the taskbar: a warning or a watch (advisories and statements are in the flyout)
    readonly property var storm: { for (var i = 0; i < alerts.length; i++) if (alerts[i].kind === "warning" || alerts[i].kind === "watch") return alerts[i]; return null; }
    // true when we should know but haven't been able to ask for an hour
    readonly property bool alertsUnknown: enabled && alertInfo !== null && alertInfo.covered === true && alertInfo.ok !== true
    function alertColor(a, plate) {
        var c = a && a.colour === "red" ? "#f43f4e" : a && a.colour === "orange" ? "#fb923c" : "#facc15";
        return Theme.light && !plate ? Theme.inked(Qt.darker(c, 1.0)) : c;
    }
    function checkAlerts() { if (enabled && !alertProc.running) alertProc.running = true; }
    Process {
        id: alertProc
        command: ["facet-weather", "alerts", "--notify"]
        stdout: StdioCollector {
            onStreamFinished: { try { var d = JSON.parse(this.text); if (d && d.alerts) w.alertInfo = d; } catch (e) { } }
        }
    }
    // 6.0: with Alloy Core running, it fetches the weather and the warnings and sends them
    Timer { interval: 10 * 60 * 1000; running: w.enabled && !Core.on; repeat: true; onTriggered: w.checkAlerts() }
    Connections {
        target: Core
        function onWeather(now) { w.took(now); }
        function onAlerts(now) { if (now && now.alerts) w.alertInfo = now; }
    }
    function took(d) {
        if (d.enabled === false) { enabled = false; data = null; return; }
        enabled = true;
        if (d.ok) data = d;          // a failed first try keeps the item hidden
    }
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
                w.took(d);
                w.checkAlerts();               // (also after a new town, or waking up)
            }
        }
    }

    // First reading a few seconds after sign-in, then every 15 minutes.
    Timer { id: later; interval: 4000; running: true; onTriggered: w.refresh(false) }
    Timer { interval: 15 * 60 * 1000; running: !Core.on; repeat: true; onTriggered: w.refresh(true) }
    // Woke from sleep: the minute timer jumps ahead, so fetch straight away.
    Timer {
        interval: 60 * 1000
        running: true
        repeat: true
        onTriggered: {
            var now = Date.now();
            if (now - w.lastTick > 5 * 60 * 1000 && !Core.on) later.restart();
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
