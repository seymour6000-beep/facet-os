import QtQuick
import QtQuick.Effects

// 3.5: your profile picture, cut to the slant (the sign-in and lock screens, Start and
// Settings). It's a square file, made by Settings > Account. Without a graphics card it's
// uncut, in the middle of its place.
Item {
    id: fp
    property string source: ""
    property real slant: Theme.leanBy > 0 ? Math.round(height * 0.301) : 0
    property real round: Math.min(16, height * 0.1)
    property bool circle: false              // the sign-in and lock screens
    property bool feet: false                // its bottom stands on something
    property color edge: "transparent"
    readonly property bool ok: img.status === Image.Ready
    readonly property bool soft: GraphicsInfo.api === GraphicsInfo.Software
    SlantBox { id: cut; anchors.fill: parent; slant: fp.slant; round: fp.round; loose: true; feet: fp.feet; metal: false; color: "#ffffff"; visible: false; layer.enabled: !fp.soft && !fp.circle }
    Rectangle { id: disc; anchors.fill: parent; radius: width / 2; visible: false; antialiasing: true; layer.enabled: !fp.soft && fp.circle; layer.smooth: true }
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
    MultiEffect { anchors.fill: parent; visible: !fp.soft && fp.ok; source: img; maskEnabled: true; maskSource: fp.circle ? disc : cut; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
    SlantBox { anchors.fill: parent; visible: !fp.soft && fp.ok && fp.edge.a > 0 && !fp.circle; slant: fp.slant; round: fp.round; loose: true; feet: fp.feet; color: "transparent"; edge: fp.edge }
    Rectangle { anchors.fill: parent; visible: !fp.soft && fp.ok && fp.circle; radius: width / 2; color: "transparent"; border.width: Math.max(1, width / 70); border.color: fp.edge }
}
