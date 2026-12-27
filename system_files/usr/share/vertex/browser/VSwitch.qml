import QtQuick

// On/off switch on the slant, like the shell's.
Item {
    id: s
    property bool checked: false
    signal toggled(bool value)
    implicitWidth: 56
    implicitHeight: 24
    SlantBox { anchors.fill: parent; color: s.checked ? Theme.accentMid : Qt.rgba(1, 1, 1, 0.16) }
    SlantBox {
        width: 24; height: 16
        y: 4
        x: s.checked ? s.width - width - 6 : 6
        color: "#ffffff"
        Behavior on x { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: s.toggled(!s.checked)
    }
}
