import QtQuick
import QtQuick.Shapes

// Alloy 2 "Prism" panel (2.0.0, design branch): translucent navy glass with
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

    // Alloy: panels slide up along the slant
    ParallelAnimation {
        id: revealAnim
        NumberAnimation { target: prism; property: "opacity"; from: 0; to: 1; duration: Theme.motionFast; easing.type: Easing.OutCubic }
        NumberAnimation { target: lift; property: "y"; from: Theme.reduceMotion ? 0 : 44; to: 0; duration: Theme.reduceMotion ? 0 : 280; easing.type: Easing.OutQuint }
    }
    property real unfold: 1
    transform: Translate { id: lift; y: 0; x: -y * Theme.leanBy }

    function outline(c, w, h) {
        // 3.8.0: follows the corner style. Cut: top-left and bottom-right cut;
        // Gem: all four; Sharp (and the rounded styles, where Prism is a flat
        // texture or a square card) none.
        return Theme.cutOutline(Theme.cornerStyle, c, w, h);
    }

    // 2.0: with Alloy's own corners it's a clean rounded card
    readonly property bool plain: Theme.halo && cut > 0
    Rectangle {
        visible: prism.plain
        anchors.fill: parent
        radius: Math.min(12, prism.cut, height / 4)
        color: prism.fill
        border.width: 1
        border.color: Theme.edge
    }
    Shape {
        visible: !prism.plain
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
            strokeColor: Theme.edge
            fillColor: "transparent"
            PathPolyline { path: Theme.litTL(Theme.cornerStyle, prism.cut, prism.width, prism.height) }
        }
        ShapePath {
            strokeWidth: 1.5
            strokeColor: Theme.edge   // 3.9.0: your accent's second colour
            fillColor: "transparent"
            PathPolyline { path: Theme.litBR(Theme.cornerStyle, prism.cut, prism.width, prism.height) }
        }
        // sheen on the top half
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillGradient: LinearGradient {
                x1: 0; y1: 0; x2: 0; y2: prism.height * 0.45
                GradientStop { position: 0; color: Theme.over(0.06) }
                GradientStop { position: 1; color: Theme.over(0) }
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

    // 5.0 Halo: the line of light along the top, dying away to the right
    HaloLine {
        readonly property real end: Theme.cutsFor(Theme.cornerStyle, prism.cut)[0]      // (the browser cuts a little less)
        visible: false
        x: end
        y: -height / 2
        width: prism.width - end * 2
        glow: prism.width > 260
        fade: true
        opacity: prism.unfold
    }

    Item { id: inner; anchors.fill: parent }
}
