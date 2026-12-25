import QtQuick
import QtQuick.Shapes

// 5.4 "Glass" (Greg picked it from four mock-ups: the flat black bar blended in): the
// Halo taskbar as a thick slab of glass. The line of light along its top falls down into
// it, blue on the left and violet on the right; a beam drops onto the app in front; faint
// reflections cross it, and its bottom edge catches the light.
// Only gradients and a few shapes, so it costs next to nothing. It is solid, not
// see-through: windows and pictures behind it never make it hard to read.
Item {
    id: glass
    property real beamX: 0              // the middle of the app in front
    property real beam: 0               // 0..1: how much of the beam shows
    readonly property color base: Theme.barInk
    function baseA(a) { return Qt.rgba(base.r, base.g, base.b, a); }
    function sheen(a) { return Theme.light ? Qt.rgba(1, 1, 1, a * 3) : Qt.rgba(1, 1, 1, a); }

    Rectangle { anchors.fill: parent; color: glass.base }
    // the light in the glass, across…
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Theme.haloAt(0, Theme.glassLight) }
            GradientStop { position: 0.35; color: Theme.haloAt(0.35, Theme.glassLight) }
            GradientStop { position: 0.7; color: Theme.haloAt(0.7, Theme.glassLight) }
            GradientStop { position: 1.0; color: Theme.haloAt(1, Theme.glassLight) }
        }
    }
    // …and fading as it falls, with a little coming back up from the bottom edge
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: glass.baseA(0) }
            GradientStop { position: 0.18; color: glass.baseA(0.10) }
            GradientStop { position: 0.55; color: glass.baseA(0.62) }
            GradientStop { position: 0.84; color: glass.baseA(0.93) }
            GradientStop { position: 1.0; color: glass.baseA(0.72) }
        }
    }
    // reflections: [from, how wide, how strong] as parts of the width
    Repeater {
        model: [[0.075, 0.052, 0.075], [0.134, 0.010, 0.075], [0.60, 0.034, 0.045], [0.80, 0.075, 0.060]]
        delegate: Shape {
            id: streak
            required property var modelData
            readonly property real x0: glass.width * modelData[0]
            readonly property real w: glass.width * modelData[1]
            readonly property real lean: glass.height * 0.62
            anchors.fill: parent
            antialiasing: true
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: 0
                strokeColor: "transparent"
                fillGradient: LinearGradient {
                    y1: 0
                    y2: glass.height
                    GradientStop { position: 0; color: glass.sheen(streak.modelData[2]) }
                    GradientStop { position: 0.85; color: glass.sheen(0) }
                }
                PathPolyline { path: [Qt.point(streak.x0 + streak.lean, 0), Qt.point(streak.x0 + streak.w + streak.lean, 0), Qt.point(streak.x0 + streak.w, glass.height), Qt.point(streak.x0, glass.height), Qt.point(streak.x0 + streak.lean, 0)] }
            }
        }
    }
    // the beam onto the app in front: a few of them inside each other, for a soft edge
    Item {
        visible: glass.beam > 0.02
        opacity: glass.beam
        anchors.fill: parent
        Repeater {
            model: 5
            delegate: Shape {
                id: ray
                required property int index
                readonly property real topW: 13 + index * 3
                readonly property real footW: 18 + index * 4
                anchors.fill: parent
                antialiasing: true
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: 0
                    strokeColor: "transparent"
                    fillGradient: LinearGradient {
                        y1: 0
                        y2: glass.height
                        GradientStop { position: 0; color: Theme.haloAt(glass.beamX / Math.max(1, glass.width), Theme.light ? 0.07 : 0.13) }
                        GradientStop { position: 1; color: Theme.haloAt(glass.beamX / Math.max(1, glass.width), 0.0) }
                    }
                    PathPolyline { path: [Qt.point(glass.beamX - ray.topW, 0), Qt.point(glass.beamX + ray.topW, 0), Qt.point(glass.beamX + ray.footW, glass.height), Qt.point(glass.beamX - ray.footW, glass.height), Qt.point(glass.beamX - ray.topW, 0)] }
                }
            }
        }
    }
    // the slab's edges: a thin bright one just under the line, a dim one along the bottom
    Rectangle { y: 2; width: parent.width; height: 1; color: glass.sheen(0.16) }
    Rectangle {
        y: parent.height - 1
        width: parent.width
        height: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Theme.haloAt(0.1, 0.40) }
            GradientStop { position: 1; color: Theme.haloAt(0.8, 0.40) }
        }
    }
}
