pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "lib/logic.js" as Logic

// Security status (firewall, virus scanner, Secure Boot, encryption) via facet-security.
Singleton {
    id: sec

    property var status: null
    property bool scanning: false
    property bool busy: false
    property string message: ""

    readonly property bool protectedOk: status !== null && status.issues.length === 0
    readonly property string summary: status === null ? "Checking…" : status.summary

    function refresh() {
        if (!statusProc.running) statusProc.running = true;
    }
    function scan(home) {
        if (scanProc.running) return;
        scanning = true;
        message = home ? "Scanning your home folder… this can take a while." : "Scanning Downloads…";
        scanProc.command = home ? ["facet-scan", "--json", "--home"] : ["facet-scan", "--json"];
        scanProc.running = true;
    }
    function setHosting(on) {
        if (actProc.running) return;
        busy = true;
        actProc.command = ["facet-security", "hosting", on ? "on" : "off"];
        actProc.running = true;
    }

    Process {
        id: statusProc
        command: ["facet-security", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                var r = Logic.parse(this.text, null);
                if (r && r.ok) sec.status = r;
            }
        }
    }
    Process {
        id: scanProc
        stdout: StdioCollector {
            onStreamFinished: {
                var r = Logic.parse(this.text, { ok: false, message: "The scan didn't report back." });
                sec.message = r.message || "";
                sec.scanning = false;
                sec.refresh();
            }
        }
    }
    Process {
        id: actProc
        stdout: StdioCollector {
            onStreamFinished: {
                var r = Logic.parse(this.text, { ok: false, message: "No answer." });
                sec.message = r.message || "";
                sec.busy = false;
                sec.refresh();
            }
        }
    }
    Timer {
        interval: 600000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: sec.refresh()
    }
}
