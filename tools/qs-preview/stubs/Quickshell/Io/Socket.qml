import QtQuick
// Stands in for Vertex Core (6.0): answers from the preview's canned "vertex-core …" lines.
QtObject {
    id: s
    property string path: ""
    property bool connected: false
    property var parser: null
    signal connectionStateChanged()
    Component.onCompleted: if (connected) Qt.callLater(connectionStateChanged)
    function write(line) {
        var q = JSON.parse(line);
        var a = PreviewEnv.run(JSON.stringify(["vertex-core", q.do]));
        if (a === "") return;
        var m = JSON.parse(a);
        if (q.id) m.id = q.id;
        Qt.callLater(function () { s.parser.read(JSON.stringify(m)); });
    }
    function flush() {}
}
