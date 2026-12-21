import QtQuick
import QtQuick.Shapes

// Vertex 2 "Prism" panel (2.0.0, design branch): translucent navy glass with
// cut corners at the logo's angle (top-left and bottom-right) and a
// soft edge lit blue at the top-left cut and violet at the bottom-right.
// Drop-in for Glass: same `strong`, `revealed` and `revealOrigin` properties.
Item {
    id: prism
    property bool strong: false
    property bool revealed: true
    property int revealOrigin: Item.Center
    property bool facets: false          // faint crystal lines (taskbar, start, deck)
    property real cut: Theme.cut
    property color fill: strong ? Theme.panelStrong : Theme.panel
    default property alias content: inner.data

    transformOrigin: revealOrigin
    onRevealedChanged: if (revealed) revealAnim.restart()

    // Vertex 2 motion: panels rise a few pixels and "unfold" from the cut corner.
    ParallelAnimation {
        id: revealAnim
        NumberAnimation { target: prism; property: "opacity"; from: 0; to: 1; duration: Theme.motionFast; easing.type: Easing.OutCubic }
        NumberAnimation { target: lift; property: "y"; from: 14; to: 0; duration: Theme.motionNormal; easing.type: Easing.OutQuint }
        NumberAnimation { target: prism; property: "unfold"; from: 0; to: 1; duration: Theme.motionSlow; easing.type: Easing.OutCubic }
    }
    property real unfold: 1
    transform: Translate { id: lift; y: 0 }

    function outline(c, w, h) {
        // 3.8.0: follows the corner style. Cut: top-left and bottom-right cut;
        // Gem: all four; Sharp (and the rounded styles, where Prism is a flat
        // texture or a square card) none.
        return Theme.cutOutline(Theme.cornerStyle, c, w, h);
    }

    Shape {
        anchors.fill: parent
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: 1.5
            strokeColor: Theme.edge
            fillColor: prism.fill
            PathPolyline { path: prism.outline(prism.cut, prism.width, prism.height) }
        }
        // lit edges: blue around the top-left cut, violet around the bottom-right one
        ShapePath {
            strokeWidth: 1.5
            strokeColor: Theme.lit(0.6)
            fillColor: "transparent"
            PathPolyline { path: [Qt.point(0, prism.cut + prism.height * 0.25), Qt.point(0, prism.cut), Qt.point(prism.cut, 0), Qt.point(prism.cut + prism.width * 0.2, 0)] }
        }
        ShapePath {
            strokeWidth: 1.5
            strokeColor: Theme.lit2(0.6)   // 3.9.0: your accent's second colour
            fillColor: "transparent"
            PathPolyline { path: [Qt.point(prism.width, prism.height - prism.cut - prism.height * 0.25), Qt.point(prism.width, prism.height - prism.cut), Qt.point(prism.width - prism.cut, prism.height), Qt.point(prism.width - prism.cut - prism.width * 0.2, prism.height)] }
        }
        // sheen on the top half
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillGradient: LinearGradient {
                x1: 0; y1: 0; x2: 0; y2: prism.height * 0.45
                GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.06) }
                GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) }
            }
            PathPolyline { path: prism.outline(prism.cut, prism.width, prism.height * 0.45) }
        }
        // faint facet lines at the chevron angle
        ShapePath {
            strokeWidth: prism.facets ? 1 : 0
            strokeColor: Theme.lit(0.07 * prism.unfold)
            fillColor: "transparent"
            startX: prism.width * 0.40; startY: 0
            PathLine { x: prism.width * 0.40 + prism.height * 0.55; y: prism.height }
            PathMove { x: prism.width * 0.62; y: 0 }
            PathLine { x: prism.width * 0.62 - prism.height * 0.5; y: prism.height }
        }
    }

    Item { id: inner; anchors.fill: parent }
}
