import QtQuick

// A one-line text box in Facet Mail's glass style.
Rectangle {
    id: field

    property alias text: input.text
    property alias placeholder: hint.text
    property alias echoMode: input.echoMode
    signal accepted()
    function focusIt() { input.forceActiveFocus(); }

    implicitHeight: 42
    radius: Theme.cornerR(12, 4)
    color: Theme.field
    border.width: 1
    border.color: input.activeFocus ? Theme.accent : Theme.edge

    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        verticalAlignment: TextInput.AlignVCenter
        color: Theme.text
        selectionColor: Theme.accent
        font.family: Theme.font
        font.pixelSize: 14
        clip: true
        activeFocusOnTab: true
        onAccepted: field.accepted()
    }
    Text {
        id: hint
        visible: input.text === ""
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.faint
        font.family: Theme.font
        font.pixelSize: 14
    }
}
