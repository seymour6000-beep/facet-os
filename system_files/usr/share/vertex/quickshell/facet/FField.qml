import QtQuick

// Single-line text field. Set `password: true` to hide what is typed.
Rectangle {
    id: f
    property alias text: input.text
    property string placeholder: ""
    property bool password: false
    property string icon: ""            // 4.0: an Alloy icon in front of the text
    property bool clearOnEsc: false     // Esc empties the field first
    property bool closesPanels: true    // Esc closes the open panel (4.1: or just says `escaped`)
    signal escaped()
    signal accepted()

    function focusInput() { input.forceActiveFocus(); }

    implicitWidth: 200
    implicitHeight: 36
    radius: Theme.cornerR(10)        // 4.0: follows Corner style
    readonly property bool plate: Theme.leanBy > 0         // Alloy: a line to write on
    color: plate ? Theme.over(0.04) : Theme.over(0.065)
    border.width: plate ? 0 : 1
    Rectangle { visible: f.plate; anchors.bottom: parent.bottom; width: parent.width; height: 2; color: input.activeFocus ? Theme.accent : Theme.faint }
    border.color: input.activeFocus ? Theme.acc(0.6) : Theme.edge

    Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

    Icon {
        visible: f.icon !== ""
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        facet: f.icon
        size: 15
        tint: input.activeFocus ? Theme.text : Theme.dim
    }

    TextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: f.icon !== "" ? 36 : 12
        anchors.rightMargin: 12
        verticalAlignment: TextInput.AlignVCenter
        color: Theme.text
        selectionColor: Theme.accent
        font.family: Theme.font
        font.pixelSize: 15
        echoMode: f.password ? TextInput.Password : TextInput.Normal
        passwordCharacter: "•"
        clip: true
        onAccepted: f.accepted()
        Keys.onEscapePressed: event => { if (f.clearOnEsc) { if (text !== "") text = ""; else { f.escaped(); event.accepted = false; } } else { f.escaped(); if (f.closesPanels) Ui.closeAll(); } }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text === ""
            text: f.placeholder
            color: Theme.dim
            font: input.font
        }
    }
}
