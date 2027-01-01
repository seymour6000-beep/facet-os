pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// 3.4: your Ford, straight from Ford (ford.py, no server in between). It only reads: Alloy can't
// lock or start it. CarWindow.qml is the window, and the Live desktop has a plate.
Singleton {
    id: root
    property bool open: false
    property bool known: false              // ford.py has said something
    property bool linked: false
    property bool signin: false             // Ford wants you to sign in again (about once a year)
    property string error: ""
    property var it: null                   // the car, as Ford last told it
    readonly property bool here: linked && it !== null
    onHereChanged: if (here) Live.offer("car")

    function levelOf(c) { return c.fuel !== null ? c.fuel : c.charge; }
    function many(n) { return String(Math.round(n)).replace(/\B(?=(\d{3})+(?!\d))/g, ","); }
    function rangeOf(c) { return c.range === null ? "" : many(c.range) + " " + c.rangeUnit; }
    // what needs you, the worst first ("" when it's all fine)
    function needs(c) {
        var low = c.tires.filter(t => t.low), l = levelOf(c);
        if (low.length > 0) return low.length === 1 ? low[0].name + " tire is low" : low.length + " tires are low";
        if (l !== null && l <= 15) return c.fuel !== null ? "Low on gas" : "Low on charge";
        if (c.running !== true && c.locked === false) return "Unlocked";
        if (c.running !== true && c.doorsOpen === true) return (c.opened || "A door") + " is open";
        if (c.oil !== null && c.oil <= 10) return "Oil change soon";
        return "";
    }
    function says(c) {
        var n = needs(c), r = rangeOf(c);
        return (n !== "" ? n : c.running === true ? "Running" : c.locked === true ? "Locked" : "Parked") + (r !== "" ? ", " + r : "");
    }
    function heard(c) {
        if (!(c.at > 0)) return "";
        var d = new Date(c.at);
        return ". Heard from it " + (new Date().toDateString() === d.toDateString() ? "at " + Qt.formatDateTime(d, Theme.timeFormat) : "on " + Qt.formatDateTime(d, "MMMM d"));
    }

    Process {
        id: proc
        running: true
        stdinEnabled: true
        command: ["/usr/libexec/facet/ford.py", "live"]
        stdout: SplitParser {
            onRead: line => {
                var d = null;
                try { d = JSON.parse(String(line)); } catch (e) { return; }
                root.known = true;
                root.linked = d.linked === true;
                root.signin = d.signin === true;
                root.error = d.error || "";
                root.it = d.car;
            }
        }
        onExited: { root.known = true; if (root.linked) again.restart(); }
    }
    Timer { id: again; interval: 30000; onTriggered: proc.running = true }
    onOpenChanged: if (open) { Ui.closeAll(); Ui.settingsOpen = false; Scenes.open = false; if (proc.running) proc.write("look\n"); }

    // ── linking it: your own free key from developer.ford.com, and Ford's page to sign in ──
    readonly property string back: "http://localhost:8080/callback"
    property string draftId: ""             // what you've typed, also while you go and copy the other one
    property string draftSecret: ""
    readonly property bool same: signin && draftId === "" && draftSecret === ""      // Alloy still has them
    property bool linking: false
    property string step: ""
    property string trouble: ""
    function link() {
        if (linker.running) return;
        trouble = ""; step = "Opening Ford's page"; linking = true;
        linker.running = true;
        linker.write(JSON.stringify(same ? { again: true } : { id: draftId, secret: draftSecret }) + "\n");
    }
    function stopLinking() { linker.running = false; linking = false; step = ""; }
    Process {
        id: linker
        stdinEnabled: true
        command: ["/usr/libexec/facet/ford.py", "link"]
        stdout: SplitParser {
            onRead: line => {
                var d = null;
                try { d = JSON.parse(String(line)); } catch (e) { return; }
                // the window steps aside for Ford's page, and comes back when that's done
                if (d.open && String(d.open).indexOf("https://api.vehicle.ford.com/") === 0) { root.step = "Waiting for you to sign in on Ford's page"; root.open = false; Ui.run(["xdg-open", d.open]); }
                if (d.step) root.step = d.step;
                if (d.error) { root.trouble = d.error; root.open = true; }
                if (d.linked) { root.draftId = ""; root.draftSecret = ""; root.linked = true; root.signin = false; root.error = ""; proc.running = false; soon.restart(); root.open = true; }
            }
        }
        onExited: { root.linking = false; root.step = ""; }
    }
    Timer { id: soon; interval: 200; onTriggered: proc.running = true }
    function unlink() { linked = false; it = null; error = ""; proc.running = false; Quickshell.execDetached(["/usr/libexec/facet/ford.py", "unlink"]); }

    IpcHandler {
        target: "car"
        function toggle(): void { root.open = !root.open; }
        function open(): void { root.open = true; }
        function close(): void { root.open = false; }
        function said(): string { return root.here ? root.it.name + ": " + root.says(root.it) : root.linked ? root.error : "not linked"; }
    }
}
