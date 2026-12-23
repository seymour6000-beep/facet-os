import QtQuick
import QtQuick.Layouts

// One setting: a title, an optional short explanation, and either a switch or
// a button on the right.
Rectangle {
    id: row
    property string title: ""
    property string detail: ""
    property bool switchable: false
    property bool checked: false
    property string action: ""
    signal toggled(bool on)
    signal activated()

    Layout.fillWidth: true
    implicitHeight: Math.max(60, body.implicitHeight + 24)
    radius: Theme.cornerR(16, 4)        // 4.0: follows Corner style (was always round)
    color: Theme.field
    border.width: 1
    border.color: Theme.edge

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 16
        spacing: 16
        ColumnLayout {
            id: body
            Layout.fillWidth: true
            spacing: 3
            Text {
                Layout.fillWidth: true
                text: row.title
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 15
                font.weight: Font.DemiBold
                wrapMode: Text.WordWrap
            }
            Text {
                Layout.fillWidth: true
                visible: row.detail !== ""
                text: row.detail
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 13
                wrapMode: Text.WordWrap
            }
        }
        FSwitch {
            visible: row.switchable
            checked: row.checked
            onToggled: on => row.toggled(on)
        }
        FButton {
            visible: row.action !== ""
            text: row.action
            onClicked: row.activated()
        }
    }
}
