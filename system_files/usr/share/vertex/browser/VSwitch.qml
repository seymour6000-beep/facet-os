import QtQuick

// On/off switch like the shell's.
Item {
    id: s
    property bool checked: false
    signal toggled(bool value)
    implicitWidth: 46
    implicitHeight: 24
    Rectangle { anchors.fill: parent; radius: height / 2; color: s.checked ? Theme.accentMid : Theme.over(0.16) }
    Rectangle {
        width: 18; height: 18; radius: 9
        y: 3
        x: s.checked ? s.width - width - 3 : 3
        color: s.checked ? "#ffffff" : Theme.dim
        Behavior on x { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: s.toggled(!s.checked)
    }
}
