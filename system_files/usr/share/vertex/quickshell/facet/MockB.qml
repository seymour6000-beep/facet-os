import QtQuick
import "MockData.js" as D
// "Blades": every group is its own slanted sheet, standing side by side
Item {
    id: m
    anchors.fill: parent
    readonly property int h: height - 62
    readonly property real k: 0.55
    readonly property int w: 452
    readonly property real lean: h * k
    function foot(i) { return i * w + 24; }       // where blade i's foot starts
    function at(i, y) { return foot(i) + (h - y) * k; }    // its left edge at a height
    Repeater { model: 7; SlantBox { required property int index; x: m.foot(5); width: 8 + index * 9 + slant; height: m.h; slant: m.lean; round: 0; color: Qt.rgba(0.03,0.06,0.08,0.05) } }
    SlantBox { x: 0; width: m.at(0, 0); height: m.h; slant: m.lean; flatLeft: true; round: 0; color: Theme.deepTop; color2: Theme.deepBottom }
    Repeater {
        model: 5
        Item {
            id: b
            required property int index
            readonly property bool pale: index === 4
            anchors.fill: parent
            SlantBox { x: m.foot(b.index); width: m.w + slant; height: m.h; slant: m.lean; round: 0
                color: b.pale ? Theme.sheetTop : Qt.lighter(Theme.deepTop, 1 + b.index * 0.16); color2: b.pale ? Theme.sheetBottom : Qt.lighter(Theme.deepBottom, 1 + b.index * 0.2) }
        }
    }
    // the first blade carries the game you played last
    MockArt { x: m.foot(0) + 6 + 700 * m.k; y: 0; width: m.w - 6 + slant; height: m.h - 700; slant: height * m.k; round: 0; source: D.games()[0][2]; shade: 0.75 }
    Repeater {
        model: 5
        SlantBox { required property int index; x: m.foot(index + 1) - 4; width: 8 + slant; height: m.h; slant: m.lean; round: 0; color: Theme.metalTop; color2: Theme.metalBottom }
    }
    SlantBox { x: m.foot(0) - 4; width: 8 + slant; height: m.h; slant: m.lean; round: 0; color: Theme.metalTop; color2: Theme.metalBottom }
    // search, on the solid corner
    MockT { x: 48; y: 60; text: "Start"; font.pixelSize: 64; font.weight: Font.DemiBold }
    SlantBox { y: 160; width: 640; height: 66; flatLeft: true; round: 10; color: Qt.rgba(1,1,1,0.10) }
    Icon { x: 48; y: 180; facet: "search"; size: 26; tint: Theme.plateDim }
    MockT { x: 92; y: 176; text: "Type to find anything"; font.pixelSize: 26; color: Theme.plateDim }
    Column {
        x: 48; y: 268; spacing: 0
        Repeater { model: D.power; Item { required property var modelData; width: 260; height: 56
            Icon { anchors.verticalCenter: parent.verticalCenter; facet: modelData[1]; size: 23; ownInk: Theme.plateText } MockT { x: 46; anchors.verticalCenter: parent.verticalCenter; text: modelData[0]; font.pixelSize: 22 } } }
    }
    MockT { x: m.at(0, 560) + 46; y: 560; text: D.games()[0][0]; width: 380; font.pixelSize: 28; font.weight: Font.DemiBold }
    MockT { x: m.at(0, 600) + 46; y: 598; text: "Played today"; color: Theme.plateDim; font.pixelSize: 19 }
    SlantBox { x: m.at(0, 636) + 28; y: 634; width: 170; height: 52; round: 9; loose: true; color: Theme.accentOnDark; MockT { anchors.centerIn: parent; text: "Play"; font.weight: Font.DemiBold } }
    Repeater {
        model: D.groups
        Item {
            id: g
            required property var modelData
            required property int index
            readonly property int y0: index === 0 ? 760 : 150
            MockT { x: m.at(g.index, g.y0) + 46; y: g.y0; text: g.modelData.name; font.pixelSize: 34; font.weight: Font.DemiBold; color: Theme.pal.light }
            Repeater {
                model: g.modelData.apps
                Item {
                    id: a
                    required property var modelData
                    required property int index
                    readonly property bool on: g.index === 1 && index === 0
                    y: g.y0 + 72 + index * 82
                    x: m.at(g.index, y + 38)
                    width: m.w; height: 76
                    SlantBox { visible: a.on; x: 8 - slant / 2; width: m.w - 16 + slant; height: 76; round: 0; color: Theme.accentOnDark }
                    Icon { x: 46; anchors.verticalCenter: parent.verticalCenter; facet: a.modelData[1]; size: 36; ownInk: a.on ? "#ffffff" : Theme.plateText }
                    MockT { x: 102; anchors.verticalCenter: parent.verticalCenter; text: a.modelData[0]; font.pixelSize: 27; font.weight: a.on ? Font.DemiBold : Font.Medium }
                }
            }
        }
    }
    // the light blade: files and games
    MockT { x: m.at(4, 150) + 46; y: 150; text: "Recent"; color: Theme.text; font.pixelSize: 34; font.weight: Font.DemiBold }
    Repeater {
        model: D.files
        Item { id: f; required property var modelData; required property int index
            y: 226 + index * 82; x: m.at(4, y + 36)
            Icon { x: 46; y: 20; facet: f.modelData[2]; size: 30 }
            MockT { x: 96; y: 10; width: 340; text: f.modelData[0]; color: Theme.text; font.weight: Font.DemiBold }
            MockT { x: 96; y: 38; text: f.modelData[1]; color: Theme.dim; font.pixelSize: 18 } }
    }
    Repeater {
        model: D.games().slice(1)
        Item { id: gm; required property var modelData; required property int index
            y: 620 + index * 236
            x: m.at(4, y + 166)
            MockArt { x: 28; width: m.w - 48 + 91; height: 166; slant: 91; source: gm.modelData[2] }
            MockT { x: 20; y: 174; text: gm.modelData[0]; color: Theme.text; font.pixelSize: 21; font.weight: Font.DemiBold; visible: true } }
    }
}
