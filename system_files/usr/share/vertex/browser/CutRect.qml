import QtQuick
import QtQuick.Shapes

// A rectangle with Vertex's cut corners (top-left and bottom-right, at the
// logo's angle). `lit` adds the blue top-left / violet bottom-right edges.
Item {
    id: r
    property color fill: "transparent"
    property color stroke: "transparent"
    property real strokeWidth: 1
    property real cut: Theme.cutSmall
    property bool cutTopLeft: true
    property bool cutBottomRight: true
    property bool lit: false
    property bool litEnd: true             // the violet bottom-right edge too
    property real litAlpha: 0.6
    property var gradient: null           // optional fill gradient (Gradient stops via fillGradient)

    readonly property real a: cutTopLeft ? Math.min(cut, height / 2) : 0
    readonly property real b: cutBottomRight ? Math.min(cut, height / 2) : 0

    Shape {
        anchors.fill: parent
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: r.fill
            fillGradient: r.gradient
            strokeColor: r.stroke
            strokeWidth: r.stroke.a > 0 ? r.strokeWidth : -1
            joinStyle: ShapePath.MiterJoin
            PathPolyline {
                path: [Qt.point(r.a, 0), Qt.point(r.width, 0), Qt.point(r.width, r.height - r.b), Qt.point(r.width - r.b, r.height),
                       Qt.point(0, r.height), Qt.point(0, r.a), Qt.point(r.a, 0)]
            }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: r.lit ? Qt.rgba(0.56, 0.69, 1, r.litAlpha) : "transparent"
            strokeWidth: r.lit ? 1.25 : -1
            PathPolyline { path: [Qt.point(0, r.a + r.height * 0.3), Qt.point(0, r.a), Qt.point(r.a, 0), Qt.point(r.a + Math.min(r.width * 0.25, 160), 0)] }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: r.lit && r.litEnd ? Qt.rgba(0.64, 0.55, 0.98, r.litAlpha) : "transparent"
            strokeWidth: r.lit && r.litEnd ? 1.25 : -1
            PathPolyline { path: [Qt.point(r.width, r.height - r.b - r.height * 0.3), Qt.point(r.width, r.height - r.b), Qt.point(r.width - r.b, r.height), Qt.point(r.width - r.b - Math.min(r.width * 0.25, 160), r.height)] }
        }
    }
}
