import QtQuick
import "TbData.js" as D
Item {
    id: m
    anchors.fill: parent
    readonly property int h: 62
    readonly property int y0: height - h
    readonly property var open: D.apps.filter(a => a[2] > 0)
    readonly property var rest: D.apps.filter(a => a[2] === 0)
    Rectangle { y: m.y0; width: m.width; height: m.h; gradient: Gradient { GradientStop { position: 0; color: Theme.glassSheet } GradientStop { position: 1; color: Theme.glassSheet2 } } }
    Rectangle { y: m.y0; width: m.width; height: 2; gradient: Gradient { GradientStop { position: 0; color: Theme.rail } GradientStop { position: 1; color: Theme.rail2 } } }
    Rectangle { y: m.height - 10; width: m.width; height: 10; gradient: Gradient { GradientStop { position: 0; color: Theme.metalTop } GradientStop { position: 1; color: Theme.metalBottom } } }
    Rectangle { y: m.height - 10; width: m.width; height: 1; color: Theme.glint }
    // Start: a metal wedge
    SlantBox { y: m.y0 - 10; width: 132; height: m.h + 10; slant: 40; flatLeft: true; feet: true; round: 10; color: Theme.plateTop; color2: Theme.plateBottom }
    FacetLogo { x: 34; y: m.y0 + 12; width: 34; height: 34; ink: Theme.plateText }
    Row {
        x: 136; y: m.y0 + 4; spacing: 4
        Repeater { model: m.rest; Item { required property var modelData; width: 62; height: 46; Icon { anchors.centerIn: parent; facet: modelData[1]; size: 28 } } }
    }
    Repeater {
        model: m.open
        Item {
            id: t
            required property var modelData
            required property int index
            readonly property bool front: modelData[3]
            readonly property int hh: front ? 72 : 48
            x: 408 + index * 262; y: m.height - 9 - hh; width: 278; height: hh; z: front ? 5 : 1
            SlantBox { visible: t.front; x: -4; y: -4; width: parent.width + 8; height: parent.height + 4; slant: 28; feet: true; round: 14; color: Qt.rgba(0.03,0.06,0.08,0.16) }
            SlantBox { anchors.fill: parent; slant: t.front ? 28 : 19; feet: true; round: 10; color: t.front ? Theme.accent : Theme.plateLight; color2: t.front ? Qt.darker(Theme.accent, 1.3) : Theme.plateLight2 }
            Icon { x: 42; anchors.verticalCenter: parent.verticalCenter; facet: t.modelData[1]; size: t.front ? 30 : 26; tint: t.front ? "#ffffff" : "transparent" }
            TbT { x: 86; anchors.verticalCenter: parent.verticalCenter; text: t.modelData[0]; color: t.front ? "#ffffff" : Theme.text; font.pixelSize: t.front ? 22 : 20 }
            Row { visible: t.modelData[2] > 1; x: 86; y: t.hh - 14; spacing: 5; Repeater { model: t.modelData[2]; Rectangle { width: 18; height: 3; radius: 1.5; color: "#ffffff" } } }
        }
    }
    Row {
        anchors.right: parent.right; anchors.rightMargin: 34; y: m.y0 + 2; height: 50; spacing: 30
        Row { spacing: 9; anchors.verticalCenter: parent.verticalCenter; Icon { facet: "weather-partly"; size: 28; anchors.verticalCenter: parent.verticalCenter } TbT { text: "-3°"; font.pixelSize: 22; anchors.verticalCenter: parent.verticalCenter } }
        Icon { facet: "wifi-4"; names: ["network-wired"]; size: 24; anchors.verticalCenter: parent.verticalCenter; visible: false }
        Row { spacing: 9; anchors.verticalCenter: parent.verticalCenter; Icon { facet: "sound"; size: 25; anchors.verticalCenter: parent.verticalCenter } TbT { text: "62"; font.pixelSize: 21; anchors.verticalCenter: parent.verticalCenter } }
        Column { anchors.verticalCenter: parent.verticalCenter; TbT { text: "7:42 PM"; font.pixelSize: 24; anchors.right: parent.right } TbT { text: "Mon, Dec 21"; color: Theme.dim; font.pixelSize: 15; font.weight: Font.Medium; anchors.right: parent.right } }
        Icon { facet: "power"; size: 24; anchors.verticalCenter: parent.verticalCenter }
    }
}
