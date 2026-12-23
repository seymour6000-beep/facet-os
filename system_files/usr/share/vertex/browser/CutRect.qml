import QtQuick
import QtQuick.Shapes

// A rectangle with your corner style (Vertex's own: top-left and bottom-right cut
// at the logo's angle). `lit` adds the lit top-left / bottom-right edges.
Item {
    id: r
    property color fill: "transparent"
    property color stroke: "transparent"
    property real strokeWidth: 1
    property real cut: Theme.cutSmall
    property bool cutBottomRight: true     // off: the bottom corners stay square (tabs, the window)
    property bool lit: false
    property bool litEnd: true             // the violet bottom-right edge too
    property real litAlpha: 0.6
    property var gradient: null           // optional fill gradient (Gradient stops via fillGradient)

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
            PathPolyline { path: Theme.outline(Theme.cornerStyle, r.cut, r.width, r.height, r.cutBottomRight) }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: r.lit ? Theme.lit(r.litAlpha) : "transparent"
            strokeWidth: r.lit ? 1.25 : -1
            PathPolyline { path: Theme.litStart(Theme.cornerStyle, r.cut, r.width, r.height, r.height * 0.3, Math.min(r.width * 0.25, 160)) }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: r.lit && r.litEnd ? Theme.lit2(r.litAlpha) : "transparent"
            strokeWidth: r.lit && r.litEnd ? 1.25 : -1
            PathPolyline { path: Theme.litEnd(Theme.cornerStyle, r.cut, r.width, r.height, r.height * 0.3, Math.min(r.width * 0.25, 160)) }
        }
    }
}
