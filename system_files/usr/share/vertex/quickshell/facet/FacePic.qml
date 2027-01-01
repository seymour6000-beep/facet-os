import QtQuick
import QtQuick.Effects

// 3.5: your profile picture, cut to the slant (the sign-in and lock screens, Start and
// Settings). It's a square file, made by Settings > Account. Without a graphics card it's
// uncut, in the middle of its place.
Item {
    id: fp
    property string source: ""
    property real slant: Math.round(height * 0.301)          // as the sign-in screen's block leans
    property real round: Math.min(16, height * 0.1)
    property bool feet: false                // its bottom stands on something
    property color edge: "transparent"
    readonly property bool ok: img.status === Image.Ready
    readonly property bool soft: GraphicsInfo.api === GraphicsInfo.Software
    SlantBox { id: cut; anchors.fill: parent; slant: fp.slant; round: fp.round; loose: true; feet: fp.feet; metal: false; color: "#ffffff"; visible: false; layer.enabled: !fp.soft }
    Image {
        id: img
        anchors.centerIn: parent
        width: fp.soft ? fp.width - fp.slant : fp.width
        height: fp.height
        source: fp.source
        sourceSize: Qt.size(1000, 1000)
        fillMode: Image.PreserveAspectCrop
        cache: false
        mipmap: true
        visible: fp.soft
        layer.enabled: !fp.soft
    }
    MultiEffect { anchors.fill: parent; visible: !fp.soft && fp.ok; source: img; maskEnabled: true; maskSource: cut; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
    SlantBox { anchors.fill: parent; visible: !fp.soft && fp.ok && fp.edge.a > 0; slant: fp.slant; round: fp.round; loose: true; feet: fp.feet; color: "transparent"; edge: fp.edge }
}
