import QtQuick

// A drop-down style button (font, size): shows the current value.
Rectangle {
    id: p
    property string label: ""
    property string labelFont: ""
    property bool active: false
    signal clicked()

    implicitHeight: 34
    radius: 10
    color: active ? Qt.rgba(0.36, 0.55, 1, 0.22) : (m.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Theme.field)
    border.width: 1
    border.color: active ? Qt.rgba(0.36, 0.55, 1, 0.5) : Theme.edge

    Text {
        anchors.left: parent.left
        anchors.right: chev.left
        anchors.leftMargin: 10
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        text: p.label
        color: Theme.text
        font.family: p.labelFont !== "" ? p.labelFont : Theme.font
        font.pixelSize: 13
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
