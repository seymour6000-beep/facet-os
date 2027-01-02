import QtQuick
import QtQuick.Effects

// A picture with round corners, filled from edge to edge. Without a graphics card its corners
// stay square. `wanted` is how wide it needs to be loaded.
Item {
    id: rp
    property string source: ""
    property real radius: Theme.soft(14)
    property int wanted: 800
    readonly property bool soft: GraphicsInfo.api === GraphicsInfo.Software
    readonly property bool ok: img.status === Image.Ready
    Image { id: img; anchors.fill: parent; source: rp.source; sourceSize.width: rp.wanted; fillMode: Image.PreserveAspectCrop; asynchronous: true; mipmap: true; visible: rp.soft; layer.enabled: !rp.soft }
    Rectangle { id: cut; anchors.fill: parent; radius: rp.radius; antialiasing: true; visible: false; layer.enabled: !rp.soft; layer.smooth: true }
    MultiEffect { anchors.fill: parent; visible: !rp.soft && rp.ok; source: img; maskEnabled: true; maskSource: cut; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
}
