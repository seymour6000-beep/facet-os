import QtQuick
import QtQuick.Shapes

// Alloy's taskbar, "Cut" (Greg picked it from three mock-ups): one piece of brushed
// metal with dark, slanted ends. Open apps are slanted plates on it (TaskButton.qml).
// The slant is the logo's. 2.3: the middle is glass, with a polished edge along the top.
Item {
    id: metal
    property real leftEnd: 180          // where the dark plates stop, at the top edge
    property real rightStart: width - 340
    readonly property real slant: Math.round(height * 0.55)

    readonly property bool soft: GraphicsInfo.api === GraphicsInfo.Software
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.thin(Theme.metalTop, 0.80) }
            GradientStop { position: 1; color: Theme.thin(Theme.metalBottom, Theme.light ? 0.76 : 0.84) }
        }
    }
    Grain { visible: !Theme.glass && !metal.soft; anchors.fill: parent; strength: Theme.grain * 0.85 }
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
    component Seam: ShapePath { strokeWidth: 1; strokeColor: Theme.seam; fillColor: "transparent" }
    Shape {
        anchors.fill: parent
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer
        Plate { PathPolyline { path: [Qt.point(0, 0), Qt.point(metal.leftEnd, 0), Qt.point(metal.leftEnd - metal.slant, metal.height), Qt.point(0, metal.height), Qt.point(0, 0)] } }
        Plate { PathPolyline { path: [Qt.point(metal.rightStart, 0), Qt.point(metal.width, 0), Qt.point(metal.width, metal.height), Qt.point(metal.rightStart - metal.slant, metal.height), Qt.point(metal.rightStart, 0)] } }
        Seam { startX: metal.leftEnd + 9; startY: 0; PathLine { x: metal.leftEnd + 9 - metal.slant; y: metal.height } }
        Seam { startX: metal.rightStart - 9; startY: 0; PathLine { x: metal.rightStart - 9 - metal.slant; y: metal.height } }
    }
    // the brushing (without a graphics card: very faint lines along the metal)
    Grain { x: 0; width: metal.leftEnd; height: metal.height; slantRight: metal.slant; strength: Theme.grainOn(Theme.plateTop); sheen: Theme.sheenOn(Theme.plateTop) }
    Grain { x: metal.rightStart - metal.slant; width: metal.width - x; height: metal.height; slantLeft: metal.slant; strength: Theme.grainOn(Theme.plateTop); sheen: Theme.sheenOn(Theme.plateTop) }
    Repeater {
        model: metal.soft ? Math.floor(metal.height / 3) : 0
        Rectangle { required property int index; y: index * 3; width: metal.width; height: 1; color: Qt.rgba(1, 1, 1, Theme.light ? 0.05 : 0.02) }
    }
    Rectangle { width: parent.width; height: 2; gradient: Gradient { GradientStop { position: 0; color: Theme.rail } GradientStop { position: 1; color: Theme.rail2 } } }
}
