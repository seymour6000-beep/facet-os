import QtQuick
import QtQuick.Shapes

// 5.0 "Halo": a slanted or upright piece of the line of light, from (x1,y1) to
// (x2,y2) in the parent's coordinates, in the colour the line has there (`t`).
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
        strokeWidth: 9; capStyle: ShapePath.FlatCap; fillColor: "transparent"
        strokeColor: Theme.haloAt(s.t, 0.09 * s.strength)
        startX: s.x1; startY: s.y1
        PathLine { x: s.x2; y: s.y2 }
    }
    ShapePath {
        strokeWidth: 5; capStyle: ShapePath.FlatCap; fillColor: "transparent"
        strokeColor: Theme.haloAt(s.t, 0.20 * s.strength)
        startX: s.x1; startY: s.y1
        PathLine { x: s.x2; y: s.y2 }
    }
    ShapePath {
        strokeWidth: 2; capStyle: ShapePath.RoundCap; fillColor: "transparent"
        strokeColor: Theme.haloAt(s.t, s.strength)
        startX: s.x1; startY: s.y1
        PathLine { x: s.x2; y: s.y2 }
    }
}
