import QtQuick

// The message box when writing an email.
Rectangle {
    id: box

    property alias text: area.text
    property alias placeholder: hint.text
    function focusIt() { area.forceActiveFocus(); area.cursorPosition = 0; }

    radius: Theme.cornerR(12, 4)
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
        // keep the cursor in view while typing
        function follow(r) {
            if (r.y < contentY) contentY = r.y;
            else if (r.y + r.height > contentY + height) contentY = r.y + r.height - height;
        }
        TextEdit {
            id: area
            width: flick.width
            height: Math.max(flick.height, contentHeight)
            activeFocusOnTab: true
            onCursorRectangleChanged: flick.follow(cursorRectangle)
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
