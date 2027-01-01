import QtQuick

// 3.0: a slanted button with an icon, for the big plates.
Item {
    id: ky
    property string text
    property string icon
    property bool main: false
    property bool dark: false
    signal clicked()
    width: row.width + 60
    height: 58
    readonly property real rowWidth: row.width
    opacity: enabled ? 1 : 0.45
    SlantBox {
        anchors.fill: parent
        slant: (Theme.leanBy > 0 ? Math.round(ky.height * 0.37) : 0)
        round: 8
        color: ky.main ? (area.containsMouse ? Qt.lighter(Theme.accentOnDark, 1.14) : Theme.accentOnDark) : ky.dark ? Qt.rgba(1, 1, 1, area.containsMouse ? 0.26 : 0.15) : area.containsMouse ? Theme.plateHover : Theme.plateLight
        color2: ky.main ? Qt.darker(Theme.accentOnDark, 1.25) : ky.dark ? color : area.containsMouse ? Theme.plateHover : Theme.plateLight2
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 12
        Icon { visible: ky.icon !== ""; facet: ky.icon; size: Math.round(ky.height * 0.4); anchors.verticalCenter: parent.verticalCenter; tint: ky.main || ky.dark ? "#ffffff" : Theme.text }
        Text { visible: ky.text !== ""; text: ky.text; textFormat: Text.PlainText; font.family: Theme.font; font.weight: Font.DemiBold; font.pixelSize: (Theme.leanBy > 0 ? Math.round(ky.height * 0.37) : 0); anchors.verticalCenter: parent.verticalCenter; color: ky.main || ky.dark ? "#ffffff" : Theme.text }
    }
    Accessible.role: Accessible.Button
    Accessible.name: ky.text
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ky.clicked() }
}
