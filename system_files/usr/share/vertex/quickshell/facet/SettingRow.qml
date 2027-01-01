import QtQuick
import QtQuick.Layouts

// One setting: a title, an optional short explanation, and either a switch or
// a button on the right, or a few choices side by side.
Rectangle {
    id: row
    property string title: ""
    property string detail: ""
    property bool switchable: false
    property bool checked: false
    property string action: ""
    signal toggled(bool on)
    signal activated()
    property var choices: []             // 2.4: two to four side by side: [[value, word], ...]
    property string current: ""
    signal picked(string value)

    Layout.fillWidth: true
    implicitHeight: Math.max(66, body.implicitHeight + 28)
    color: "transparent"
    Rectangle { x: 18; width: parent.width - 34; height: 1; anchors.bottom: parent.bottom; color: Theme.over(0.11) }      // plain lines, with a hairline under each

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
                font.pixelSize: 18
                font.weight: Font.DemiBold
                wrapMode: Text.WordWrap
            }
            Text {
                Layout.fillWidth: true
                visible: row.detail !== ""
                text: row.detail
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 15
                wrapMode: Text.WordWrap
            }
        }
        FSwitch {
            visible: row.switchable
            checked: row.checked
            onToggled: on => row.toggled(on)
        }
        Row {
            visible: row.choices.length > 0
            spacing: Theme.leanBy > 0 ? -9 : 8
            Repeater {
                model: row.choices
                Item {
                    id: seg
                    required property var modelData
                    required property int index
                    readonly property bool on: modelData[0] === row.current
                    width: word.implicitWidth + (Theme.leanBy > 0 ? 46 : 36)
                    height: 38
                    SlantBox {
                        anchors.fill: parent
                        slant: Theme.leanBy > 0 ? 20 : 0
                        loose: true
                        flatLeft: seg.index === 0
                        flatRight: seg.index === row.choices.length - 1
                        color: seg.on ? Theme.litTop : hit.containsMouse ? Theme.over(0.14) : Theme.over(0.065)
                        edge: seg.on ? "transparent" : Theme.over(0.13)
                        color2: seg.on ? Theme.litBottom : color
                        metal: false
                    }
                    Text { id: word; anchors.centerIn: parent; text: seg.modelData[1]; color: seg.on ? Theme.litInk : Theme.text; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold }
                    MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (!seg.on) row.picked(seg.modelData[0]) }
                }
            }
        }
        FButton {
            visible: row.action !== ""
            text: row.action
            onClicked: row.activated()
        }
    }
}
