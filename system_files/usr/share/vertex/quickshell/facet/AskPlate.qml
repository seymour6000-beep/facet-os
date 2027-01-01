import QtQuick

// 3.3: Ask Alloy in Start (Greg picked "In Start"): what you typed, understood, on a copper
// plate over the results. Enter does it; then it says so, with a way back.
Item {
    id: pl
    property bool on: false                  // Enter does this one (not an app under it)
    property bool solid: false               // on light glass (the small Start)
    signal go()
    readonly property bool did: Ask.done.length > 0
    readonly property var rows: did ? Ask.done : Ask.steps
    readonly property bool single: rows.length === 1
    height: visible ? (single ? 132 : 64 + rows.length * 50) : 0
    visible: Ask.any
    SlantBox { anchors.fill: parent; slant: Math.round(height * Theme.leanBy); round: 11; metal: false; color: pl.did || !Ask.acts ? (pl.solid ? "#2c383f" : Qt.rgba(1, 1, 1, 0.13)) : "#d98a5f"; color2: pl.did || !Ask.acts ? color : "#a4552e"; edge: pl.on && !pl.did ? "#ffffff" : "transparent" }
    MouseArea { anchors.fill: parent; enabled: Ask.acts && !pl.did; hoverEnabled: true; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: pl.go() }
    Icon { id: pic; x: pl.height * Theme.leanBy + 16; anchors.verticalCenter: parent.verticalCenter; visible: pl.single; facet: pl.did ? "check" : pl.single ? pl.rows[0].icon : ""; size: 46; tint: "#ffffff" }
    Column {
        x: pl.single ? pic.x + 68 : pl.height * Theme.leanBy + 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Repeater {
            model: pl.rows.length
            Item {
                id: row
                required property int index
                readonly property var s: pl.rows[index] || { title: "", line: "" }
                width: pl.width - parent.x - pl.height * 0.4 - (pl.single ? key.width : 0)
                height: pl.single ? 90 : 48
                Text { id: big; width: Math.min(implicitWidth, parent.width - (undo.visible ? 110 : 0)); text: row.s.title; textFormat: Text.PlainText; color: "#ffffff"; font.family: Theme.font; font.pixelSize: pl.single ? 40 : 31; font.weight: Font.Bold; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 20; elide: Text.ElideRight }
                Text { visible: pl.single; y: 54; width: parent.width; text: pl.did ? "Done" : row.s.line || ""; textFormat: Text.PlainText; color: pl.did || !Ask.acts ? Theme.plateDim : "#ffe9dc"; font.family: Theme.font; font.pixelSize: 24; elide: Text.ElideRight }
                Text {
                    id: undo
                    visible: pl.did && !pl.single && !!row.s.undo
                    anchors.left: big.right; anchors.leftMargin: 26; anchors.baseline: big.baseline
                    text: "Undo"; color: Theme.pal.light; font.family: Theme.font; font.pixelSize: 21; font.weight: Font.DemiBold
                    MouseArea { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: Ask.undo(row.index) }
                }
            }
        }
    }
    SlantKey {
        id: key
        anchors.right: parent.right
        anchors.rightMargin: pl.height * 0.3 + 14
        anchors.verticalCenter: parent.verticalCenter
        height: 62
        visible: pl.did ? pl.single && !!pl.rows[0].undo : Ask.acts
        width: visible ? rowWidth + 60 : 0
        dark: pl.did
        text: pl.did ? "Undo" : pl.on ? "Press Enter" : "Do it"
        onClicked: if (pl.did) Ask.undo(0); else pl.go()
    }
}
