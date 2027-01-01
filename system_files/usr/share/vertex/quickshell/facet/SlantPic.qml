import QtQuick
import QtQuick.Effects

// 3.0: a picture cut to the slant, with a dark foot for words. (Without a graphics card:
// uncut, in the middle of its place.)
Item {
    id: pc
    property string source: ""
    property real slant: Math.round(height * Theme.leanBy)
    property real shade: 0
    readonly property bool soft: GraphicsInfo.api === GraphicsInfo.Software
    SlantBox { id: cut; anchors.fill: parent; slant: pc.slant; round: 11; metal: false; color: "#ffffff"; visible: false; layer.enabled: !pc.soft }
    Item {
        id: inside
        anchors.centerIn: parent
        width: pc.soft ? pc.width - pc.slant : pc.width
        height: pc.height
        visible: pc.soft
        layer.enabled: !pc.soft
        Image {
            id: img
            anchors.fill: parent
            source: pc.source
            sourceSize.height: Math.max(360, Math.round(pc.height * 1.4))
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(0.03, 0.06, 0.08, pc.shade * 0.4) }
                GradientStop { position: 0.4; color: Qt.rgba(0.03, 0.06, 0.08, pc.shade * 0.45) }
                GradientStop { position: 1; color: Qt.rgba(0.03, 0.06, 0.08, pc.shade) }
            }
        }
    }
    MultiEffect { anchors.fill: parent; visible: !pc.soft && img.status === Image.Ready; source: inside; maskEnabled: true; maskSource: cut; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
}
