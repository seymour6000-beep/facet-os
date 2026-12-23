import QtQuick
QtObject {
    id: p
    property var command: []
    property bool running: false
    property var stdout: null
    property var stderr: null
    property var environment: ({})
    property bool stdinEnabled: false
    property string workingDirectory
    signal exited(int exitCode, int exitStatus)
    signal started()
    function write(s) {}
    function signal(n) {}
    onRunningChanged: if (running) Qt.callLater(function () {
        var out = PreviewEnv.run(JSON.stringify(p.command));
        if (p.stdout) {
            if (p.stdout.text !== undefined) { p.stdout.text = out; p.stdout.streamFinished(); }
            else if (p.stdout.read) { var ls = out.split("\n"); for (var i = 0; i < ls.length; i++) if (ls[i] !== "") p.stdout.read(ls[i]); }
        }
        p.running = false;
        p.exited(0, 0);
    })
}
