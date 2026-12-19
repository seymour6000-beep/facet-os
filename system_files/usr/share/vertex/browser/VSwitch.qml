import QtQuick
import QtQuick.Shapes

// On/off switch in the Vertex 2 style (cut-corner track and knob).
Item {
    id: s
    property bool checked: false
    signal toggled(bool value)
    implicitWidth: 40
    implicitHeight: 22
    CutRect {
        anchors.fill: parent
        cut: 6
        fill: s.checked ? "transparent" : Qt.rgba(1, 1, 1, 0.10)
        gradient: s.checked ? g : null
        stroke: s.checked ? "transparent" : Theme.edge
    }
    LinearGradient {
        id: g
        x1: 0; y1: 0; x2: s.width; y2: 0
        GradientStop { position: 0; color: Theme.accent }
        GradientStop { position: 1; color: Theme.accent2 }
    }
    CutRect {
        width: 14; height: 14
        cut: 4
        y: 4
        x: s.checked ? s.width - width - 4 : 4
        fill: "white"
        Behavior on x { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: { s.checked = !s.checked; s.toggled(s.checked); }
    }
}
