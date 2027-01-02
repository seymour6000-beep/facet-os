pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "lib/logic.js" as Logic

// Updates of Alloy (through facet-update): what's installed, what's out (3.7: optional, you choose),
// what's downloaded and waiting for a restart, and the pop-up.
Singleton {
    id: upd

    property string stagedVersion: ""     // downloaded, used after the next restart
    property string availableVersion: ""  // a newer one is out (3.7: optional, until you choose it)
    property real availableSize: 0        // what it takes to download it, in bytes (0 = not known)
    property bool skipped: false          // you pressed "Skip this version" for it
    property bool held: false             // it's the version you went back from
    property string moving: ""            // "Alloy" or "Vertex": what's downloaded is the other system
    readonly property string readyName: moving === "Vertex" || moving === "Alloy" ? moving + " OS" : Logic.osName(stagedVersion)
    property var other: ({})              // the sister system, once it's online: { name, version, size }
    property bool going: false            // it's the sister system that is downloading
    property bool popup: false            // facet-update decides (once per version, not during games)
    property bool autoOn: false           // download new versions by themselves
    property bool busy: false             // a download is running (ours or the automatic one)
    property bool working: false          // a button action is running
    property bool downloading: false      // our Download button is running (1.3.3)
    property real progress: -1            // 0..1 while downloading, -1 = not known yet
    property string progressText: ""
    property string message: ""
    property bool messageIsError: false
    property string notes: ""             // release notes being shown
    property string notesVersion: ""

    readonly property bool ready: stagedVersion !== ""
    readonly property bool canDownload: availableVersion !== "" && !ready
    readonly property bool offered: canDownload && !skipped && !held     // worth an arrow on the taskbar
    readonly property bool canStop: downloading && phase !== "install" && !stopping
    property string phase: ""             // download, again (the connection dropped), install
    property bool stopping: false

    function refresh() {
        if (!statusProc.running) statusProc.running = true;
    }
    function checkServer() {
        if (!availProc.running) availProc.running = true;
    }
    function act(action) {
        if (actProc.running) return;
        working = true;
        stopping = false;
        downloading = action === "download" || action === "everything" || action === "vertex" || action === "other";
        going = action === "other";
        progress = -1;
        progressText = "";
        phase = "";
        message = action === "check" ? "Checking…"
                : action === "download" || action === "everything" ? "You can keep using your PC."
                : action === "vertex" ? "Downloading Vertex… This can take a while: it's a whole system."
                : action === "other" ? "You can keep using your PC. Nothing changes until you restart."
                : action === "apps" ? "Updating apps…" : "One moment…";
        messageIsError = false;
        actProc.command = ["facet-update", action];
        actProc.running = true;
    }
    function stop() {
        if (!canStop) return;
        stopping = true;
        message = "Stopping…";
        stopProc.running = true;      // not execDetached: pkexec refuses someone whose parent has gone
    }
    function skip() {
        if (availableVersion === "") return;
        skipped = true;
        popup = false;
        message = "";
        Quickshell.execDetached(["facet-update", "skip", availableVersion]);
    }
    function sizeText(n) {
        return n <= 0 ? "" : n >= 1e9 ? (n / 1e9).toFixed(1) + " GB" : Math.max(1, Math.round(n / 1e6)) + " MB";
    }
    function timeText(s) {
        return s < 0 ? "" : s < 50 ? "less than a minute left" : s < 90 ? "about a minute left" : s < 5400 ? "about " + Math.round(s / 60) + " minutes left"
             : "about " + Math.round(s / 3600) + " hours left";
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

    // 3.7: the engine writes down what it's doing, once a second while it downloads, and the newest
    // version when it has asked the server. The shell only reads; no program is started for it.
    function readProgress(text) {
        var r = Logic.parse(text, null);
        if (!r) return;
        phase = r.phase || "";
        if (phase === "again") {
            progress = -1;
            progressText = "The connection dropped. Trying again…";
        } else if (r.total > 0) {
            progress = Math.max(0, Math.min(1, r.done / r.total));
            progressText = phase === "install" ? "Getting it ready to install"
                : [Math.round(r.done / 1e6) + " of " + sizeText(r.total), r.speed > 0 ? sizeText(r.speed) + "/s" : "", timeText(r.left)].filter(x => x !== "").join("  ·  ");
        }
    }
    FileView {
        id: progressFile
        path: "/run/facet/update-progress.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: upd.readProgress(text())
        onLoadFailed: if (!upd.downloading) { upd.progress = -1; upd.progressText = ""; upd.phase = ""; }
    }
    FileView {
        path: "/run/facet/update.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            var r = Logic.parse(text(), null);
            if (r && r.downloading === true) progressFile.reload();
            later1.restart();
        }
    }
    Timer { id: later1; interval: 300; onTriggered: upd.refresh() }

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
                upd.availableVersion = r.available || "";
                upd.availableSize = r.size || 0;
                upd.other = r.other && r.other.name ? r.other : ({});
                upd.skipped = r.skipped === true;
                upd.held = r.held === true;
            }
        }
    }
    Process {
        id: availProc
        command: ["facet-update", "available"]
        stdout: StdioCollector {
            onStreamFinished: {
                upd.refresh();
            }
        }
    }
    Process {
        id: actProc
        stdout: StdioCollector {
            onStreamFinished: {
                var r = Logic.parse(this.text, { ok: false, message: "Something went wrong. Please try again." });
                upd.working = false;
                if (upd.downloading && r.ok === true) upd.progress = 1;
                upd.downloading = false;
                upd.going = false;
                upd.message = r.message || "";
                upd.messageIsError = r.ok !== true && r.code !== "stopped";
                upd.stopping = false;
                upd.phase = "";
                upd.refresh();
            }
        }
    }
    Process { id: stopProc; command: ["facet-update", "stop"] }
    Process {
        id: notesProc
        stdout: StdioCollector {
            onStreamFinished: upd.notes = this.text
        }
    }

    // Once in a while anyway: "Later" runs out, a game ends.
    Timer {
        interval: 5 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: false
        onTriggered: upd.refresh()
    }
    Timer {
        // First look shortly after sign-in.
        interval: 45 * 1000
        running: true
        onTriggered: upd.refresh()
    }
}
