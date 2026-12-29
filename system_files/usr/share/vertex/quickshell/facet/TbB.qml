import QtQuick
import "TbData.js" as D
Item {
    id: m
    anchors.fill: parent
    readonly property int h: 72
    readonly property int y0: height - h
    readonly property int gl: 270
    readonly property int gr: 640
    // metal, in two ends and thin rails above and below the glass
    component Metal: SlantBox { height: m.h; round: 0; color: Theme.metalTop; color2: Theme.metalBottom }
    Metal { y: m.y0; width: m.gl + 34; slant: 38; flatLeft: true }
    Metal { x: m.width - m.gr - 34; y: m.y0; width: m.gr + 34; slant: 38; flatRight: true }
    Rectangle { y: m.y0; x: m.gl; width: m.width - m.gl - m.gr; height: 7; color: Theme.metalTop }
    Rectangle { y: m.height - 7; x: m.gl - 36; width: m.width - m.gl - m.gr; height: 7; color: Theme.metalBottom }
    Grain { y: m.y0; width: m.gl + 34; slantRight: 38; height: m.h; strength: Theme.grain; sheen: Theme.sheen }
    Grain { x: m.width - m.gr - 34; y: m.y0; width: m.gr + 34; slantLeft: 38; height: m.h; strength: Theme.grain; sheen: Theme.sheen }
    Rectangle { y: m.y0; width: m.width; height: 2; gradient: Gradient { GradientStop { position: 0; color: Theme.rail } GradientStop { position: 1; color: Theme.rail2 } } }
    // the glass
    SlantBox { x: m.gl - 3; y: m.y0 + 7; width: m.width - m.gl - m.gr + 6 - 3; height: m.h - 14; slant: 31; round: 9; color: Theme.glassDeep; color2: Theme.glassDeep2; edge: Qt.rgba(0,0,0,0.45) }
    SlantBox { x: m.gl + 1; y: m.y0 + 9; width: m.width - m.gl - m.gr - 5; height: 16; slant: 8; round: 7; color: Qt.rgba(1,1,1,0.10); color2: Qt.rgba(1,1,1,0) }
    SlantBox { x: 14; y: m.y0 + 10; width: 92; height: 52; round: 9; loose: true; flatLeft: true; slant: 28; color: Theme.accent; color2: Qt.darker(Theme.accent, 1.3) }
    FacetLogo { x: 36; y: m.y0 + 20; width: 32; height: 32; ink: "#ffffff" }
    Column { x: 126; y: m.y0 + 11; TbT { text: "7:42 PM"; font.pixelSize: 25 } TbT { text: "Mon, Dec 21"; font.pixelSize: 15; color: Theme.dim; font.weight: Font.Medium } }
    Row {
        x: m.gl + 40; y: m.y0 + 7; spacing: 6
        Repeater {
            model: D.apps
            Item {
                id: a
                required property var modelData
                readonly property bool front: modelData[3]
                readonly property bool open: modelData[2] > 0
                width: open ? lb.implicitWidth + 104 : 74; height: 58
                SlantBox { visible: a.open; anchors.fill: parent; anchors.topMargin: 6; anchors.bottomMargin: 6; slant: 25; round: 8; color: a.front ? Qt.rgba(1,1,1,0.24) : Qt.rgba(1,1,1,0.09) }
                SlantBox { visible: a.front; x: 4; y: 48; width: parent.width - 26; height: 4; slant: 2; round: 0; color: Theme.pal.light }
                Icon { x: a.open ? 32 : (parent.width - width) / 2; anchors.verticalCenter: parent.verticalCenter; facet: a.modelData[1]; size: 28; ownInk: Theme.plateText }
                TbT { id: lb; visible: a.open; x: 72; anchors.verticalCenter: parent.verticalCenter; text: a.modelData[0]; color: Theme.plateText }
            }
        }
    }
    Row {
        anchors.right: parent.right; anchors.rightMargin: 30; y: m.y0; height: m.h; spacing: 34
        Row { spacing: 10; anchors.verticalCenter: parent.verticalCenter; Icon { facet: "weather-partly"; size: 30; anchors.verticalCenter: parent.verticalCenter } Column { TbT { text: "-3°"; font.pixelSize: 21 } TbT { text: "Amherst"; font.pixelSize: 14; color: Theme.dim; font.weight: Font.Medium } } }
        Row { spacing: 12; anchors.verticalCenter: parent.verticalCenter; Icon { facet: "sound"; size: 26; anchors.verticalCenter: parent.verticalCenter }
            Item { width: 150; height: 16; anchors.verticalCenter: parent.verticalCenter; SlantBox { anchors.fill: parent; slant: 8; round: 2; color: Qt.rgba(0,0,0,0.18) } SlantBox { width: 97; height: 16; slant: 8; round: 2; color: Theme.accent } } }
        Icon { facet: "bell"; size: 25; anchors.verticalCenter: parent.verticalCenter }
        Icon { facet: "power"; size: 25; anchors.verticalCenter: parent.verticalCenter }
    }
}
