import QtQuick

// A row on the Settings page: title and a line under it on the left, the control on the right.
Item {
    id: sr
    property string title: ""
    property string sub: ""
    default property alias control: holder.data
    width: parent ? parent.width : 600
    height: Math.max(68, col.implicitHeight + 28)
    Column {
        id: col
        x: 4
        width: parent.width - holder.width - 30
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3
        Text { text: sr.title; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold }
        Text { visible: sr.sub !== ""; width: parent.width; wrapMode: Text.Wrap; text: sr.sub; textFormat: Text.PlainText; color: Theme.faint; font.family: Theme.font; font.pixelSize: 12 }
    }
    Item {
        id: holder
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: childrenRect.width
        height: childrenRect.height
    }
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Theme.edge }
}
