import QtQuick
import QtQuick.Layouts

// 4.2: a setting with a slider: title, what it's set to, a short explanation.
// `value` is 0..1. Emits picked(value) once you let go or stop for a moment.
Rectangle {
    id: sr
    property string title: ""
    property string detail: ""
    property string reading: ""        // what the value means now, e.g. "1.5×"
    property real value: 0
    property real live: value          // while you're dragging
    property alias resettable: reset.visible
    signal picked(real value)
    signal resetAsked()
    onValueChanged: if (!settle.running) live = value

    Layout.fillWidth: true
    implicitHeight: col.implicitHeight + 28
    radius: Theme.halo ? 0 : Theme.cornerR(16, 4)
    color: Theme.halo ? "transparent" : Theme.field
    border.width: Theme.halo ? 0 : 1
    border.color: Theme.edge
    Rectangle { visible: Theme.halo; anchors.bottom: parent.bottom; width: parent.width; height: 2; color: Theme.rule }

    Timer { id: settle; interval: 220; onTriggered: sr.picked(sr.live) }

    ColumnLayout {
        id: col
        x: 18
        y: 14
        width: parent.width - 36
        spacing: 4
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text {
                Layout.fillWidth: true
                text: sr.title
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 17
                font.weight: Font.DemiBold
            }
            Text {
                id: reset
                visible: false
                text: "Reset"
                color: rm.containsMouse ? Theme.text : Theme.accentLight
                font.family: Theme.font
                font.pixelSize: 14
                MouseArea { id: rm; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { settle.stop(); sr.resetAsked(); } }
            }
            Text {
                Layout.preferredWidth: 64
                horizontalAlignment: Text.AlignRight
                text: sr.reading
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 15
                font.features: { "tnum": 1 }
            }
        }
        FSlider {
            Layout.fillWidth: true
            value: sr.live
            onMoved: v => { sr.live = v; settle.restart(); }
        }
        Text {
            Layout.fillWidth: true
            visible: sr.detail !== ""
            text: sr.detail
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 15
            wrapMode: Text.WordWrap
        }
    }
}
