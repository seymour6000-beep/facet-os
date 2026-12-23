import QtQuick

// A pop-in card (save password, sign in as…, site permissions, downloads…):
// Prism glass with a blue-to-violet edge that rises in under the toolbar.
Item {
    id: c
    property string title: ""
    property string body: ""
    property string icon: ""
    default property alias content: extra.data
    property alias buttons: btnRow.data
    signal dismissed()

    width: 380
    height: col.implicitHeight + 32
    visible: false
    z: 900

    function show() { visible = true; p.revealed = false; p.revealed = true; }
    function hide() { visible = false; }

    Prism { id: p; anchors.fill: parent; strong: true; cut: 16; revealOrigin: Item.TopRight }
    Column {
        id: col
        x: 18; y: 16
        width: parent.width - 36
        spacing: 10
        Row {
            spacing: 10
            width: parent.width
            VIcon { name: c.icon; size: 20; visible: c.icon !== ""; anchors.verticalCenter: parent.verticalCenter }
            Text {
                width: parent.width - 60
                text: c.title
                textFormat: Text.PlainText
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 15
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        Text {
            visible: c.body !== ""
            width: parent.width
            text: c.body
            textFormat: Text.PlainText          // partly written by the page
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 12
            wrapMode: Text.Wrap
            lineHeight: 1.15
        }
        Column { id: extra; width: parent.width; spacing: 6 }
        Row { id: btnRow; spacing: 8; layoutDirection: Qt.RightToLeft; width: parent.width }
    }
    IconBtn {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 8
        width: 28; height: 28
        icon: "close"
        iconSize: 14
        onClicked: { c.hide(); c.dismissed(); }
    }
}
