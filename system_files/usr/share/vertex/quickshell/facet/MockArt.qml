import QtQuick
import QtQuick.Effects
Item {
    id: a
    property string source: ""
    property real slant: 60
    property bool flatLeft: false
    property bool flatRight: false
    property color edge: "transparent"
    property real round: 12
    property real shade: 0
    SlantBox { id: cut; anchors.fill: parent; slant: a.slant; round: a.round; loose: true; flatLeft: a.flatLeft; flatRight: a.flatRight; color: "white"; visible: false; layer.enabled: true }
    Image { id: p; anchors.fill: parent; source: a.source; fillMode: Image.PreserveAspectCrop; visible: false; sourceSize.width: 1600 }
    MultiEffect { anchors.fill: parent; source: p; maskEnabled: true; maskSource: cut; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
    SlantBox { anchors.fill: parent; slant: a.slant; round: a.round; loose: true; flatLeft: a.flatLeft; flatRight: a.flatRight; color: Qt.rgba(0.02,0.05,0.06,0); color2: Qt.rgba(0.02,0.05,0.06,a.shade); edge: a.edge }
}
