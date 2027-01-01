import QtQuick

// 3.0: a slanted button with an icon, for the big plates.
Item {
    id: ky
    property string text
    property string icon
    property bool main: false
    property bool dark: false
    signal clicked()
    width: row.width + Math.round(height * 0.9)
    height: 58
    readonly property real rowWidth: row.width
    opacity: enabled ? 1 : 0.45
    SlantBox {
        anchors.fill: parent
        slant: (Theme.leanBy > 0 ? Math.round(ky.height * 0.37) : 0)
        round: Math.round(ky.height * 0.24)
        metal: false
        edge: ky.main ? "transparent" : ky.dark ? Qt.rgba(1, 1, 1, 0.14) : Theme.over(0.13)
        color: ky.main ? (area.containsMouse ? Qt.lighter(Theme.glow, 1.06) : Theme.glow) : ky.dark ? Qt.rgba(1, 1, 1, area.containsMouse ? 0.17 : 0.09) : Theme.over(area.containsMouse ? 0.15 : 0.08)
        color2: ky.main ? Theme.accentMid : color
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 12
        Icon { visible: ky.icon !== ""; facet: ky.icon; size: Math.round(ky.height * 0.4); anchors.verticalCenter: parent.verticalCenter; tint: ky.main ? "#04202c" : ky.dark ? "#ffffff" : Theme.text }
        Text { visible: ky.text !== ""; text: ky.text; textFormat: Text.PlainText; font.family: Theme.font; font.weight: Font.DemiBold; font.pixelSize: Math.round(ky.height * 0.37); anchors.verticalCenter: parent.verticalCenter; color: ky.main ? "#04202c" : ky.dark ? "#ffffff" : Theme.text }
    }
    Accessible.role: Accessible.Button
    Accessible.name: ky.text
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ky.clicked() }
}
