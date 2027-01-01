import QtQuick

// 3.0: a big slanted plate with its shadow, as in the phone window: glass, metal or copper.
Item {
    id: pl
    property string kind: "sheet"            // sheet | dark | metal | copper | picture
    property bool shadow: true
    property color high: kind === "dark" ? Theme.glassDeep : kind === "metal" ? Theme.metalTop : kind === "copper" ? "#d98a5f" : kind === "picture" ? "#20292e" : Theme.glassSheet
    property color low: kind === "dark" ? Theme.glassDeep2 : kind === "metal" ? Theme.metalBottom : kind === "copper" ? "#a4552e" : kind === "picture" ? "#20292e" : Theme.glassSheet2
    property color rim: kind === "dark" ? Qt.rgba(1, 1, 1, Theme.light ? 0.45 : 0.22) : kind === "copper" ? "#f0b999" : kind === "picture" ? Qt.rgba(1, 1, 1, 0.9) : Theme.light ? "#ffffff" : Theme.glint
    property real slant: Math.round(height * Theme.leanBy)
    // where the plate's left side is at a height
    function west(at) { return slant * (1 - at / height); }
    Repeater {
        model: pl.shadow ? 7 : 0
        SlantBox {
            required property int index
            readonly property int d: 3 + index * 6
            x: -d; y: -d + 8
            width: pl.width + d * 2; height: pl.height + d * 2
            slant: pl.slant; loose: true; round: 12 + d; metal: false
            color: Qt.rgba(0.02, 0.05, 0.07, 0.03)
        }
    }
    SlantBox { anchors.fill: parent; slant: pl.slant; round: 12; metal: pl.kind === "metal"; color: pl.high; color2: pl.low; edge: pl.rim }
}
