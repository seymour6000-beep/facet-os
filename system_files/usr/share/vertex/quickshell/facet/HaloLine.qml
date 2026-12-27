import QtQuick

// Alloy: a plain one-pixel metal edge. (In Vertex this was a glowing line of light;
// Alloy has no accent lighting. Same name and properties, so everything that used
// it keeps working.)
Item {
    property real t0: 0
    property real t1: 1
    property bool glow: false
    property bool fade: false
    property real strength: 1
    implicitHeight: 2
    height: 2
    Rectangle { width: parent.width; height: 1; color: Theme.edge }
}
