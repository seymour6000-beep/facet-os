import QtQuick

// Horizontal slider (0..1). Emits moved(value) while dragging, clicking or scrolling.
Item {
    id: s
    property real value: 0
    signal moved(real value)

    implicitHeight: 26
    implicitWidth: 200

    function clamp(v) { return Math.max(0, Math.min(1, v)); }

    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: 6
        radius: 3
        color: Qt.rgba(1, 1, 1, 0.12)

        Rectangle {
            width: s.clamp(s.value) * parent.width
            height: parent.height
            radius: 3
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Theme.accent }
                GradientStop { position: 1; color: Theme.accent2 }
            }
        }
    }

    // 4.0: a soft ring of your accent around the handle while you use it
    Rectangle {
        width: 28
        height: 28
        radius: 14
        color: Theme.acc(0.28)
        anchors.verticalCenter: parent.verticalCenter
        x: s.clamp(s.value) * (s.width - 16) - 6
        scale: slide.pressed ? 1 : slide.containsMouse ? 0.85 : 0.5
        opacity: slide.pressed || slide.containsMouse ? 1 : 0
        Behavior on scale { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
    }
    Rectangle {
        width: 16
        height: 16
        radius: 8
        color: "white"
        anchors.verticalCenter: parent.verticalCenter
        x: s.clamp(s.value) * (s.width - width)
        border.width: 1
        border.color: Qt.rgba(0, 0, 0, 0.2)
    }

    MouseArea {
        id: slide
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        function update(x) { s.moved(s.clamp(x / s.width)); }
        onPressed: mouse => update(mouse.x)
        onPositionChanged: mouse => { if (pressed) update(mouse.x); }
        onWheel: wheel => s.moved(s.clamp(s.value + (wheel.angleDelta.y > 0 ? 0.05 : -0.05)))
    }
}
