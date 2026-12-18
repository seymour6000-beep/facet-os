import QtQuick

// On/off toggle.
Rectangle {
    id: sw
    property bool checked: false
    property bool enabled2: true
    signal toggled(bool checked)

    implicitWidth: 40
    implicitHeight: 22
    radius: 11
    opacity: enabled2 ? 1 : 0.5
    color: checked ? Theme.accent : Qt.rgba(1, 1, 1, 0.16)
    Behavior on color { ColorAnimation { duration: Theme.anim } }

    Rectangle {
        width: 16
        height: 16
        radius: 8
        color: "white"
        anchors.verticalCenter: parent.verticalCenter
        x: sw.checked ? sw.width - width - 3 : 3
        Behavior on x { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        enabled: sw.enabled2
        onClicked: sw.toggled(!sw.checked)
    }
}
