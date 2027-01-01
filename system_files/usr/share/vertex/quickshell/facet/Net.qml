pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "lib/logic.js" as Logic

// Network state for the shell, read from NetworkManager through facet-net.
Singleton {
    id: net

    property bool wifiEnabled: true
    property bool hasWifi: false
    property bool wired: false
    property string wiredName: ""
    property string connectivity: "unknown"
    property string activeSsid: ""
    property int activeSignal: 0
    property var networks: []
    property bool scanning: false
    property bool busy: false
    property string message: ""
    property bool messageIsError: false

    readonly property bool online: connectivity === "full" || connectivity === "limited" || connectivity === "portal"
    readonly property string icon: wired ? "network-wired-symbolic"
        : (hasWifi && wifiEnabled ? Logic.wifiIcon(activeSignal, activeSsid !== "") : "network-offline-symbolic")
    readonly property string summary: wired ? "Wired" + (wiredName ? " · " + wiredName : "")
        : (activeSsid !== "" ? activeSsid
        : (!hasWifi ? "No network adapter" : (wifiEnabled ? "Not connected" : "Wi-Fi off")))

    function refresh() {
        if (!statusProc.running) statusProc.running = true;
    }
    function scan(rescan) {
        if (scanProc.running) return;
        scanning = true;
        scanProc.command = rescan ? ["facet-net", "scan", "--rescan"] : ["facet-net", "scan"];
        scanProc.running = true;
    }
    function connectTo(ssid, password, hidden) {
        if (connectProc.running || !ssid) return;
        busy = true;
        messageIsError = false;
        message = "Connecting to " + ssid + "…";
        var cmd = ["facet-net", "connect", "--stdin-password"];
        if (hidden) cmd.push("--hidden");
        cmd.push("--", ssid);
        connectProc.secret = password || "";
        connectProc.command = cmd;
        connectProc.running = true;
    }
    function act(args) {
        if (actionProc.running) return;
        busy = true;
        actionProc.command = ["facet-net"].concat(args);
        actionProc.running = true;
    }
    function setWifi(on) { act(["radio", on ? "on" : "off"]); }
    function disconnect() { act(["disconnect"]); }
    function forget(ssid) { act(["forget", "--", ssid]); }

    function showResult(text) {
        var r = Logic.parse(text, { ok: false, message: "No answer from NetworkManager." });
        message = r.message || "";
        messageIsError = !r.ok;
        busy = false;
        refresh();
        scan(false);
    }

    Process {
        id: statusProc
        command: ["facet-net", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                var s = Logic.parse(this.text, null);
                if (!s) return;
                net.wifiEnabled = s.wifiEnabled;
                net.hasWifi = s.hasWifi;
                net.wired = s.wired;
                net.wiredName = s.wiredName || "";
                net.connectivity = s.connectivity || "unknown";
                net.activeSsid = s.activeSsid || "";
                net.activeSignal = s.activeSignal || 0;
            }
        }
    }

    Process {
        id: scanProc
        command: ["facet-net", "scan"]
        stdout: StdioCollector {
            onStreamFinished: {
                var s = Logic.parse(this.text, null);
                if (s && s.networks) net.networks = s.networks;
            }
        }
        onExited: net.scanning = false
    }

    Process {
        id: connectProc
        property string secret: ""
        stdinEnabled: true
        onStarted: {
            write(secret + "\n");
            secret = "";
        }
        stdout: StdioCollector {
            onStreamFinished: net.showResult(this.text)
        }
    }

    Process {
        id: actionProc
        stdout: StdioCollector {
            onStreamFinished: net.showResult(this.text)
        }
    }

    // Live updates: `nmcli monitor` prints a line whenever anything changes.
    Process {
        id: monitor
        running: true
        command: ["nmcli", "monitor"]
        stdout: SplitParser {
            onRead: data => settle.restart()
        }
        onExited: restartMonitor.start()
    }
    Timer {
        id: restartMonitor
        interval: 5000
        onTriggered: monitor.running = true
    }
    Timer {
        id: settle
        interval: 700
        onTriggered: net.refresh()
    }
    Timer {             // "nmcli monitor" says when something changes; this is only for how strong the Wi-Fi is
        interval: net.wired ? 300000 : 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: net.refresh()
    }
}
