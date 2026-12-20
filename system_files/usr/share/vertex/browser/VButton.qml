import QtQuick
import QtQuick.Shapes

// Text button. `primary` is the blue-to-violet one; `danger` turns red on hover.
Item {
    id: b
    property string text: ""
    property string icon: ""
    property bool primary: false
    property bool danger: false
    property bool on: true
    property int fontSize: 13
    signal clicked()

    implicitWidth: row.implicitWidth + 30
    implicitHeight: 36
    opacity: on ? 1 : 0.45

    CutRect {
        anchors.fill: parent
        cut: 9
        fill: b.primary ? "transparent" : (ma.pressed ? Theme.pressed : ma.containsMouse ? (b.danger ? Qt.rgba(0.97, 0.44, 0.44, 0.22) : Qt.rgba(1, 1, 1, 0.12)) : Qt.rgba(1, 1, 1, 0.07))
        stroke: b.primary ? "transparent" : Theme.edge
        gradient: b.primary ? grad : null
        lit: !b.primary
        litAlpha: 0.35
    }
    LinearGradient {
        id: grad
        x1: 0; y1: 0; x2: b.width; y2: b.height
        GradientStop { position: 0; color: ma.pressed ? Qt.darker(Theme.accent, 1.15) : ma.containsMouse ? Qt.lighter(Theme.accent, 1.12) : Theme.accent }
        GradientStop { position: 1; color: ma.pressed ? Qt.darker(Theme.accent2, 1.15) : ma.containsMouse ? Qt.lighter(Theme.accent2, 1.12) : Theme.accent2 }
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8
        VIcon { name: b.icon; size: 16; visible: b.icon !== ""; anchors.verticalCenter: parent.verticalCenter }
        Text {
            text: b.text
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: b.fontSize
            font.weight: Font.DemiBold
            anchors.verticalCenter: parent.verticalCenter
        }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: if (b.on) b.clicked()
    }
}
