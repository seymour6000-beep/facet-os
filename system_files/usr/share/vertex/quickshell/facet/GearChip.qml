import QtQuick

// 6.2: a small choice, lit when it's the one in use.
Rectangle {
    id: c
    property string text: ""
    property bool on: false
    property var dot: null                   // a colour in front of the words
    signal clicked()
    width: row.implicitWidth + 26
    height: 36
    implicitWidth: width
    implicitHeight: height
    radius: Theme.cornerR(10, 2)
    color: on ? Theme.acc(0.24) : m.containsMouse ? Theme.hover : Theme.field
    border.width: 1
    border.color: on ? Theme.lit(0.5) : Theme.edge
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8
        Rectangle { visible: c.dot !== null; width: 14; height: 14; radius: 7; color: c.dot !== null ? c.dot : "transparent"; anchors.verticalCenter: parent.verticalCenter }
        Text { text: c.text; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 13; font.weight: c.on ? Font.DemiBold : Font.Normal }
    }
    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: c.clicked() }
}
