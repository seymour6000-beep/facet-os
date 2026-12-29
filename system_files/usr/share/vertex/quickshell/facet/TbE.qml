import QtQuick
import "TbData.js" as D
Item {
    id: m
    anchors.fill: parent
    readonly property int h: 80
    readonly property int y0: height - h
    Rectangle { y: m.y0; width: m.width; height: m.h; gradient: Gradient { GradientStop { position: 0; color: Theme.glassSheet } GradientStop { position: 1; color: Theme.glassSheet2 } } }
    Rectangle { y: m.y0; width: m.width; height: 2; gradient: Gradient { GradientStop { position: 0; color: Theme.rail } GradientStop { position: 1; color: Theme.rail2 } } }
    component Key: Item {
        id: k
        property color a: Theme.plateLight
        property color b: Theme.plateLight2
        property bool down: false
        height: 58
        SlantBox { y: 6; x: -3; width: parent.width; height: parent.height; slant: 22; round: 11; color: Qt.rgba(0.02,0.05,0.07,0.28); visible: !k.down }
        SlantBox { y: 3; x: -1; width: parent.width; height: parent.height; slant: 22; round: 11; color: Qt.darker(k.b, 1.45) }
        SlantBox { y: k.down ? 3 : -2; width: parent.width; height: parent.height; slant: 22; round: 11; color: k.a; color2: k.b; edge: Qt.rgba(1,1,1,Theme.light ? 0.8 : 0.16) }
    }
    Key { x: 18; y: m.y0 + 11; width: 104; a: Theme.plateTop; b: Theme.plateBottom }
    FacetLogo { x: 52; y: m.y0 + 21; width: 34; height: 34; ink: "#ffffff" }
    Row {
        x: 138; y: m.y0 + 11; spacing: 4
        Repeater {
            model: D.apps
            Key {
                required property var modelData
                readonly property bool front: modelData[3]
                readonly property bool open: modelData[2] > 0
                down: front
                width: open ? lb.implicitWidth + 104 : 88
                a: front ? Theme.accent : Theme.plateLight; b: front ? Qt.darker(Theme.accent, 1.3) : Theme.plateLight2
                Icon { x: parent.open ? 30 : (parent.width - width) / 2; y: parent.front ? 18 : 13; facet: parent.modelData[1]; size: 29; tint: parent.front ? "#ffffff" : "transparent" }
                TbT { id: lb; visible: parent.open; x: 70; y: parent.front ? 19 : 14; text: parent.modelData[0]; color: parent.front ? "#ffffff" : Theme.text; font.pixelSize: 21 }
            }
        }
    }
    Row {
        anchors.right: parent.right; anchors.rightMargin: 18; y: m.y0 + 11; spacing: 4
        Key { width: 134; Icon { x: 30; y: 13; facet: "weather-partly"; size: 28 } TbT { x: 70; y: 14; text: "-3°"; font.pixelSize: 21 } }
        Key { width: 124; Icon { x: 30; y: 14; facet: "sound"; size: 26 } TbT { x: 66; y: 14; text: "62"; font.pixelSize: 21 } }
        Key { width: 218; TbT { x: 32; y: 4; text: "7:42 PM"; font.pixelSize: 24 } TbT { x: 28; y: 31; text: "Mon, Dec 21"; font.pixelSize: 15; color: Theme.dim; font.weight: Font.Medium } }
        Key { width: 92; Icon { x: 34; y: 15; facet: "power"; size: 25 } }
    }
}
