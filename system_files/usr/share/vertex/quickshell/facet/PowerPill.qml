import QtQuick

// 4.0: a labelled power button for the start menu (Lock, Sleep, Restart,
// Shut down), big enough to hit without aiming. Shut down glows red on hover.
Rectangle {
    id: pill
    property string facet: ""
    property string label: ""
    property bool danger: false
    signal clicked()

    implicitWidth: 132
    implicitHeight: 40
    radius: Theme.cornerR(12, 3)
    color: m.pressed ? Theme.pressed
         : m.containsMouse ? (danger ? Qt.rgba(0.97, 0.44, 0.44, 0.16) : Theme.acc(0.16))
         : Qt.rgba(1, 1, 1, 0.04)
    border.width: 1
    border.color: m.containsMouse ? (danger ? Qt.rgba(0.97, 0.44, 0.44, 0.55) : Theme.lit(0.5)) : Theme.edge
    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

    Row {
        anchors.verticalCenter: parent.verticalCenter
        x: 14
        spacing: 10
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            facet: pill.facet
            size: 17
            tint: m.containsMouse ? (pill.danger ? Theme.bad : Theme.accentLight) : Theme.text
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: pill.label
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 13
            font.weight: Font.Medium
        }
    }
    MouseArea {
        id: m
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: pill.clicked()
    }
}
