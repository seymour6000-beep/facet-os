import QtQuick
import QtQuick.Shapes

// A frosted-glass panel: translucent navy, soft edge, light sheen at the top.
// Vertex 2 (2.0.0): unless Settings > Look & feel > Corner style is "Rounded",
// every Glass panel is drawn as a Prism: cut corners at the logo's angle with a
// blue lit edge at the top left and violet at the bottom right.
Rectangle {
    id: glass
    property bool strong: false
    // Facet reveal (1.2.0): when `revealed` turns on, the panel springs in from
    // slightly smaller and a band of light sweeps across the glass.
    property bool revealed: true
    property int revealOrigin: Item.Center
    property real sweepX: -1

    transformOrigin: revealOrigin
    clip: true
    onRevealedChanged: if (revealed) revealAnim.restart()

    ParallelAnimation {
        id: revealAnim
        NumberAnimation { target: glass; property: "scale"; from: 0.94; to: 1; duration: Theme.motionNormal; easing.type: Easing.OutBack; easing.overshoot: 1.3 }
        NumberAnimation { target: glass; property: "opacity"; from: 0; to: 1; duration: Theme.motionFast; easing.type: Easing.OutCubic }
        NumberAnimation { target: glass; property: "sweepX"; from: -0.4; to: 1.4; duration: Theme.motionSlow; easing.type: Easing.OutCubic }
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

    // Vertex 2 cut-corner glass
    Shape {
        visible: glass.prism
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
            strokeColor: Theme.lit(0.6)
            fillColor: "transparent"
            PathPolyline { path: [Qt.point(0, glass.cutSize + glass.height * 0.25), Qt.point(0, glass.cutSize), Qt.point(glass.cutSize, 0), Qt.point(glass.cutSize + glass.width * 0.2, 0)] }
        }
        ShapePath {
            strokeWidth: 1.5
            strokeColor: Theme.lit2(0.6)   // 3.9.0: your accent's second colour
            fillColor: "transparent"
            PathPolyline { path: [Qt.point(glass.width, glass.height - glass.cutSize - glass.height * 0.25), Qt.point(glass.width, glass.height - glass.cutSize), Qt.point(glass.width - glass.cutSize, glass.height), Qt.point(glass.width - glass.cutSize - glass.width * 0.2, glass.height)] }
        }
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillGradient: LinearGradient {
                x1: 0; y1: 0; x2: 0; y2: glass.height * 0.45
                GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.06) }
                GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) }
            }
            PathPolyline { path: [Qt.point(glass.cutSize, 1), Qt.point(glass.width - 1, 1), Qt.point(glass.width - 1, glass.height * 0.45), Qt.point(1, glass.height * 0.45), Qt.point(1, glass.cutSize), Qt.point(glass.cutSize, 1)] }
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
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.07) }
            GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0.0) }
        }
    }

    // the light sweep
    Rectangle {
        visible: glass.sweepX > -0.4 && glass.sweepX < 1.4
        y: 1
        height: glass.height - 2
        width: glass.width * 0.32
        x: glass.width * glass.sweepX - width / 2
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.5; color: Qt.rgba(0.75, 0.82, 1, 0.10) }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }
}
