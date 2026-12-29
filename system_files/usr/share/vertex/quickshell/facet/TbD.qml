import QtQuick
import "TbData.js" as D
Item {
    id: m
    anchors.fill: parent
    readonly property int h: 44
    readonly property int y0: height - h
    Rectangle { y: m.y0; width: m.width; height: m.h; gradient: Gradient { GradientStop { position: 0; color: Theme.glassDeep } GradientStop { position: 1; color: Theme.glassDeep2 } } }
    Rectangle { y: m.y0 - 4; width: m.width; height: 5; gradient: Gradient { GradientStop { position: 0; color: Theme.metalTop } GradientStop { position: 1; color: Theme.metalBottom } } }
    SlantBox { y: m.y0 + 1; width: 104; height: m.h - 1; slant: 24; flatLeft: true; round: 0; color: Theme.metalTop; color2: Theme.metalBottom }
    FacetLogo { x: 28; y: m.y0 + 9; width: 28; height: 28; ink: Theme.text }
    Row {
        x: 100; y: m.y0 + 1; spacing: -12
        Repeater {
            model: D.apps
            Item {
                id: a
                required property var modelData
                readonly property bool front: modelData[3]
                width: front ? lb.implicitWidth + 104 : 78; height: m.h - 1
                SlantBox { visible: a.front; anchors.fill: parent; slant: 24; round: 0; color: Theme.accentOnDark; color2: Qt.darker(Theme.accentOnDark, 1.25) }
                Icon { x: a.front ? 32 : (parent.width - width) / 2; anchors.verticalCenter: parent.verticalCenter; facet: a.modelData[1]; size: 25; ownInk: a.front ? "#ffffff" : a.modelData[2] > 0 ? Theme.plateText : Theme.plateDim }
                TbT { id: lb; visible: a.front; x: 70; anchors.verticalCenter: parent.verticalCenter; text: a.modelData[0]; color: "#ffffff"; font.pixelSize: 20 }
                SlantBox { visible: !a.front && a.modelData[2] > 0; x: (parent.width - width) / 2 - 7; y: -5; width: 34; height: 5; slant: 3; round: 0; color: Theme.accent }
            }
        }
    }
    Row {
        anchors.right: parent.right; anchors.rightMargin: 26; y: m.y0; height: m.h; spacing: 28
        Row { spacing: 8; anchors.verticalCenter: parent.verticalCenter; Icon { facet: "weather-partly"; size: 23; ownInk: Theme.plateText; anchors.verticalCenter: parent.verticalCenter } TbT { text: "-3°"; color: Theme.plateText; font.pixelSize: 19 } }
        Row { spacing: 8; anchors.verticalCenter: parent.verticalCenter; Icon { facet: "sound"; size: 22; ownInk: Theme.plateText; anchors.verticalCenter: parent.verticalCenter } TbT { text: "62"; color: Theme.plateText; font.pixelSize: 19 } }
        TbT { text: "Mon, Dec 21"; color: Theme.plateDim; font.pixelSize: 18; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
        TbT { text: "7:42 PM"; color: Theme.plateText; font.pixelSize: 22; anchors.verticalCenter: parent.verticalCenter }
        Icon { facet: "power"; size: 21; ownInk: Theme.plateText; anchors.verticalCenter: parent.verticalCenter }
    }
}
