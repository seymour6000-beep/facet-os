import QtQuick
import QtQuick.Shapes
import "TbData.js" as D
Item {
    id: m
    anchors.fill: parent
    readonly property int h: 60
    readonly property int y0: height - h
    readonly property real cx: width / 2
    Rectangle { y: m.y0; width: m.width; height: m.h; gradient: Gradient { GradientStop { position: 0; color: Theme.glassDeep } GradientStop { position: 1; color: Theme.glassDeep2 } } }
    Rectangle { y: m.y0 - 3; width: m.width; height: 5; gradient: Gradient { GradientStop { position: 0; color: Theme.metalTop } GradientStop { position: 1; color: Theme.metalBottom } } }
    Shape {
        x: m.cx - 330; y: m.y0 - 32; width: 660; height: m.h + 32; preferredRendererType: Shape.CurveRenderer
        ShapePath { strokeWidth: 0; strokeColor: "transparent"; fillColor: Qt.rgba(0.02,0.05,0.07,0.22); PathSvg { path: "M44 0Q50 -6 58 -6H602Q610 -6 616 0L664 92H-4Z" } }
        ShapePath { strokeWidth: 1.5; strokeColor: Theme.glint; fillGradient: LinearGradient { y1: 0; y2: 92; GradientStop { position: 0; color: Theme.metalTop } GradientStop { position: 1; color: Theme.metalBottom } } PathSvg { path: "M50 6Q54 0 62 0H598Q606 0 610 6L658 92H2Z" } }
    }
    Row { anchors.horizontalCenter: parent.horizontalCenter; y: m.y0 - 24; height: 76; spacing: 26
        Column { anchors.verticalCenter: parent.verticalCenter; TbT { text: "Monday"; font.pixelSize: 18; anchors.right: parent.right } TbT { text: "Dec 21"; font.pixelSize: 17; color: Theme.dim; font.weight: Font.Medium; anchors.right: parent.right } }
        TbT { text: "7:42"; font.pixelSize: 62; font.weight: Font.Bold; anchors.verticalCenter: parent.verticalCenter }
        Column { anchors.verticalCenter: parent.verticalCenter; TbT { text: "-3°"; font.pixelSize: 18 } TbT { text: "Amherst"; font.pixelSize: 17; color: Theme.dim; font.weight: Font.Medium } }
    }
    SlantBox { y: m.y0 + 2; width: 128; height: m.h - 2; slant: 32; flatLeft: true; round: 0; color: Theme.accentOnDark; color2: Qt.darker(Theme.accentOnDark, 1.3) }
    FacetLogo { x: 32; y: m.y0 + 14; width: 34; height: 34; ink: "#ffffff" }
    Row {
        x: 130; y: m.y0 + 2; spacing: -4
        Repeater {
            model: D.apps
            Item {
                id: a
                required property var modelData
                readonly property bool front: modelData[3]
                readonly property bool open: modelData[2] > 0
                width: open ? lb.implicitWidth + 100 : 76; height: m.h - 2
                SlantBox { visible: a.open; anchors.fill: parent; anchors.topMargin: 6; anchors.bottomMargin: 6; slant: 25; round: 8; color: a.front ? Theme.plateLight : Qt.rgba(1,1,1,0.10); color2: a.front ? Theme.plateLight2 : color }
                Icon { x: a.open ? 30 : (parent.width - width) / 2; anchors.verticalCenter: parent.verticalCenter; facet: a.modelData[1]; size: 27; ownInk: a.front ? Theme.text : Theme.plateText }
                TbT { id: lb; visible: a.open; x: 68; anchors.verticalCenter: parent.verticalCenter; text: a.modelData[0]; color: a.front ? Theme.text : Theme.plateText }
            }
        }
    }
    Row { anchors.right: parent.right; anchors.rightMargin: 32; y: m.y0 + 2; height: m.h - 2; spacing: 34
        Row { spacing: 14; anchors.verticalCenter: parent.verticalCenter; Icon { facet: "music"; size: 24; ownInk: Theme.plateText; anchors.verticalCenter: parent.verticalCenter } TbT { text: "Roll On, Alabama"; color: Theme.plateText; font.pixelSize: 19; anchors.verticalCenter: parent.verticalCenter } }
        Row { spacing: 12; anchors.verticalCenter: parent.verticalCenter; Icon { facet: "sound"; size: 25; ownInk: Theme.plateText; anchors.verticalCenter: parent.verticalCenter }
            Item { width: 140; height: 14; anchors.verticalCenter: parent.verticalCenter; SlantBox { anchors.fill: parent; slant: 7; round: 2; color: Qt.rgba(1,1,1,0.18) } SlantBox { width: 90; height: 14; slant: 7; round: 2; color: Theme.pal.light } } }
        Icon { facet: "bell"; size: 25; ownInk: Theme.plateText; anchors.verticalCenter: parent.verticalCenter }
        Icon { facet: "power"; size: 25; ownInk: Theme.plateText; anchors.verticalCenter: parent.verticalCenter }
    }
}
