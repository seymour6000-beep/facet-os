import QtQuick
import QtQuick.Layouts

// Vertex Files (4.0): a place or drive in the sidebar. Drives show how full they are.
Rectangle {
    id: row
    property string label: ""
    property var icons: []
    property bool on: false
    property real meter: -1          // 0..1 how full (drives), -1 = none
    property string detail: ""
    signal hit()

    Layout.fillWidth: true
    implicitHeight: detail !== "" ? 54 : 38
    radius: Theme.cornerR(10, 2)
    color: on ? Theme.acc(0.18) : (m.containsMouse ? Theme.hover : "transparent")
    border.width: on ? 1 : 0
    border.color: Theme.lit(0.4)
    Behavior on color { ColorAnimation { duration: Theme.motionFast } }

    // the lit edge on the left of the place you're in
    Rectangle {
        visible: row.on
        x: 0
        anchors.verticalCenter: parent.verticalCenter
        width: 3
        height: parent.height - 14
        radius: 1.5
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.accentLight }
            GradientStop { position: 1; color: Theme.accent2 }
        }
    }
    Icon {
        id: ic
        x: 12
        y: row.detail !== "" ? 9 : (row.height - height) / 2
        names: row.icons
        size: 20
    }
    Column {
        x: 42
        y: row.detail !== "" ? 7 : (row.height - height) / 2
        width: row.width - 54
        spacing: 3
        Text {
            width: parent.width
            textFormat: Text.PlainText
            text: row.label
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 13
            font.weight: row.on ? Font.DemiBold : Font.Normal
            elide: Text.ElideRight
        }
        Rectangle {
            visible: row.meter >= 0
            width: parent.width
            height: 4
            radius: 2
            color: Qt.rgba(1, 1, 1, 0.1)
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, row.meter))
                height: parent.height
                radius: 2
                color: row.meter > 0.9 ? Theme.bad : Theme.accent
            }
        }
        Text {
            visible: row.detail !== ""
            width: parent.width
            text: row.detail
            color: Theme.faint
            font.family: Theme.font
            font.pixelSize: 11
            elide: Text.ElideRight
        }
    }
    MouseArea {
        id: m
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.hit()
    }
}
