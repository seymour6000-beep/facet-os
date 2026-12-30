import QtQuick
import QtQuick.Shapes
import Quickshell

// Mock-ups only (2.7): six ways for a notification to come in.
Item {
    id: m
    property int which: 1
    parent: PreviewEnv.root
    z: which === 1 ? 9 : 11
    anchors.fill: parent
    readonly property int yb: height - 62
    readonly property color ink: "#f4f6f7"
    readonly property color soft: "#c0cbd1"

    component T: Text { font.family: Theme.font; font.weight: Font.DemiBold; textFormat: Text.PlainText; color: Theme.text; font.pixelSize: 20 }
    component Face: Item {                                   // who it's from, with the app on the corner
        id: fc
        property string letter: "S"
        property string app: "chat"
        width: 84; height: 72
        SlantBox { anchors.fill: parent; slant: 22; round: 9; color: "#d98a5f"; color2: "#a85a33" }
        T { anchors.centerIn: parent; text: fc.letter; color: "#ffffff"; font.pixelSize: 38; font.weight: Font.Bold }
        SlantBox { x: parent.width - 34; y: parent.height - 24; width: 40; height: 30; slant: 9; round: 5; color: Theme.accentOnDark; color2: Qt.darker(Theme.accentOnDark, 1.2) }
        Icon { x: parent.width - 23; y: parent.height - 18; facet: fc.app; size: 18; ownInk: "#ffffff" }
    }
    component Key: Item {
        id: ky
        property string text
        property bool main: false
        property bool dark: false
        width: kt.implicitWidth + 58; height: 44
        SlantBox { anchors.fill: parent; slant: 16; round: 7; color: ky.main ? Theme.accentOnDark : ky.dark ? Qt.rgba(1,1,1,0.13) : Theme.plateLight; color2: ky.main ? Qt.darker(Theme.accentOnDark, 1.25) : ky.dark ? color : Theme.plateLight2 }
        T { id: kt; anchors.centerIn: parent; text: ky.text; font.pixelSize: 18; color: ky.main || ky.dark ? "#ffffff" : Theme.text }
    }
    component Reply: Item {
        id: rp
        property bool dark: false
        height: 44
        SlantBox { anchors.fill: parent; slant: 16; round: 7; metal: false; color: rp.dark ? Qt.rgba(1,1,1,0.10) : Qt.rgba(0.05,0.1,0.13,0.08); edge: rp.dark ? Qt.rgba(1,1,1,0.22) : Qt.rgba(0.05,0.1,0.13,0.22) }
        T { x: 30; anchors.verticalCenter: parent.verticalCenter; text: "Reply to Sam"; font.pixelSize: 18; font.weight: Font.Medium; color: rp.dark ? m.soft : Theme.dim }
        Icon { anchors.right: parent.right; anchors.rightMargin: 28; anchors.verticalCenter: parent.verticalCenter; facet: "send"; size: 20; ownInk: rp.dark ? "#ffffff" : Theme.accent }
    }
    component Words: Column {
        id: wd
        property bool dark: false
        property int lines: 2
        spacing: 2
        T { width: parent.width; text: "Sam Keller"; font.pixelSize: 24; color: wd.dark ? m.ink : Theme.text }
        T { width: parent.width; text: "Running ten minutes late. Can you save me a seat near the front?"; font.pixelSize: 20; font.weight: Font.Medium; color: wd.dark ? m.ink : Theme.text; wrapMode: Text.Wrap; maximumLineCount: wd.lines; elide: Text.ElideRight }
        T { text: "Messages, from your iPhone"; font.pixelSize: 16; font.weight: Font.Medium; color: wd.dark ? m.soft : Theme.dim }
    }
    component Glass0: SlantBox { metal: false; color: Theme.glassDeep; color2: Theme.glassDeep2; edge: Theme.glint }
    component Drop: Repeater {                               // a soft shadow for a slanted card
        id: dr
        property real sl: 60
        property bool flat: false
        model: 7
        SlantBox { required property int index; readonly property int d: 3 + index * 5; x: -d; y: -d + 10; width: (parent ? parent.width : 0) + d * 2; height: (parent ? parent.height : 0) + d * 2; slant: dr.sl; flatRight: dr.flat; loose: true; round: 12 + d; metal: false; color: Qt.rgba(0.02,0.05,0.07,0.045) }
    }

    // 1 ── Rise: dark glass climbs up behind the clock, on the clock's own slopes
    Item {
        visible: m.which === 1
        width: 1120; height: 268
        x: (m.width - width) / 2; y: m.yb - height + 4
        Repeater { model: 8; Shape { required property int index; readonly property real d: 2 + index * 4; anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
            ShapePath { strokeWidth: 0; strokeColor: "transparent"; fillColor: Qt.rgba(0.02,0.05,0.07,0.04); PathSvg { path: "M" + (-d) + " 268L" + (141 - d) + " " + (10 - d) + "Q" + (147 - d) + " " + (-d) + " 158 " + (-d) + "H962Q" + (973 + d) + " " + (-d) + " " + (979 + d) + " " + (10 - d) + "L" + (1120 + d) + " 268Z" } } } }
        Shape {
            anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
            ShapePath { strokeWidth: 1; strokeColor: Theme.glint; fillGradient: LinearGradient { y2: 268; GradientStop { position: 0; color: Theme.glassDeep } GradientStop { position: 1; color: Theme.glassDeep2 } } PathSvg { path: "M0 268L141 10Q147 0 158 0H962Q973 0 979 10L1120 268Z" } }
            ShapePath { strokeWidth: 0; strokeColor: "transparent"; fillGradient: LinearGradient { y2: 7; GradientStop { position: 0; color: Theme.rail } GradientStop { position: 1; color: Theme.rail2 } } PathSvg { path: "M141 10Q147 0 158 0H962Q973 0 979 10L977 7H143Z" } }
        }
        Rectangle { x: 160; y: 0; width: 560; height: 5; color: Theme.pal.light }
        Face { x: 172; y: 34 }
        Words { x: 286; y: 28; width: 560; dark: true }
        T { x: 878; y: 28; text: "2 more"; font.pixelSize: 17; color: m.soft }
        Reply { x: 152; y: 152; width: 430; dark: true }
        Key { x: 596; y: 152; text: "Mark as read"; dark: true }
        Key { x: 772; y: 152; text: "Open"; main: true }
    }

    // 2 ── Shelf: one low strip on top of the taskbar, everything on a line
    Item {
        visible: m.which === 2
        width: 1500; height: 92
        x: m.width - width; y: m.yb - height
        Repeater { model: 8; SlantBox { required property int index; readonly property real d: 2 + index * 3; x: -d; y: -d; width: parent.width + d; height: parent.height + d; slant: 50; flatRight: true; round: 9 + d; feet: true; metal: false; color: Qt.rgba(0.02,0.05,0.07,0.035) } }
        SlantBox { anchors.fill: parent; slant: 50; flatRight: true; round: 9; feet: true; metal: false; color: Theme.glassSheet; color2: Theme.glassSheet2; edge: "#ffffff" }
        Rectangle { x: 56; y: 0; width: parent.width - 56; height: 4; gradient: Gradient { GradientStop { position: 0; color: Theme.rail } GradientStop { position: 1; color: Theme.rail2 } } }
        Rectangle { x: 56; y: 0; width: 900; height: 4; color: Theme.accent }
        Face { x: 66; y: 11 }
        Column { x: 176; anchors.verticalCenter: parent.verticalCenter; width: 610
            T { text: "Sam Keller"; font.pixelSize: 22 }
            T { width: parent.width; text: "Running ten minutes late. Can you save me a seat near the front?"; font.pixelSize: 19; font.weight: Font.Medium; elide: Text.ElideRight } }
        Reply { x: 800; y: 24; width: 330 }
        Key { x: 1140; y: 24; text: "Open"; main: true }
        SlantBox { x: 1262; y: 24; width: 118; height: 44; slant: 16; round: 7; color: Theme.plateLight; color2: Theme.plateLight2 }
        T { x: 1290; y: 34; text: "2 more"; font.pixelSize: 18 }
        Icon { x: 1420; y: 36; facet: "close"; size: 18; ownInk: Theme.text }
    }

    // 3 ── Spine: a metal spine on the edge of the screen holds everyone waiting; the open one folds out of it
    Item {
        visible: m.which === 3
        width: 760; height: 252
        x: m.width - width; y: m.yb - height - 40
        Drop { sl: 104; flat: true }
        SlantBox { width: parent.width - 60; height: parent.height; slant: 104; flatRight: true; round: 12; loose: false; metal: false; color: Theme.glassSheet; color2: Theme.glassSheet2; edge: "#ffffff" }
        Rectangle { x: parent.width - 96; width: 96; height: parent.height; gradient: Gradient { GradientStop { position: 0; color: Theme.metalTop } GradientStop { position: 1; color: Theme.metalBottom } } }
        Grain { x: parent.width - 96; width: 96; height: parent.height; strength: Theme.grain; sheen: Theme.sheen * 0.6 }
        Rectangle { x: parent.width - 98; width: 2; height: parent.height; color: Qt.rgba(0,0,0,0.25) }
        Repeater { model: [["chat", true], ["video", false], ["warning", false]]
            Item { required property var modelData; required property int index; x: 672; y: 12 + index * 78; width: 80; height: 72
                SlantBox { visible: modelData[1]; anchors.fill: parent; slant: 20; round: 9; color: Theme.accentOnDark; color2: Qt.darker(Theme.accentOnDark, 1.25) }
                Icon { anchors.centerIn: parent; facet: modelData[0]; size: 32; ownInk: modelData[1] ? "#ffffff" : Theme.text } } }
        Rectangle { x: 660; y: 12; width: 4; height: 72; color: Theme.accent }
        Face { x: 114; y: 26 }
        Words { x: 226; y: 22; width: 410; lines: 3 }
        Reply { x: 46; y: 184; width: 350 }
        Key { x: 408; y: 184; text: "Read" }
        Key { x: 520; y: 184; text: "Open"; main: true }
    }

    // 4 ── Hang: the clock's block, upside down, let down from the top of the screen
    Item {
        visible: m.which === 4
        width: 1000; height: 212
        x: (m.width - width) / 2; y: 0
        Repeater { model: 8; Shape { required property int index; readonly property real d: 2 + index * 4; anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
            ShapePath { strokeWidth: 0; strokeColor: "transparent"; fillColor: Qt.rgba(0.02,0.05,0.07,0.04); PathSvg { path: "M" + (-d) + " 0L" + (102 - d) + " " + (198 + d) + "Q" + (107 - d) + " " + (208 + d) + " 118 " + (208 + d) + "H882Q" + (893 + d) + " " + (208 + d) + " " + (898 + d) + " " + (198 + d) + "L" + (1000 + d) + " 0Z" } } } }
        Shape {
            anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
            ShapePath { strokeWidth: 1; strokeColor: "#ffffff"; fillGradient: LinearGradient { y2: 208; GradientStop { position: 0; color: Theme.metalTop } GradientStop { position: 1; color: Theme.metalBottom } } PathSvg { path: "M0 0L102 198Q107 208 118 208H882Q893 208 898 198L1000 0Z" } }
        }
        Face { x: 100; y: 28 }
        Words { x: 212; y: 22; width: 610 }
        T { x: 850; y: 22; text: "2 more"; font.pixelSize: 17; color: Theme.dim }
        Item { x: 116; y: 146; width: 780; height: 44
            Reply { width: 420 }
            Key { x: 432; text: "Mark as read" }
            Key { x: 610; text: "Open"; main: true } }
        SlantBox { x: 126; y: 200; width: 520; height: 5; slant: 2; round: 1; color: Theme.accent }
    }

    // 5 ── Deck of cards: glass cards on the slant, the ones waiting showing behind
    Item {
        visible: m.which === 5
        width: 780; height: 330
        x: m.width - width - 34; y: m.yb - height - 34
        Item { x: 78; y: 0; width: 700; height: 120
            Drop { sl: 66 }
            SlantBox { anchors.fill: parent; slant: 66; round: 12; metal: false; color: "#cfb43a"; color2: "#a88a1e" }
            Icon { x: 74; y: 12; facet: "warning"; size: 22; ownInk: "#1c2328" }
            T { x: 110; y: 10; text: "Snowfall warning, Amherst"; font.pixelSize: 18; color: "#1c2328" } }
        Item { x: 50; y: 46; width: 700; height: 120
            Drop { sl: 66 }
            SlantBox { anchors.fill: parent; slant: 66; round: 12; metal: false; color: Theme.metalTop; color2: Theme.metalBottom; edge: "#ffffff" }
            Icon { x: 74; y: 12; facet: "video"; size: 22; ownInk: Theme.text }
            T { x: 110; y: 10; text: "Clip saved, Forza Horizon 5"; font.pixelSize: 18 } }
        Item { x: 0; y: 92; width: 722; height: 234
            Drop { sl: 128 }
            SlantBox { anchors.fill: parent; slant: 128; round: 12; metal: false; color: Theme.glassDeep; color2: Theme.glassDeep2; edge: Theme.glint }
            SlantBox { x: 4; y: 4; width: 262; height: 226; slant: 124; round: 9; color: "#d98a5f"; color2: "#a0522d" }
            T { x: 100; y: 62; text: "S"; font.pixelSize: 84; font.weight: Font.Bold; color: "#ffffff" }
            Words { x: 282; y: 20; width: 380; dark: true }
            Item { x: 176; y: 172; width: 460
                Reply { width: 320; dark: true }
                Key { x: 330; text: "Open"; main: true } }
            SlantBox { x: 262 - 118; y: 226; width: 330; height: 4; slant: 2; round: 1; color: Theme.pal.light } }
    }

    // 6 ── Keys: each one lands as a small key; point at it and it opens
    Item {
        visible: m.which === 6
        width: 640; height: 390
        x: m.width - width; y: m.yb - height - 30
        Repeater { model: [["warning", "Snowfall warning", "Weather", "#e0bd3a", "#b8941f", "#1c2328"], ["video", "Clip saved", "Forza Horizon 5", "", "", ""]]
            Item { required property var modelData; required property int index
                x: 640 - width - 30 - (2 - index) * 0; y: index * 74; width: 372; height: 64
                Drop { sl: 35 }
                SlantBox { anchors.fill: parent; slant: 35; round: 9; metal: false; color: Theme.glassDeep; color2: Theme.glassDeep2; edge: Theme.glint }
                SlantBox { x: 4; y: 4; width: 88; height: 56; slant: 31; round: 7; color: modelData[3] || Theme.metalTop; color2: modelData[4] || Theme.metalBottom }
                Icon { x: 35; y: 19; facet: modelData[0]; size: 27; ownInk: modelData[5] || Theme.text }
                T { x: 104; y: 9; text: modelData[1]; font.pixelSize: 19; color: m.ink }
                T { x: 104; y: 34; text: modelData[2]; font.pixelSize: 16; font.weight: Font.Medium; color: m.soft } } }
        Item { x: 0; y: 150; width: 610; height: 234
            Drop { sl: 128 }
            SlantBox { anchors.fill: parent; slant: 128; round: 12; metal: false; color: Theme.glassDeep; color2: Theme.glassDeep2; edge: Theme.glint }
            SlantBox { x: 97; y: 4; width: 509; height: 56; slant: 31; round: 9; color: Theme.metalTop; color2: Theme.metalBottom }
            Icon { x: 142; y: 19; facet: "chat"; size: 27; ownInk: Theme.text }
            T { x: 184; y: 18; text: "Sam Keller"; font.pixelSize: 22 }
            T { x: 440; y: 21; text: "iPhone"; font.pixelSize: 17; color: Theme.dim; font.weight: Font.Medium }
            Icon { x: 556; y: 22; facet: "close"; size: 17; ownInk: Theme.text }
            T { x: 112; y: 78; width: 420; text: "Running ten minutes late. Can you save me a seat near the front?"; wrapMode: Text.Wrap; color: m.ink; font.weight: Font.Medium }
            Item { x: 50; y: 170; width: 500
                Reply { width: 320; dark: true }
                Key { x: 330; text: "Open"; main: true } }
            SlantBox { x: 14; y: 228; width: 300; height: 4; slant: 2; round: 1; color: Theme.pal.light } }
    }
}
