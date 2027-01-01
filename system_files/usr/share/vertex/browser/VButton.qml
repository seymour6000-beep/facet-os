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

    implicitWidth: row.implicitWidth + 36
    implicitHeight: 36
    opacity: on ? 1 : 0.45

    SlantBox {
        anchors.fill: parent
        round: 11
        metal: false
        color: b.primary ? (ma.pressed ? Theme.litBottom : Theme.litTop) : ma.containsMouse && b.danger ? "#a63a2b" : Theme.over(ma.pressed ? 0.22 : ma.containsMouse ? 0.16 : 0.08)
        color2: b.primary ? (ma.containsMouse && !ma.pressed ? Theme.litTop : Theme.litBottom) : color
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8
        VIcon { name: b.icon; size: 16; ink: b.primary ? Theme.litInk : Theme.text; visible: b.icon !== ""; anchors.verticalCenter: parent.verticalCenter }
        Text {
            text: b.text
            color: b.primary ? Theme.litInk : Theme.text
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
