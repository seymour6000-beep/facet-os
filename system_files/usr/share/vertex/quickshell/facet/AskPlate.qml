import QtQuick

// 3.3: Ask Alloy in Start (Greg picked "In Start"): what you typed, understood, on a lit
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
    readonly property bool lit: Ask.acts && !did
    readonly property color ink: lit ? "#04202c" : "#ffffff"
    SlantBox { anchors.fill: parent; slant: Math.round(height * Theme.leanBy); round: 18; metal: false; color: pl.did || !Ask.acts ? (pl.solid ? "#2c383f" : Qt.rgba(1, 1, 1, 0.13)) : Theme.glow; color2: pl.did || !Ask.acts ? color : Theme.accentMid; edge: "transparent" }
    MouseArea { anchors.fill: parent; enabled: Ask.acts && !pl.did; hoverEnabled: true; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: pl.go() }
    Icon { id: pic; x: 26; anchors.verticalCenter: parent.verticalCenter; visible: pl.single; facet: pl.did ? "check" : pl.single ? pl.rows[0].icon : ""; size: 46; tint: pl.ink }
    Column {
        x: pl.single ? pic.x + 68 : 30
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
                Text { id: big; width: Math.min(implicitWidth, parent.width - (undo.visible ? 110 : 0)); text: row.s.title; textFormat: Text.PlainText; color: pl.ink; font.family: Theme.font; font.pixelSize: pl.single ? 40 : 31; font.weight: Font.Bold; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 20; elide: Text.ElideRight }
                Text { visible: pl.single; y: 54; width: parent.width; text: pl.did ? "Done" : row.s.line || ""; textFormat: Text.PlainText; color: pl.did || !Ask.acts ? Theme.plateDim : "#0b4253"; font.family: Theme.font; font.pixelSize: 24; elide: Text.ElideRight }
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
    Rectangle { visible: pl.lit && key.visible; anchors.fill: key; radius: Theme.soft(14); color: "#0a3140" }
    SlantKey {
        id: key
        anchors.right: parent.right
        anchors.rightMargin: 24
        anchors.verticalCenter: parent.verticalCenter
        height: 62
        visible: pl.did ? pl.single && !!pl.rows[0].undo : Ask.acts
        width: visible ? rowWidth + 60 : 0
        dark: true
        text: pl.did ? "Undo" : pl.on ? "Press Enter" : "Do it"
        onClicked: if (pl.did) Ask.undo(0); else pl.go()
    }
}
