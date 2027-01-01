import QtQuick

// 3.0: a big plate with its shadow: glass, metal or a picture.
Item {
    id: pl
    property string kind: "sheet"            // sheet | dark | metal | copper (something needs you: dark, with an amber edge) | picture
    property bool shadow: true
    function firm(c) { return Qt.rgba(c.r, c.g, c.b, Math.max(c.a, 0.97)); }
    property color high: kind === "dark" ? Theme.glassDeep : kind === "metal" ? Theme.metalTop : kind === "copper" ? Theme.glassDeep : kind === "picture" ? "#20292e" : Theme.glassSheet
    property color low: kind === "dark" ? Theme.glassDeep2 : kind === "metal" ? Theme.metalBottom : kind === "copper" ? Theme.glassDeep2 : kind === "picture" ? "#20292e" : Theme.glassSheet2
    property color rim: kind === "dark" ? Qt.rgba(1, 1, 1, Theme.light ? 0.45 : 0.22) : kind === "copper" ? "#f2c078" : kind === "picture" ? Qt.rgba(1, 1, 1, 0.9) : Theme.light ? "#ffffff" : Theme.glint
    property real slant: Math.round(height * Theme.leanBy)
    readonly property real round: Theme.leanBy > 0 ? 12 : 18
    // where the plate's left side is at a height
    function west(at) { return slant * (1 - at / height); }
    Repeater {
        model: pl.shadow ? 7 : 0
        SlantBox {
            required property int index
            readonly property int d: 3 + index * 6
            x: -d; y: -d + 8
            width: pl.width + d * 2; height: pl.height + d * 2
            slant: pl.slant; loose: true; round: pl.round + d; metal: false
            color: Qt.rgba(0.02, 0.05, 0.07, 0.03)
        }
    }
    SlantBox { anchors.fill: parent; slant: pl.slant; round: pl.round; metal: pl.kind === "metal"; color: pl.firm(pl.high); color2: pl.firm(pl.low); edge: pl.rim }
}
