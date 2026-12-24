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
    property var files: null         // 4.2: the window, for dropping files on this place
    property string dropPath: ""
    property bool canEject: false    // 4.2: a USB stick: the button on the right closes it
    signal ejected()
    readonly property bool lit: files !== null && dropPath !== "" && files.dropOn === dropPath && over.containsDrag

    Layout.fillWidth: true
    implicitHeight: detail !== "" ? 54 : 38
    radius: Theme.cornerR(10, 2)
    color: lit ? Theme.acc(0.3) : on ? Theme.acc(0.18) : (m.containsMouse ? Theme.hover : "transparent")
    border.width: on || lit ? 1 : 0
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
        width: row.width - 54 - (row.canEject ? 30 : 0)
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
    Rectangle {
        visible: row.canEject
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        width: 30
        height: 30
        radius: Theme.cornerR(8, 2)
        color: em.containsMouse ? Theme.acc(0.3) : "transparent"
        Icon { anchors.centerIn: parent; facet: "eject"; size: 16; tint: em.containsMouse ? Theme.text : Theme.dim }
        MouseArea {
            id: em
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: row.ejected()
        }
    }
    DropArea {
        id: over
        anchors.fill: parent
        enabled: row.files !== null && row.dropPath !== ""
        keys: ["text/uri-list"]
        onEntered: drag => { row.files.dropOn = row.dropPath; drag.accept(Qt.CopyAction); }
        onExited: if (row.files.dropOn === row.dropPath) row.files.dropOn = ""
        onDropped: drop => {
            var p = mapToItem(row.files.contentItem, drop.x, drop.y);
            drop.accept(Qt.CopyAction);
            row.files.dropped(drop.urls, row.dropPath, row.label, p.x, p.y);
        }
    }
}
