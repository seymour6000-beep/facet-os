import QtQuick

// Text button. `primary` is the one in your accent; `danger` turns red on hover.
Item {
    id: b
    property string text: ""
    property string icon: ""
    property bool primary: false
    property bool danger: false
    property bool on: true
    property int fontSize: 13
    signal clicked()

    implicitWidth: row.implicitWidth + 52
    implicitHeight: 36
    opacity: on ? 1 : 0.45

    SlantBox {
        anchors.fill: parent
        color: b.primary ? (ma.pressed ? Qt.darker(Theme.accent, 1.15) : ma.containsMouse ? Qt.lighter(Theme.accent, 1.25) : Theme.accent)
             : ma.containsMouse && b.danger ? "#a63a2b" : Qt.rgba(1, 1, 1, ma.pressed ? 0.24 : ma.containsMouse ? 0.18 : 0.10)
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
