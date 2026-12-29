import QtQuick
import "TbData.js" as D
Item {
    id: m
    anchors.fill: parent
    readonly property int h: 70
    readonly property int y0: height - h
    readonly property real sl: 38
    readonly property var open: D.apps.filter(a => a[2] > 0)
    readonly property var rest: D.apps.filter(a => a[2] === 0)
    readonly property var inks: [["#12798a", "#07424f"], ["#7cc4d0", "#3b93a3"], ["#e9a47a", "#b8623a"], [String(Theme.metalTop), String(Theme.metalBottom)]]
    Rectangle { y: m.y0; width: m.width; height: m.h; gradient: Gradient { GradientStop { position: 0; color: Theme.glassSheet } GradientStop { position: 1; color: Theme.glassSheet2 } } }
    // from the right, so each one lies over the next
    Repeater {
        model: m.open.length
        Item {
            id: b
            required property int index
            readonly property int i: m.open.length - 1 - index
            readonly property var app: m.open[i]
            readonly property var ink: m.inks[i % 4]
            readonly property bool dark: i === 0
            readonly property color on: dark ? "#ffffff" : i === 3 ? Theme.text : "#10181a"
            x: 132 - m.sl + i * 252; y: m.y0; width: 296; height: m.h
            SlantBox { x: 9; width: parent.width; height: m.h; slant: m.sl; round: 0; color: Qt.rgba(0.02,0.05,0.07,0.16) }
            SlantBox { anchors.fill: parent; slant: m.sl; round: 0; color: b.ink[0]; color2: b.ink[1] }
            SlantBox { x: parent.width - m.sl - 3; width: m.sl + 3; height: m.h; slant: m.sl; round: 0; color: Qt.rgba(1,1,1,0.75) }
            Icon { x: 70; anchors.verticalCenter: parent.verticalCenter; facet: b.app[1]; size: 30; tint: b.on }
            TbT { x: 114; anchors.verticalCenter: parent.verticalCenter; text: b.app[0] === "Google Chrome" ? "Chrome" : b.app[0]; color: b.on; font.pixelSize: b.dark ? 24 : 21 }
        }
    }
    SlantBox { x: 8; y: m.y0; width: 150; height: m.h; slant: m.sl; flatLeft: true; round: 0; color: Qt.rgba(0.02,0.05,0.07,0.2) }
    SlantBox { y: m.y0; width: 150; height: m.h; slant: m.sl; flatLeft: true; round: 0; color: Theme.plateTop; color2: Theme.plateBottom }
    FacetLogo { x: 38; y: m.y0 + 16; width: 38; height: 38; ink: "#ffffff" }
    Row { x: 1160; y: m.y0; height: m.h; spacing: 34; Repeater { model: m.rest; Icon { required property var modelData; anchors.verticalCenter: parent.verticalCenter; facet: modelData[1]; size: 30 } } }
    Rectangle { y: m.y0 - 1; width: m.width; height: 3; gradient: Gradient { GradientStop { position: 0; color: Theme.rail } GradientStop { position: 1; color: Theme.rail2 } } }
    SlantBox { x: m.width - 262; y: m.y0 + 2; width: 262; height: m.h - 2; slant: m.sl; flatRight: true; round: 0; color: Theme.plateTop; color2: Theme.plateBottom }
    TbT { anchors.right: parent.right; anchors.rightMargin: 30; y: m.y0 + 6; text: "7:42 PM"; color: "#ffffff"; font.pixelSize: 32 }
    TbT { anchors.right: parent.right; anchors.rightMargin: 32; y: m.y0 + 43; text: "Mon, Dec 21"; color: Theme.plateDim; font.pixelSize: 16; font.weight: Font.Medium }
    Row { x: m.width - 262 - width - 14; y: m.y0; height: m.h; spacing: 32
        Row { spacing: 10; anchors.verticalCenter: parent.verticalCenter; Icon { facet: "weather-partly"; size: 30; anchors.verticalCenter: parent.verticalCenter } TbT { text: "-3°"; font.pixelSize: 22; anchors.verticalCenter: parent.verticalCenter } }
        Row { spacing: 10; anchors.verticalCenter: parent.verticalCenter; Icon { facet: "sound"; size: 27; anchors.verticalCenter: parent.verticalCenter } TbT { text: "62"; font.pixelSize: 22; anchors.verticalCenter: parent.verticalCenter } }
        Icon { facet: "bell"; size: 26; anchors.verticalCenter: parent.verticalCenter }
        Icon { facet: "power"; size: 26; anchors.verticalCenter: parent.verticalCenter }
    }
}
