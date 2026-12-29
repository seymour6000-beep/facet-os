import QtQuick
import QtQuick.Shapes

// A frosted-glass panel: translucent navy, soft edge, light sheen at the top.
// Alloy 2 (2.0.0): unless Settings > Look & feel > Corner style is "Rounded",
// every Glass panel is drawn as a Prism: cut corners at the logo's angle with a
// blue lit edge at the top left and violet at the bottom right.
Rectangle {
    id: glass
    property bool strong: false
    // when `revealed` turns on, the panel slides up along the slant (Alloy)
    property bool revealed: true
    property int revealOrigin: Item.Center
    property real sweepX: -1

    transformOrigin: revealOrigin
    clip: true
    onRevealedChanged: if (revealed) revealAnim.restart()

    transform: Translate { id: lift; y: 0; x: -y * Theme.leanBy }
    ParallelAnimation {
        id: revealAnim
        NumberAnimation { target: lift; property: "y"; from: Theme.reduceMotion ? 0 : 44; to: 0; duration: Theme.reduceMotion ? 0 : 280; easing.type: Easing.OutQuint }
        NumberAnimation { target: glass; property: "opacity"; from: 0; to: 1; duration: Theme.motionFast; easing.type: Easing.OutCubic }
    }

    readonly property bool prism: !Theme.roundCorners
    readonly property real cutSize: Math.min(Theme.cut, width / 4, height / 4)
    color: prism ? "transparent" : (strong ? Theme.panelStrong : Theme.panel)
    radius: Theme.radius
    // 3.8.0: Soft and Leaf shape each corner
    topLeftRadius: Theme.radiusFor(Theme.cornerStyle, Theme.radius, "tl")
    topRightRadius: Theme.radiusFor(Theme.cornerStyle, Theme.radius, "tr")
    bottomRightRadius: Theme.radiusFor(Theme.cornerStyle, Theme.radius, "br")
    bottomLeftRadius: Theme.radiusFor(Theme.cornerStyle, Theme.radius, "bl")
    border.width: prism ? 0 : 1
    border.color: Theme.edge

    property bool bare: false            // nothing drawn (it's on another sheet already)
    Shape {
        visible: Theme.halo && !glass.bare
        anchors.fill: parent
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: 1
            strokeColor: Theme.edge
            fillGradient: LinearGradient {
                y1: 0
                y2: glass.height
                GradientStop { position: 0; color: Theme.light ? Theme.card : Theme.sheetTop }
                GradientStop { position: 1; color: Theme.light ? Theme.card : Theme.sheetBottom }
            }
            PathSvg {      // 2.0: a clean card, softened, with Alloy's cut corner at the bottom right
                readonly property real w: glass.width - 0.5
                readonly property real h: glass.height - 0.5
                readonly property real c: Math.min(26, glass.height / 4)
                readonly property real r: Math.min(12, glass.height / 4)
                path: "M" + (r + 0.5) + " 0.5H" + (w - r) + "Q" + w + " 0.5 " + w + " " + (r + 0.5) + "V" + (h - c - 5) + "Q" + w + " " + (h - c) + " " + (w - 2.6) + " " + (h - c + 5) + "L" + (w - c * 0.55 + 3) + " " + (h - 5.5) + "Q" + (w - c * 0.55) + " " + h + " " + (w - c * 0.55 - 7) + " " + h + "H" + (r + 0.5) + "Q0.5 " + h + " 0.5 " + (h - r) + "V" + (r + 0.5) + "Q0.5 0.5 " + (r + 0.5) + " 0.5Z"
            }
        }
    }

    // Alloy 2 cut-corner glass
    Shape {
        visible: glass.prism && !Theme.halo
        anchors.fill: parent
        antialiasing: true
        ShapePath {
            strokeWidth: 1.5
            strokeColor: Theme.edge
            fillColor: glass.strong ? Theme.panelStrong : Theme.panel
            PathPolyline { path: Theme.cutOutline(Theme.cornerStyle, glass.cutSize, glass.width, glass.height) }
        }
        ShapePath {
            strokeWidth: 1.5
            strokeColor: Theme.edge
            fillColor: "transparent"
            PathPolyline { path: Theme.litTL(Theme.cornerStyle, glass.cutSize, glass.width, glass.height) }
        }
        ShapePath {
            strokeWidth: 1.5
            strokeColor: Theme.edge   // 3.9.0: your accent's second colour
            fillColor: "transparent"
            PathPolyline { path: Theme.litBR(Theme.cornerStyle, glass.cutSize, glass.width, glass.height) }
        }
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillGradient: LinearGradient {
                x1: 0; y1: 0; x2: 0; y2: glass.height * 0.45
                GradientStop { position: 0; color: Theme.over(0.06) }
                GradientStop { position: 1; color: Theme.over(0) }
            }
            PathPolyline { path: Theme.cutOutline(Theme.cornerStyle, glass.cutSize, glass.width, glass.height * 0.45) }
        }
    }

    Rectangle {
        visible: !glass.prism
        anchors.fill: parent
        anchors.margins: 1
        topLeftRadius: Math.max(0, glass.topLeftRadius - 1)
        topRightRadius: Math.max(0, glass.topRightRadius - 1)
        bottomRightRadius: Math.max(0, glass.bottomRightRadius - 1)
        bottomLeftRadius: Math.max(0, glass.bottomLeftRadius - 1)
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.over(0.07) }
            GradientStop { position: 0.45; color: Theme.over(0.0) }
        }
    }


}
