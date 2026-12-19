import QtQuick

// A drop-down style button for BandBox: shows the current value and a ▾.
Rectangle {
    id: p
    property string label: ""
    property string caption: ""
    property bool active: false
    signal clicked()

    implicitHeight: 34
    implicitWidth: 140
    radius: 10
    color: active ? Qt.rgba(0.36, 0.55, 1, 0.22) : (m.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Theme.field)
    border.width: 1
    border.color: active ? Qt.rgba(0.36, 0.55, 1, 0.5) : Theme.edge

    Text {
        id: cap
        visible: p.caption !== ""
        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        text: p.caption
        color: Theme.dim
        font.family: Theme.font
        font.pixelSize: 12
    }
    Text {
        anchors.left: cap.visible ? cap.right : parent.left
        anchors.right: chev.left
        anchors.leftMargin: cap.visible ? 6 : 10
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        text: p.label
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: 13
        font.weight: Font.Medium
        elide: Text.ElideRight
    }
    Text {
        id: chev
        anchors.right: parent.right
        anchors.rightMargin: 9
        anchors.verticalCenter: parent.verticalCenter
        text: "▾"
        color: Theme.dim
        font.pixelSize: 11
    }
    MouseArea {
        id: m
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: p.clicked()
    }
}
