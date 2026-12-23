import QtQuick

// Big square-ish quick tile for the control deck: icon, label and an optional
// second line. `lit` highlights it (e.g. connected), `badge` shows a dot.
Rectangle {
    id: tile
    property string label: ""
    property string sub: ""
    property var icons: []
    property string facet: ""
    property bool lit: false
    property bool badge: false
    signal clicked()

    implicitWidth: 110
    implicitHeight: 80
    radius: Theme.cornerR(16, 4)        // 4.0: follows Corner style
    color: m.pressed ? Theme.pressed
         : lit ? (m.containsMouse ? Theme.acc(0.34) : Theme.acc(0.24))
         : (m.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Theme.field)
    border.width: 1
    border.color: lit ? Theme.acc(0.5) : Theme.edge
    Behavior on color { ColorAnimation { duration: Theme.anim } }
    scale: m.pressed ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: 90 } }

    Column {
        anchors.centerIn: parent
        width: parent.width - 12
        spacing: 5
        Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            names: tile.icons
            facet: tile.facet
            size: 22
            tint: Theme.text
        }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: tile.label
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 13
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            visible: tile.sub !== ""
            horizontalAlignment: Text.AlignHCenter
            text: tile.sub
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 11
            elide: Text.ElideRight
        }
    }

    Rectangle {
        visible: tile.badge
        width: 10
        height: 10
        radius: 5
        color: Theme.good
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 8
    }

    MouseArea {
        id: m
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: tile.clicked()
    }
}
