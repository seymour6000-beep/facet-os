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
    function act(a) {
        if (actProc.running) return;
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
        onExited: q.load()
    }
}
