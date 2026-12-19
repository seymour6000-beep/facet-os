import QtQuick

// Search box used on the browser's own pages.
Item {
    id: sf
    property alias text: input.text
    property string placeholder: "Search"
    signal edited()
    height: 40
    CutRect { anchors.fill: parent; cut: 10; fill: Theme.field; stroke: input.activeFocus ? Qt.rgba(0.45, 0.55, 1, 0.6) : Theme.edge; lit: input.activeFocus }
    VIcon { x: 12; name: "search"; size: 16; anchors.verticalCenter: parent.verticalCenter; opacity: 0.7 }
    TextInput {
        id: input
        x: 38
        width: parent.width - 50
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: 14
        clip: true
        selectByMouse: true
        onTextEdited: sf.edited()
        Text { visible: parent.text === ""; text: sf.placeholder; color: Theme.faint; font: parent.font }
    }
}
