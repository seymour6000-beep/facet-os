import QtQuick
import "MockData.js" as D
// "Deck": the taskbar rises into a wide, low sheet
Item {
    id: m
    anchors.fill: parent
    readonly property int h: 640
    readonly property int y0: height - 62 - h
    readonly property real k: 0.55
    readonly property color ink: Theme.plateText
    Repeater { model: 8; Rectangle { required property int index; y: m.y0 - 6 - index * 6; width: m.width; height: 6 + index * 6; color: Qt.rgba(0.03,0.06,0.08,0.035) } }
    SlantBox { y: m.y0; width: 1900 + slant; height: m.h; slant: m.h * m.k; flatLeft: true; round: 0; color: Theme.deepTop; color2: Theme.deepBottom }
    Grain { y: m.y0; width: 1900 + slantRight; height: m.h; slantRight: m.h * m.k; strength: 0; sheen: Theme.gloss }
    SlantBox { x: 1900; y: m.y0; width: m.width - 1900; height: m.h; slant: m.h * m.k; flatRight: true; round: 0; color: Theme.sheetTop; color2: Theme.sheetBottom }
    SlantBox { x: 1895; y: m.y0; width: 10 + slant; height: m.h; slant: m.h * m.k; round: 0; color: Theme.metalTop; color2: Theme.metalBottom }
    Rectangle { y: m.y0 - 3; width: m.width; height: 4; gradient: Gradient { GradientStop { position: 0; color: Theme.rail } GradientStop { position: 1; color: Theme.rail2 } } }

    // search
    SlantBox { x: 0; y: m.y0 + 34; width: 760; height: 66; flatLeft: true; round: 10; color: Qt.rgba(1,1,1,0.10) }
    Icon { x: 48; y: m.y0 + 54; facet: "search"; size: 26; tint: Theme.plateDim }
    MockT { x: 92; y: m.y0 + 50; text: "Type to find anything"; font.pixelSize: 26; color: Theme.plateDim }
    // apps: four groups of keys
    Repeater {
        model: D.groups
        Item {
            id: g
            required property var modelData
            required property int index
            x: 48 + index * 452
            y: m.y0 + 140
            MockT { text: g.modelData.name; color: Theme.pal.light; font.pixelSize: 21; font.weight: Font.DemiBold }
            Repeater {
                model: g.modelData.apps
                Item {
                    id: a
                    required property var modelData
                    required property int index
                    readonly property bool on: g.index === 0 && index === 0
                    y: 42 + index * 68; width: 430; height: 60
                    SlantBox { visible: a.on; x: -22; width: 400; height: 60; round: 10; loose: true; flatLeft: true; color: Theme.accentOnDark }
                    Icon { anchors.verticalCenter: parent.verticalCenter; facet: a.modelData[1]; size: 32; ownInk: a.on ? "#ffffff" : m.ink }
                    MockT { x: 50; anchors.verticalCenter: parent.verticalCenter; text: a.modelData[0]; font.pixelSize: 26; font.weight: a.on ? Font.DemiBold : Font.Medium }
                }
            }
        }
    }
    // games: big slanted pictures along the light side
    MockT { x: 2310; y: m.y0 + 36; text: "Jump back in"; color: Theme.text; font.pixelSize: 26; font.weight: Font.DemiBold }
    MockT { x: m.width - width - 48; y: m.y0 + 40; text: "All games"; color: Theme.accent; font.pixelSize: 20; font.weight: Font.DemiBold }
    Repeater {
        model: D.games()
        Item {
            id: gm
            required property var modelData
            required property int index
            readonly property int w: 300
            x: 2134 + index * (w + 0); y: m.y0 + 84; width: w + 130; height: 300
            MockArt { width: gm.w + 128; height: 250; slant: 250 * m.k; source: gm.modelData[2]; edge: gm.index === 0 ? Theme.accent : "transparent" }
            MockT { x: -4; y: 258; width: gm.w - 14; text: gm.modelData[0]; color: Theme.text; font.pixelSize: 21; font.weight: Font.DemiBold }
            MockT { x: -4; y: 284; text: gm.modelData[1]; color: Theme.dim; font.pixelSize: 17 }
        }
    }
    MockT { x: 2042; y: m.y0 + 418; text: "Recent files"; color: Theme.text; font.pixelSize: 21; font.weight: Font.DemiBold }
    Repeater {
        model: D.files
        Item {
            id: f
            required property var modelData
            required property int index
            x: 2030 + index * 340; y: m.y0 + 456; width: 330; height: 72
            SlantBox { x: -20; width: 366; height: 72; round: 9; loose: true; color: Theme.light ? Qt.rgba(1,1,1,0.72) : Qt.rgba(1,1,1,0.08) }
            Icon { x: 34; anchors.verticalCenter: parent.verticalCenter; facet: f.modelData[2]; size: 26 }
            MockT { x: 76; y: 12; width: 220; text: f.modelData[0]; color: Theme.text; font.pixelSize: 19; font.weight: Font.DemiBold }
            MockT { x: 76; y: 37; width: 210; text: f.modelData[1]; color: Theme.dim; font.pixelSize: 16 }
        }
    }
    Row {
        x: m.width - width - 40; y: m.y0 + 562; spacing: -12
        Repeater { model: D.power; SlantBox { required property var modelData; width: 168; height: 50; round: 9; loose: true; color: Theme.plateLight; color2: Theme.plateLight2
            Row { anchors.centerIn: parent; spacing: 10; Icon { facet: modelData[1]; size: 19; anchors.verticalCenter: parent.verticalCenter } MockT { text: modelData[0]; color: Theme.text; font.pixelSize: 19; font.weight: Font.DemiBold } } } }
    }
}
