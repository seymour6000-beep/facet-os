import QtQuick
import QtQuick.Shapes

// Alloy's taskbar, "Cut" (Greg picked it from three mock-ups): one piece of brushed
// metal with dark, slanted ends, and a solid slanted block on the app in front.
// The slant is the logo's. No glow and no see-through: only gradients and a few shapes.
Item {
    id: metal
    property real leftEnd: 180          // where the dark plates stop, at the top edge
    property real rightStart: width - 340
    property real blockX: 0             // the app in front: its button's middle and width
    property real blockW: 0
    property real block: 0              // 0..1: how much of the block shows
    readonly property real slant: Math.round(height * 0.55)

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.metalTop }
            GradientStop { position: 1; color: Theme.metalBottom }
        }
    }
    component Plate: ShapePath {
        strokeWidth: 0
        strokeColor: "transparent"
        fillGradient: LinearGradient {
            y1: 0
            y2: metal.height
            GradientStop { position: 0; color: Theme.plateTop }
            GradientStop { position: 1; color: Theme.plateBottom }
        }
    }
    component Seam: ShapePath { strokeWidth: 1.4; strokeColor: Theme.seam; fillColor: "transparent" }
    Shape {
        anchors.fill: parent
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer
        Plate { PathPolyline { path: [Qt.point(0, 0), Qt.point(metal.leftEnd, 0), Qt.point(metal.leftEnd - metal.slant, metal.height), Qt.point(0, metal.height), Qt.point(0, 0)] } }
        Plate { PathPolyline { path: [Qt.point(metal.rightStart, 0), Qt.point(metal.width, 0), Qt.point(metal.width, metal.height), Qt.point(metal.rightStart - metal.slant, metal.height), Qt.point(metal.rightStart, 0)] } }
        Seam { startX: metal.leftEnd + 9; startY: 0; PathLine { x: metal.leftEnd + 9 - metal.slant; y: metal.height } }
        Seam { startX: metal.rightStart - 9; startY: 0; PathLine { x: metal.rightStart - 9 - metal.slant; y: metal.height } }
    }
    Shape {
        visible: metal.block > 0.02
        opacity: metal.block
        anchors.fill: parent
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: Theme.accent
            PathPolyline {
                readonly property real a: metal.blockX - metal.blockW / 2 + metal.slant / 2
                path: [Qt.point(a, 0), Qt.point(a + metal.blockW, 0), Qt.point(a + metal.blockW - metal.slant, metal.height), Qt.point(a - metal.slant, metal.height), Qt.point(a, 0)]
            }
        }
    }
    // the brushing: very faint lines along the metal
    Repeater {
        model: Math.floor(metal.height / 3)
        Rectangle { required property int index; y: index * 3; width: metal.width; height: 1; color: Qt.rgba(1, 1, 1, Theme.light ? 0.05 : 0.02) }
    }
    Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, Theme.light ? 0.7 : 0.1) }
}
