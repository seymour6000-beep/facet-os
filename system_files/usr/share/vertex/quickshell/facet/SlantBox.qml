import QtQuick
import QtQuick.Shapes

// Alloy: a flat plate with its sides on the taskbar's slant. Everything that can be
// picked is one of these. `flatLeft` / `flatRight` keep a side straight (the first
// and last in a row).
Item {
    id: box
    property color color: Theme.card
    property color color2: color             // the bottom, for a metal plate
    property real slant: Math.round(height * 0.55)
    property bool flatLeft: false
    property bool flatRight: false
    property color edge: "transparent"
    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
    Shape {
        anchors.fill: parent
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: box.edge.a > 0 ? 1 : 0
            strokeColor: box.edge.a > 0 ? box.edge : "transparent"
            fillGradient: LinearGradient {
                y1: 0
                y2: box.height
                GradientStop { position: 0; color: box.color }
                GradientStop { position: 1; color: Qt.colorEqual(box.color2, box.color) ? box.color : box.color2 }
            }
            PathPolyline {
                path: [Qt.point(box.flatLeft ? 0 : box.slant, 0), Qt.point(box.width, 0),
                       Qt.point(box.width - (box.flatRight ? 0 : box.slant), box.height), Qt.point(0, box.height),
                       Qt.point(box.flatLeft ? 0 : box.slant, 0)]
            }
        }
    }
}
