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
    property string moving: ""            // "Alloy" or "Vertex": what's downloaded is the other system
    readonly property string readyName: (moving || "Vertex") + " OS"
    property bool popup: false            // facet-update decides (once per version, not during games)
    property bool autoOn: true
    property bool busy: false             // a download is running (ours or the automatic one)
    property bool working: false          // a button action is running
    property bool downloading: false      // our Download button is running (1.3.3)
    property real progress: -1            // 0..1 while downloading, -1 = not known yet
    property string progressText: ""
    property string message: ""
    property bool messageIsError: false
    property string notes: ""             // release notes being shown
    property string notesVersion: ""

    property string offerVersion: ""      // 6.4.0: Alloy is out ("Upgrade to Alloy 1.0.0")
    property bool offerPopup: false
    readonly property bool offered: offerVersion !== "" && moving === ""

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
        downloading = action === "download" || action === "everything" || action === "alloy";
        progress = -1;
        progressText = "";
        message = action === "check" ? "Checking…"
                : action === "download" || action === "everything" ? "Downloading… This can take a few minutes."
                : action === "alloy" ? "Downloading Alloy… This can take a while: it's a whole system."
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
    function offerLater() {
        offerPopup = false;
        if (offerVersion !== "") Quickshell.execDetached(["facet-update", "offer-later", offerVersion]);
    }
    function showAlloy() {
        notes = "";
        notesVersion = "Alloy " + offerVersion;
        whatsNewOpen = false;
        notesProc.running = false;
        notesProc.command = ["facet-update", "offer-notes"];
        notesProc.running = true;
    }
    function loadNotes(version) {
        notesVersion = version || "";
        notesProc.command = ["facet-update", "notes"].concat(version ? [version] : []);
        notesProc.running = true;
    }
    // 1.7.0: everything new from the version you're on up to the new one.
    property bool whatsNewOpen: false
    function showWhatsNew() {
        var v = ready ? stagedVersion : (canDownload ? availableVersion : "");
        notes = "";
        notesVersion = v;
        whatsNewOpen = true;
        if (notesProc.running) notesProc.running = false;
        notesProc.command = ["facet-update", "whatsnew"].concat(v ? [v] : []);
        notesProc.running = true;
    }

    // 1.3.3: read the newest progress line while downloading.
    function readProgress(line) {
        var r = Logic.parse(line, null);
        if (!r) return;
        var done = -1;
        if (r.bytesTotal > 0) {
            done = r.bytes / r.bytesTotal;
            progressText = Math.round(r.bytes / 1048576) + " of " + Math.round(r.bytesTotal / 1048576) + " MB";
        } else if (r.stepsTotal > 0) {
            done = r.steps / r.stepsTotal;
            progressText = r.description || "";
        }
        if (done >= 0) progress = Math.max(0, Math.min(1, done));
    }
    Timer {
        interval: 1000
        repeat: true
        running: upd.downloading && upd.working
        onTriggered: if (!progProc.running) progProc.running = true
    }
    Process {
        id: progProc
        command: ["tail", "-n", "1", "/run/facet/update-progress.jsonl"]
        stdout: StdioCollector {
            onStreamFinished: upd.readProgress(this.text)
        }
    }

    Process {
        id: statusProc
        command: ["facet-update", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                var r = Logic.parse(this.text, null);
                if (!r) return;
                upd.stagedVersion = r.staged || "";
                upd.moving = r.moving || "";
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
        id: offerProc
        command: ["facet-update", "offer"]
        stdout: StdioCollector {
            onStreamFinished: {
                var r = Logic.parse(this.text, null);
                if (!r || !r.ok) return;
                upd.offerVersion = r.offer === true ? (r.version || "") : "";
                upd.offerPopup = r.popup === true;
            }
        }
    }
    Timer {
        // Alloy: a minute after sign-in, then every 30 minutes
        property bool first: true
        interval: first ? 60 * 1000 : 30 * 60 * 1000
        running: true
        repeat: true
        onTriggered: { first = false; if (!offerProc.running && !upd.working) offerProc.running = true; }
    }
    Process {
        id: actProc
        stdout: StdioCollector {
            onStreamFinished: {
                var r = Logic.parse(this.text, { ok: false, message: "Something went wrong. Please try again." });
                upd.working = false;
                if (upd.downloading && r.ok === true) upd.progress = 1;
                upd.downloading = false;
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
    // ask the server every 5 minutes when automatic updates are off (1.6.5; with
    // them on, facet-update-watch.timer downloads new updates every 5 minutes).
    Timer {
        interval: 5 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: false
        onTriggered: upd.refresh()
    }
    Timer {
        interval: 5 * 60 * 1000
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
