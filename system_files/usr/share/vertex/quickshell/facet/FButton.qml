import QtQuick

// Text button. `primary` uses the accent colour, `danger` turns red.
Rectangle {
    id: b
    property string text: ""
    property bool primary: false
    property bool danger: false
    property bool enabled2: true
    signal clicked()

    SlantBox {
        visible: b.plate
        anchors.fill: parent
         slant: Math.round(height * Theme.leanBy)
        // 1.1: brushed metal, or your accent in metal
        readonly property bool plain: !b.primary && !b.danger
        color: plain ? (m.containsMouse ? Theme.plateHover : Theme.plateLight) : b.fill
        color2: plain ? (m.pressed ? Theme.plateLight : Theme.plateLight2) : Qt.darker(b.fill, 1.22)
    }

    implicitWidth: label.implicitWidth + (plate ? 28 + implicitHeight * 0.55 : 28)
    implicitHeight: 34
    radius: Theme.cornerR(10)        // 4.0: follows Corner style
    opacity: enabled2 ? 1 : 0.45
    readonly property bool plate: true         // Alloy: a slanted plate
    readonly property color fill: danger ? (m.containsMouse ? "#ef5a5a" : Qt.rgba(0.97, 0.44, 0.44, 0.85))
         : primary ? (m.containsMouse ? Theme.accentMid : Theme.accent)      // 4.0: hover in your accent (was fixed blue)
         : (m.pressed ? Theme.pressed : (m.containsMouse ? Theme.over(0.16) : plate ? Theme.over(0.10) : Theme.field))
    color: plate ? "transparent" : fill
    border.width: primary || danger || plate ? 0 : 1
    border.color: Theme.edge

    Text {
        id: label
        anchors.centerIn: parent
        text: b.text
        color: Theme.light && !b.primary && !b.danger ? Theme.text : "white"
        font.family: Theme.font
        font.pixelSize: 15
        font.weight: Font.DemiBold
    }

    MouseArea {
        id: m
        anchors.fill: parent
        hoverEnabled: true
        enabled: b.enabled2
        cursorShape: Qt.PointingHandCursor
        onClicked: b.clicked()
    }
}
