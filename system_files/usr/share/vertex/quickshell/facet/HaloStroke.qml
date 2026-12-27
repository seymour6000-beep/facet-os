import QtQuick
import QtQuick.Shapes

// Alloy: a slanted or upright piece of a panel's edge, from (x1,y1) to (x2,y2).
// (See HaloLine.qml: no light, just the edge.)
Shape {
    id: s
    property real x1: 0
    property real y1: 0
    property real x2: 0
    property real y2: 0
    property real t: 0
    property real strength: 1
    antialiasing: true
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        strokeWidth: 1; capStyle: ShapePath.FlatCap; fillColor: "transparent"
        strokeColor: Theme.edge
        startX: s.x1; startY: s.y1
        PathLine { x: s.x2; y: s.y2 }
    }
}
