import QtQuick
import Quickshell.Io

// 3.5.0: asks facet-system for one Settings page's state (JSON) and runs its
// changes. load(["bluetooth"]) fills `result`; act([...]) runs a change and
// then loads the page again.
Item {
    id: q
    property var result: null
    property var args: []
    property bool pending: false
    readonly property bool busy: proc.running
    readonly property bool acting: actProc.running
    signal done(var result)

    function load(a) {
        if (a) args = a;
        if (proc.running) { pending = true; return; }
        proc.command = ["facet-system"].concat(args);
        proc.running = true;
    }
    // one after the other: a second switch flipped while the first is still busy isn't lost
    property var line: []
    function act(a) {
        if (actProc.running) {
            var last = line.length > 0 ? line[line.length - 1] : actProc.command.slice(1);
            if (last.join("\n") !== a.join("\n")) line = line.concat([a]);       // (a double click counts once)
            return;
        }
        actProc.command = ["facet-system"].concat(a);
        actProc.running = true;
    }

    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: {
                try { q.result = JSON.parse(text); } catch (e) { q.result = null; }
                q.done(q.result);
                if (q.pending) { q.pending = false; q.load(); }
            }
        }
    }
    Process {
        id: actProc
        onExited: { var l = q.line; if (l.length === 0) { q.load(); return; } q.line = l.slice(1); Qt.callLater(q.act, l[0]); }
    }
}
