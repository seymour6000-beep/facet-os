import QtQuick

// The message box when writing an email.
Rectangle {
    id: box

    property alias text: area.text
    property alias placeholder: hint.text
    function focusIt() { area.forceActiveFocus(); area.cursorPosition = 0; }

    radius: Theme.smallRadius
    color: Theme.field
    border.width: 1
    border.color: area.activeFocus ? Theme.accent : Theme.edge

    Flickable {
        id: flick
        anchors.fill: parent
        anchors.margins: 14
        contentHeight: area.contentHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        TextEdit {
            id: area
            width: flick.width
            wrapMode: TextEdit.Wrap
            color: Theme.text
            selectionColor: Theme.accent
            font.family: Theme.font
            font.pixelSize: 14
        }
    }
    Text {
        id: hint
        visible: area.text === ""
        x: 14
        y: 14
        color: Theme.faint
        font.family: Theme.font
        font.pixelSize: 14
    }
}
