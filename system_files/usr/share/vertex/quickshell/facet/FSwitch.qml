import QtQuick

// On/off toggle.
Rectangle {
    id: sw
    property bool checked: false
    property bool enabled2: true
    signal toggled(bool checked)

    implicitWidth: Theme.halo ? 48 : 40
    implicitHeight: Theme.halo ? 26 : 22
    radius: 11
    opacity: enabled2 ? 1 : 0.5
    readonly property bool plate: Theme.halo         // Alloy: slanted
    color: plate ? "transparent" : checked ? Theme.accent : Theme.over(0.16)
    SlantBox { visible: sw.plate; x: -14; width: parent.width + 14; height: parent.height; color: sw.checked ? Theme.accent : Theme.over(0.24) }
    SlantBox { visible: sw.plate; x: sw.checked ? sw.width - width - 3 : -11; y: 3; width: 28; height: parent.height - 6; color: "#ffffff"; Behavior on x { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } } }
    Behavior on color { ColorAnimation { duration: Theme.anim } }

    Rectangle {
        visible: !sw.plate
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
