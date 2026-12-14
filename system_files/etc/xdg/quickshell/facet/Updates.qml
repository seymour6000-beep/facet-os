pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "lib/logic.js" as Logic

// Facet OS updates (through facet-update): what's installed, what's downloaded
// and waiting for a restart, and the "update ready" pop-up.
Singleton {
    id: upd

    property string stagedVersion: ""     // downloaded, used after the next restart
    property string availableVersion: ""  // on the update server (when checked)
    property bool popup: false            // facet-update decides (once per version, not during games)
    property bool autoOn: true
    property bool busy: false             // a download is running (ours or the automatic one)
    property bool working: false          // a button action is running
    property string message: ""
    property bool messageIsError: false
    property string notes: ""             // release notes being shown
    property string notesVersion: ""

    readonly property bool ready: stagedVersion !== ""
    readonly property bool canDownload: availableVersion !== "" && !ready

    function refresh() {
        if (!statusProc.running) statusProc.running = true;
    }
    function checkServer() {
        if (!availProc.running) availProc.running = true;
    }
    function act(action) {
        if (actProc.running) return;
        working = true;
        message = action === "check" ? "Checking…"
                : action === "download" || action === "everything" ? "Downloading… This can take a few minutes."
                : action === "apps" ? "Updating apps…" : "One moment…";
        messageIsError = false;
        actProc.command = ["facet-update", action];
        actProc.running = true;
    }
    function later() {
        var v = stagedVersion !== "" ? stagedVersion : availableVersion;
        popup = false;
        if (v !== "") Quickshell.execDetached(["facet-update", "later", v]);
    }
    function loadNotes(version) {
        notesVersion = version || "";
        notesProc.command = ["facet-update", "notes"].concat(version ? [version] : []);
        notesProc.running = true;
    }

    Process {
        id: statusProc
        command: ["facet-update", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                var r = Logic.parse(this.text, null);
                if (!r) return;
                upd.stagedVersion = r.staged || "";
                upd.autoOn = r.auto === true;
                upd.busy = r.busy === true;
                upd.popup = r.popup === true;
                if (upd.ready) upd.availableVersion = "";
            }
        }
    }
    Process {
        id: availProc
        command: ["facet-update", "available"]
        stdout: StdioCollector {
            onStreamFinished: {
                var r = Logic.parse(this.text, null);
                if (!r || !r.ok) return;
                upd.availableVersion = r.newer === true ? (r.version || "") : "";
                if (r.popup === true && !upd.autoOn) upd.popup = true;
            }
        }
    }
    Process {
        id: actProc
        stdout: StdioCollector {
            onStreamFinished: {
                var r = Logic.parse(this.text, { ok: false, message: "Something went wrong. Please try again." });
                upd.working = false;
                upd.message = r.message || "";
                upd.messageIsError = r.ok !== true;
                upd.refresh();
                upd.checkServer();
            }
        }
    }
    Process {
        id: notesProc
        stdout: StdioCollector {
            onStreamFinished: upd.notes = this.text
        }
    }

    // Look for a downloaded update every 5 minutes (cheap, no internet needed);
    // ask the server hourly when automatic updates are off.
    Timer {
        interval: 5 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: false
        onTriggered: upd.refresh()
    }
    Timer {
        interval: 60 * 60 * 1000
        running: !upd.autoOn
        repeat: true
        onTriggered: upd.checkServer()
    }
    Timer {
        // First look shortly after sign-in.
        interval: 45 * 1000
        running: true
        onTriggered: upd.refresh()
    }
}
