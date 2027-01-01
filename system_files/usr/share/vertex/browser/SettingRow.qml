import QtQuick

// A row on the Settings page: title and a line under it on the left, the control on the right.
Item {
    id: sr
    property string title: ""
    property string sub: ""
    default property alias control: holder.data
    width: parent ? parent.width : 600
    height: Math.max(72, col.implicitHeight + 30) + 8
    Rectangle { width: parent.width; height: parent.height - 8; radius: 14; color: Theme.over(0.05); border.width: 1; border.color: Theme.edge }      // 2.0: each on a card
    Column {
        id: col
        x: 20
        width: parent.width - holder.width - 60
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -4
        spacing: 3
        Text { text: sr.title; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
        Text { visible: sr.sub !== ""; width: parent.width; wrapMode: Text.Wrap; text: sr.sub; textFormat: Text.PlainText; color: Theme.faint; font.family: Theme.font; font.pixelSize: 14 }
    }
    Item {
        id: holder
        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -4
        width: childrenRect.width
        height: childrenRect.height
    }
}
