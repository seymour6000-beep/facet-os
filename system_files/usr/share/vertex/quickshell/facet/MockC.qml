import QtQuick
import "MockData.js" as D
// "Pocket": a smaller menu right above the Start button, with big app keys
Item {
    id: m
    anchors.fill: parent
    readonly property int w: 1500
    readonly property int h: 900
    readonly property int y0: height - 62 - h - 18
    readonly property real k: 0.2
    Item {
        id: c
        x: 18; y: m.y0; width: m.w; height: m.h
        Repeater { model: 8; SlantBox { required property int index; x: -index * 6; y: -index * 4; width: m.w + index * 12; height: m.h + index * 10; slant: m.h * m.k; flatLeft: true; loose: true; round: 20; visible: false; color: Qt.rgba(0,0,0,0.03) } }
        SlantBox { width: m.w; height: m.h; slant: m.h * m.k; flatLeft: true; loose: true; round: 18; color: Theme.sheetTop; color2: Theme.sheetBottom; edge: Theme.glint }
        Grain { width: m.w; height: m.h; slantRight: m.h * m.k; strength: 0; sheen: Theme.gloss }
        SlantBox { width: 390; height: m.h; slant: 84; flatLeft: true; loose: true; round: 18; color: Theme.deepIn; color2: Theme.deepIn2 }
        SlantBox { x: 303; width: 8 + slant; height: m.h; slant: 84; round: 0; color: Theme.metalTop; color2: Theme.metalBottom }
        // the groups
        MockT { x: 36; y: 34; text: "Start"; font.pixelSize: 40; font.weight: Font.DemiBold }
        Repeater {
            model: [{ name: "Favourites", facet: "pin" }].concat(D.groups).concat([{ name: "Everything", facet: "apps" }])
            Item { id: t; required property var modelData; required property int index
                readonly property bool on: index === 0
                y: 112 + index * 66; width: 330; height: 60
                SlantBox { visible: t.on; width: 318; height: 60; flatLeft: true; loose: true; round: 9; color: Theme.accentOnDark }
                Icon { x: 36; anchors.verticalCenter: parent.verticalCenter; facet: t.modelData.facet; size: 26; ownInk: t.on ? "#ffffff" : Theme.plateText }
                MockT { x: 80; anchors.verticalCenter: parent.verticalCenter; text: t.modelData.name; font.pixelSize: 24; font.weight: t.on ? Font.DemiBold : Font.Medium } }
        }
        Row { x: 28; y: m.h - 78; spacing: 6
            Repeater { model: D.power; Item { required property var modelData; width: 62; height: 52; SlantBox { width: 74; height: 52; round: 9; color: Qt.rgba(1,1,1,0.12) } Icon { x: 26; anchors.verticalCenter: parent.verticalCenter; facet: modelData[1]; size: 22; ownInk: Theme.plateText } } } }
        // search
        Icon { x: 440; y: 50; facet: "search"; size: 28; tint: Theme.dim }
        MockT { x: 486; y: 45; text: "Type to find anything"; color: Theme.dim; font.pixelSize: 28 }
        Rectangle { x: 436; y: 96; width: 930; height: 2; color: Theme.accent }
        // big keys
        Repeater {
            model: [["Steam","controller"],["Google Chrome","internet"],["Files","files"],["BandBox","music"],["Discord","chat"],["Alloy Mail","send"],["Alloy Photos","photo"],["Alloy Write","list-bullet"],["Store","store"],["Settings","settings"]]
            Item { id: a; required property var modelData; required property int index
                readonly property int r: Math.floor(index / 5)
                readonly property bool on: index === 0
                x: 424 + (index % 5) * 186 - r * 32; y: 132 + r * 172
                SlantBox { y: 6; x: -3; width: 194; height: 156; slant: 30; round: 12; color: Qt.rgba(0.05,0.09,0.11,0.12) }
                SlantBox { width: 194; height: 156; slant: 30; round: 12; color: a.on ? Theme.accent : Theme.plateLight; color2: a.on ? Qt.darker(Theme.accent, 1.25) : Theme.plateLight2 }
                Icon { x: 97 - width / 2; y: 34; facet: a.modelData[1]; size: 50; ownInk: a.on ? "#ffffff" : "transparent"; tint: a.on ? "#ffffff" : "transparent" }
                MockT { x: 6; width: 178; y: 104; horizontalAlignment: Text.AlignHCenter; text: a.modelData[0]; color: a.on ? "#ffffff" : Theme.text; font.pixelSize: 21; font.weight: Font.DemiBold } }
        }
        MockT { x: 400; y: 496; text: "Jump back in"; color: Theme.text; font.pixelSize: 24; font.weight: Font.DemiBold }
        Repeater {
            model: D.games().slice(0, 3)
            Item { id: g; required property var modelData; required property int index
                x: 368 + index * 312; y: 536
                MockArt { width: 330; height: 170; slant: 34; source: g.modelData[2]; shade: 0.8 }
                MockT { x: 28; y: 112; width: 270; text: g.modelData[0]; color: "#ffffff"; font.pixelSize: 21; font.weight: Font.DemiBold }
                MockT { x: 24; y: 138; text: g.modelData[1]; color: "#dfe7ea"; font.pixelSize: 16 } }
        }
        Repeater {
            model: D.files.slice(0, 3)
            Item { id: f; required property var modelData; required property int index
                x: 356 + index * 312; y: 740
                SlantBox { x: -24; width: 318; height: 84; slant: 17; round: 9; color: Theme.card }
                Icon { x: 14; y: 28; facet: f.modelData[2]; size: 28 }
                MockT { x: 58; y: 17; width: 225; text: f.modelData[0]; color: Theme.text; font.pixelSize: 20; font.weight: Font.DemiBold }
                MockT { x: 58; y: 44; width: 225; text: f.modelData[1]; color: Theme.dim; font.pixelSize: 17 } }
        }
    }
}
