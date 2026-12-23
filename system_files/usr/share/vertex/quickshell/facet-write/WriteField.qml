import QtQuick

// Single-line text field for Vertex Write (the shell's FField, without its
// close-all-panels on Esc). Set `password: true` to hide what is typed.
Rectangle {
    id: f
    property alias text: input.text
    property string placeholder: ""
    property bool password: false
    signal accepted()
    signal escaped()

    function focusInput() { input.forceActiveFocus(); }

    implicitWidth: 200
    implicitHeight: 36
    radius: Theme.cornerR(10, 3)
    color: Theme.field
    border.width: 1
    border.color: input.activeFocus ? Theme.acc(0.6) : Theme.edge

    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        verticalAlignment: TextInput.AlignVCenter
        color: Theme.text
        selectionColor: Theme.accent
        font.family: Theme.font
        font.pixelSize: 13
        echoMode: f.password ? TextInput.Password : TextInput.Normal
        passwordCharacter: "•"
        clip: true
        onAccepted: f.accepted()
        Keys.onEscapePressed: f.escaped()

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text === ""
            text: f.placeholder
            color: Theme.faint
            font: input.font
        }
    }
}
