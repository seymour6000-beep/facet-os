import QtQuick
import "TbData.js" as D
Item {
    id: m
    anchors.fill: parent
    readonly property int h: 96
    readonly property int y0: height - h
    readonly property int split: width - 1290
    SlantBox { y: m.y0; width: m.split + 52; height: m.h; slant: 52; flatLeft: true; round: 0; color: Theme.glassDeep; color2: Theme.glassDeep2 }
    SlantBox { x: m.split; y: m.y0; width: m.width - m.split; height: m.h; slant: 52; flatRight: true; round: 0; color: Theme.glassSheet; color2: Theme.glassSheet2 }
    SlantBox { x: m.split - 5; y: m.y0; width: 10 + 52; height: m.h; slant: 52; round: 0; color: Theme.metalTop; color2: Theme.metalBottom }
    Rectangle { y: m.y0 - 1; width: m.width; height: 4; gradient: Gradient { GradientStop { position: 0; color: Theme.rail } GradientStop { position: 1; color: Theme.rail2 } } }
    SlantBox { y: m.y0 + 3; width: 178; height: m.h - 3; slant: 51; flatLeft: true; round: 0; color: Theme.metalTop; color2: Theme.metalBottom }
    FacetLogo { x: 44; y: m.y0 + 25; width: 48; height: 48; ink: Theme.text }
    Repeater {
        model: D.apps
        Item {
            id: a
            required property var modelData
            required property int index
            readonly property bool front: modelData[3]
            x: 176 + index * 150; y: m.y0 + 3; width: 188; height: m.h - 3
            SlantBox { visible: a.front || a.modelData[2] > 0; anchors.fill: parent; slant: 51; round: 0; color: a.front ? Theme.accentOnDark : Qt.rgba(1,1,1,0.07); color2: a.front ? Qt.darker(Theme.accentOnDark, 1.3) : Qt.rgba(1,1,1,0.12) }
            Icon { x: (parent.width - width) / 2 + 6; y: 14; facet: a.modelData[1]; size: 36; ownInk: a.front ? "#ffffff" : Theme.plateText }
            TbT { x: (parent.width - width) / 2 - 10; y: 58; text: a.modelData[0] === "Google Chrome" ? "Chrome" : a.modelData[0]; font.pixelSize: 18; color: a.front ? "#ffffff" : a.modelData[2] > 0 ? Theme.plateText : Theme.plateDim; font.weight: a.modelData[2] > 0 ? Font.DemiBold : Font.Medium }
        }
    }
    // playing now
    MockPic { x: m.split + 66; y: m.y0 + 16; width: 104; height: 66 }
    TbT { x: m.split + 178; y: m.y0 + 17; text: "Roll On"; font.pixelSize: 21 }
    TbT { x: m.split + 176; y: m.y0 + 42; text: "Alabama"; font.pixelSize: 16; color: Theme.dim; font.weight: Font.Medium }
    SlantBox { x: m.split + 172; y: m.y0 + 70; width: 210; height: 6; slant: 3; round: 0; color: Theme.hover }
    SlantBox { x: m.split + 172; y: m.y0 + 70; width: 92; height: 6; slant: 3; round: 0; color: Theme.accent }
    Icon { x: m.split + 344; y: m.y0 + 26; facet: "play"; size: 26 }
    Rectangle { x: m.split + 424; y: m.y0 + 24; width: 1; height: 52; color: Theme.edge }
    Icon { x: m.split + 456; y: m.y0 + 26; facet: "weather-partly"; size: 46 }
    TbT { x: m.split + 516; y: m.y0 + 18; text: "-3°"; font.pixelSize: 30 }
    TbT { x: m.split + 516; y: m.y0 + 54; text: "Amherst"; font.pixelSize: 16; color: Theme.dim; font.weight: Font.Medium }
    Rectangle { x: m.split + 624; y: m.y0 + 24; width: 1; height: 52; color: Theme.edge }
    Icon { x: m.split + 654; y: m.y0 + 34; facet: "sound"; size: 30 }
    TbT { x: m.split + 696; y: m.y0 + 34; text: "62"; font.pixelSize: 24 }
    Icon { x: m.split + 766; y: m.y0 + 35; facet: "bell"; size: 28 }
    Icon { x: m.split + 836; y: m.y0 + 35; facet: "power"; size: 28 }
    Rectangle { x: m.split + 902; y: m.y0 + 24; width: 1; height: 52; color: Theme.edge }
    TbT { anchors.right: parent.right; anchors.rightMargin: 38; y: m.y0 + 8; text: "7:42 PM"; font.pixelSize: 46 }
    TbT { anchors.right: parent.right; anchors.rightMargin: 40; y: m.y0 + 61; text: "Monday, December 21"; font.pixelSize: 17; color: Theme.dim; font.weight: Font.Medium }
}
