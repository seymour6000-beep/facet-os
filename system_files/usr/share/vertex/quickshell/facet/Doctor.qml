pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// 3.3: the PC doctor. doctor.py looks and fixes; DoctorWindow.qml shows it.
Singleton {
    id: doc
    property bool open: false
    property bool busy: false               // looking
    property var checks: []
    property var fixing: []                 // the ones being fixed
    property var fixed: []                  // … and done, since you opened it
    readonly property var bad: checks.filter(c => c.state !== "ok")
    readonly property var easy: checks.filter(c => c.state === "fix")
    readonly property var sorted: bad.concat(checks.filter(c => c.state === "ok"))
    function look() { if (busy || fixing.length > 0) return; busy = true; proc.running = true; }
    function fix(id) {
        if (fixing.indexOf(id) >= 0) return;
        fixing = fixing.concat([id]);
        if (!fixer.running) next();
    }
    function fixAll() { easy.forEach(c => fix(c.id)); }
    function next() { if (fixing.length === 0) return; fixer.command = ["/usr/libexec/facet/doctor.py", "fix", fixing[0]]; fixer.running = true; }
    // "look": the place to sort it out yourself
    function go(c) {
        if (c.state === "fix") { fix(c.id); return; }
        open = false;
        if (c.page === "restart") Ui.powerAction("restart");
        else if (c.page === "taskmanager") Ui.run(["facet-open", "taskmanager"]);
        else if (c.page !== "") Ui.openSettings(c.page);
    }
    // quiet because of the gear you're in: that's what you asked for
    function meant(c) { var s = Scenes.current; return c.id === "notify" && c.state === "fix" && s && s.do && s.do.dnd === true ? Object.assign({}, c, { state: "ok", says: "Quiet while you're in " + s.name, fix: "" }) : c; }
    function put(c) { checks = checks.map(x => x.id === c.id ? c : x); }
    Process {
        id: proc
        command: ["/usr/libexec/facet/doctor.py", "check"]
        stdout: StdioCollector { onStreamFinished: { try { doc.checks = JSON.parse(this.text).checks.map(doc.meant); } catch (e) {} } }
        onExited: doc.busy = false
    }
    Process {
        id: fixer
        stdout: StdioCollector { onStreamFinished: { try { var c = JSON.parse(this.text); if (c) { doc.put(c); if (c.state === "ok") doc.fixed = doc.fixed.concat([c.id]); } } catch (e) {} } }
        onExited: { doc.fixing = doc.fixing.slice(1); doc.next(); }
    }
    onOpenChanged: if (open) { Ui.closeAll(); Ui.settingsOpen = false; Scenes.open = false; fixed = []; look(); }
    IpcHandler {
        target: "doctor"
        function toggle(): void { doc.open = !doc.open; }
        function open(): void { doc.open = true; }
        function close(): void { doc.open = false; }
        function fixAll(): void { doc.fixAll(); }
        function said(): string { return doc.busy ? "busy" : doc.checks.map(c => c.id + "=" + c.state).join(" "); }
    }
}
