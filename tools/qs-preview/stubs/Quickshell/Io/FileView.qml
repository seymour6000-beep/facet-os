import QtQuick
QtObject {
    id: fv
    property string path
    property bool watchChanges
    property bool printErrors: true
    property bool blockLoading
    property bool preload: true
    property string _text: ""
    signal loaded()
    signal loadFailed(int error)
    signal fileChanged()
    signal saved()
    signal saveFailed(int error)
    function text() { return _text; }
    function reload() { var t = PreviewEnv.readFile(path); if (t === null || t === undefined) loadFailed(0); else { _text = t; loaded(); } }
    function setText(t) { _text = t; PreviewEnv.log("WRITE " + path + " " + t); saved(); }
    onPathChanged: Qt.callLater(reload)
    Component.onCompleted: Qt.callLater(reload)
}
