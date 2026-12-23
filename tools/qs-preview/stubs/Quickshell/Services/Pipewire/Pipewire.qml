pragma Singleton
import QtQuick
QtObject {
    id: pw
    function node(desc, sink, stream, vol, props) {
        return Qt.createQmlObject('import QtQuick; QtObject { property string description; property string name; property string nickname; property bool isSink; property bool isStream; property bool ready: true; property var properties: ({}); property QtObject audio: QtObject { property real volume: 0.5; property bool muted: false } }', pw);
    }
    property var _n: {
        var l = [];
        var specs = PreviewEnv.audioNodes();
        for (var i = 0; i < specs.length; i++) {
            var n = node();
            n.description = specs[i].description; n.name = specs[i].name; n.isSink = specs[i].isSink; n.isStream = specs[i].isStream;
            n.properties = specs[i].properties || {}; n.audio.volume = specs[i].volume; n.audio.muted = specs[i].muted || false;
            l.push(n);
        }
        return l;
    }
    property QtObject nodes: QtObject { property var values: pw._n }
    property var defaultAudioSink: _n[0]
    property var defaultAudioSource: _n[2]
    property var preferredDefaultAudioSink
    property var preferredDefaultAudioSource
}
