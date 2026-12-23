import QtQuick
import QtQuick.Layouts

// 3.5.0: a short list of choices under a setting (default apps, keyboard
// layouts, time zones). Click one to pick it. The current one has a tick.
ColumnLayout {
    id: pl
    property var model: []              // [{id, name, detail?}]
    property string current: ""
    signal picked(string id)
    spacing: 2

    Repeater {
        model: pl.model
        delegate: Rectangle {
            id: row
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: 40
            color: mouse.containsMouse ? Theme.hover : Qt.rgba(1, 1, 1, 0.03)
            radius: Theme.cornerR(6, 0)
            Row {
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 60
                spacing: 10
                clip: true
                Text {
                    textFormat: Text.PlainText
                    text: row.modelData.name
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 13
                }
                Text {
                    visible: !!row.modelData.detail
                    text: row.modelData.detail || ""
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 12
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
            Text {
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                visible: row.modelData.id === pl.current
                text: "✓"
                color: Theme.accentLight
                font.pixelSize: 14
            }
            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: pl.picked(row.modelData.id)
            }
        }
    }
}
