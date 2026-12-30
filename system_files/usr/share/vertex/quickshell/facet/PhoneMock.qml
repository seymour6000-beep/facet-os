import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell

// Mock-ups only (2.8): five phone windows, all on what KDE Connect can do.
Item {
    id: m
    property int which: 1
    parent: PreviewEnv.root
    z: which === 2 ? 9 : 11
    anchors.fill: parent
    readonly property int yb: height - 62
    readonly property color ink: "#f4f6f7"
    readonly property color soft: "#c0cbd1"
    readonly property var pics: ["AlloyRedRock", "AlloyAurora", "AlloyOcean", "AlloyMountains", "AlloyLake", "AlloyForest"]
    property var pool: []
    readonly property var people: [["Sam Keller", "Can you save me a seat near the front?", "7:40", "S", "#d98a5f", "#a85a33", true], ["Mom", "Supper is at six on Sunday", "6:58", "M", "#2f8f9d", "#0b6878", true], ["Dave", "That last lap was unreal", "5:21", "D", "#7d8b94", "#54616a", false], ["Hockey group", "Ice time moved to 9", "Sun", "H", "#8a6fb0", "#5d4684", false]]

    component T: Text { font.family: Theme.font; font.weight: Font.DemiBold; textFormat: Text.PlainText; color: Theme.text; font.pixelSize: 19; elide: Text.ElideRight }
    component D: T { font.weight: Font.Medium; font.pixelSize: 17 }
    component Face: Item { id: fc; property var who: m.people[0]; property real sz: 52; width: sz * 1.2; height: sz
        SlantBox { anchors.fill: parent; slant: fc.sz * 0.3; round: 7; color: fc.who[4]; color2: fc.who[5] }
        T { anchors.centerIn: parent; text: fc.who[3]; color: "#fff"; font.pixelSize: fc.sz * 0.54; font.weight: Font.Bold } }
    component Key: Item { id: ky; property string text; property string icon; property bool main: false; property bool dark: false; width: kr.width + 48; height: 46
        SlantBox { anchors.fill: parent; slant: 17; round: 7; color: ky.main ? Theme.accentOnDark : ky.dark ? Qt.rgba(1,1,1,0.12) : Theme.plateLight; color2: ky.main ? Qt.darker(Theme.accentOnDark, 1.25) : ky.dark ? color : Theme.plateLight2 }
        Row { id: kr; anchors.centerIn: parent; spacing: 10
            Icon { visible: ky.icon !== ""; facet: ky.icon; size: 20; anchors.verticalCenter: parent.verticalCenter; ownInk: ky.main || ky.dark ? "#fff" : Theme.text }
            T { visible: ky.text !== ""; text: ky.text; font.pixelSize: 17; anchors.verticalCenter: parent.verticalCenter; color: ky.main || ky.dark ? "#fff" : Theme.text } } }
    component Tile: Item { id: tl; property string text; property string icon; property bool dark: false; width: 150; height: 84
        SlantBox { anchors.fill: parent; slant: 30; round: 9; color: tl.dark ? Qt.rgba(1,1,1,0.10) : Theme.plateLight; color2: tl.dark ? color : Theme.plateLight2 }
        Column { anchors.centerIn: parent; spacing: 5
            Icon { facet: tl.icon; size: 26; anchors.horizontalCenter: parent.horizontalCenter; ownInk: tl.dark ? "#fff" : Theme.text }
            T { text: tl.text; font.pixelSize: 16; anchors.horizontalCenter: parent.horizontalCenter; color: tl.dark ? "#fff" : Theme.text } } }
    component Reply: Item { id: rp; property bool dark: false; property string text: "Message Sam"; height: 48
        SlantBox { anchors.fill: parent; slant: 17; round: 7; metal: false; color: rp.dark ? Qt.rgba(1,1,1,0.10) : Qt.rgba(1,1,1,0.7); edge: rp.dark ? Qt.rgba(1,1,1,0.22) : Qt.rgba(0.05,0.1,0.13,0.22) }
        D { x: 32; anchors.verticalCenter: parent.verticalCenter; text: rp.text; color: rp.dark ? m.soft : Theme.dim }
        Icon { anchors.right: parent.right; anchors.rightMargin: 30; anchors.verticalCenter: parent.verticalCenter; facet: "send"; size: 21; ownInk: rp.dark ? "#fff" : Theme.accent } }
    component Pic: Item { id: pc; property int n: 0; property real slant: 26; property real round: 7
        SlantBox { id: cut; anchors.fill: parent; slant: pc.slant; round: pc.round; metal: false; color: "#fff"; visible: false; layer.enabled: true }
        Image { id: im; anchors.fill: parent; source: m.pool.length ? "file://" + m.pool[pc.n % m.pool.length] : ""; sourceSize.width: 700; fillMode: Image.PreserveAspectCrop; visible: false }
        MultiEffect { anchors.fill: parent; source: im; maskEnabled: true; maskSource: cut; maskThresholdMin: 0.5; maskSpreadAtMin: 1 } }
    component Bubble: Item { id: bb; property string text; property bool mine: false; property bool dark: false; property real most: 420
        width: Math.min(most, bt.implicitWidth + 52); height: bt.height + 24
        SlantBox { anchors.fill: parent; slant: 14; round: 9; metal: false; color: bb.mine ? Theme.accentOnDark : bb.dark ? Qt.rgba(1,1,1,0.13) : "#ffffff"; color2: bb.mine ? Qt.darker(Theme.accentOnDark, 1.18) : color }
        D { id: bt; x: 26; y: 12; width: bb.width - 50; wrapMode: Text.Wrap; elide: Text.ElideNone; text: bb.text; font.pixelSize: 18; color: bb.mine || bb.dark ? "#fff" : Theme.text } }
    component Talk: Column { id: tk; property bool dark: false; property real most: 420; spacing: 9
        Repeater { model: [["You still coming tonight?", false], ["Yep, leaving in five", true], ["Running ten minutes late. Can you save me a seat near the front?", false], ["Got you one by the glass", true]]
            Bubble { required property var modelData; text: modelData[0]; mine: modelData[1]; dark: tk.dark; most: tk.most; x: mine ? tk.width - width : 0 } } }
    component Chats: Column { id: ch; property bool dark: true; property int upTo: 4; property int on: 0; spacing: 4
        Repeater { model: m.people.slice(0, ch.upTo)
            Item { required property var modelData; required property int index; width: ch.width; height: 74
                SlantBox { visible: index === ch.on; anchors.fill: parent; slant: 24; round: 8; metal: false; color: ch.dark ? Qt.rgba(1,1,1,0.13) : Qt.rgba(1,1,1,0.85) }
                Face { x: 26; y: 13; sz: 48; who: modelData }
                T { x: 104; y: 13; width: parent.width - 190; text: modelData[0]; color: ch.dark ? m.ink : Theme.text }
                D { x: 104; y: 39; width: parent.width - 150; text: modelData[1]; font.pixelSize: 16; color: ch.dark ? m.soft : Theme.dim }
                D { anchors.right: parent.right; anchors.rightMargin: 26; y: 15; text: modelData[2]; font.pixelSize: 15; color: ch.dark ? m.soft : Theme.dim } } } }
    component Cell: Row { id: cl; property bool dark: false; spacing: 12
        Item { width: 46; height: 20; anchors.verticalCenter: parent.verticalCenter; SlantBox { anchors.fill: parent; slant: 6; round: 3; metal: false; color: cl.dark ? Qt.rgba(1,1,1,0.2) : Qt.rgba(0,0,0,0.16) } SlantBox { width: 34; height: 20; slant: 6; round: 3; metal: false; color: cl.dark ? Theme.pal.light : Theme.accentOnDark } }
        T { text: "72%"; font.pixelSize: 17; color: cl.dark ? m.ink : Theme.text; anchors.verticalCenter: parent.verticalCenter }
        D { text: "5G"; font.pixelSize: 16; color: cl.dark ? m.soft : Theme.dim; anchors.verticalCenter: parent.verticalCenter }
        Row { spacing: 3; anchors.verticalCenter: parent.verticalCenter; Repeater { model: 4; Rectangle { required property int index; width: 5; height: 7 + index * 4; radius: 1; anchors.bottom: parent.bottom; color: index < 3 ? (cl.dark ? m.ink : Theme.text) : (cl.dark ? Qt.rgba(1,1,1,0.25) : Qt.rgba(0,0,0,0.2)) } } } }
    component Song: Item { id: sg; property bool dark: true; height: 76
        Pic { x: 0; width: 100; height: 76; n: 4; slant: 28 }
        T { x: 114; y: 14; text: "Roll On, Alabama"; color: sg.dark ? m.ink : Theme.text }
        D { x: 108; y: 40; text: "Playing on your Pixel"; font.pixelSize: 15; color: sg.dark ? m.soft : Theme.dim }
        Row { anchors.right: parent.right; anchors.rightMargin: 22; anchors.verticalCenter: parent.verticalCenter; spacing: 20
            Icon { facet: "pause"; size: 24; ownInk: sg.dark ? "#fff" : Theme.text } Icon { facet: "next"; size: 24; ownInk: sg.dark ? "#fff" : Theme.text } } }
    component Shade: Repeater { id: sh; property real sl: 0; property bool fl: true; property bool fr: true; model: 9
        SlantBox { required property int index; readonly property int d: 3 + index * 6; x: -d; y: -d + 8; width: (parent ? parent.width : 0) + d * 2; height: (parent ? parent.height : 0) + d * 2; slant: sh.sl; flatLeft: sh.fl; flatRight: sh.fr; loose: true; round: 12 + d; metal: false; color: Qt.rgba(0.02,0.05,0.07,0.032) } }
    component Metal: Item { property real slant: 0; property bool fl: true; property bool fr: true
        SlantBox { anchors.fill: parent; slant: parent.slant; flatLeft: parent.fl; flatRight: parent.fr; round: 10; loose: true; metal: false; edge: "#fff"; color: Theme.metalTop; color2: Theme.metalBottom } }

    // 1 ── Handset: your phone itself, standing on the taskbar
    Item { visible: m.which === 1; width: 560; height: 1080; x: m.width - width - 60; y: m.yb - height - 26
        Shade { sl: 0 }
        Rectangle { anchors.fill: parent; radius: 58; gradient: Gradient { GradientStop { position: 0; color: Theme.metalTop } GradientStop { position: 0.5; color: "#d5dce0" } GradientStop { position: 1; color: "#97a3aa" } } border.width: 1; border.color: "#fff" }
        Rectangle { anchors.fill: parent; anchors.margins: 12; radius: 47; gradient: Gradient { GradientStop { position: 0; color: "#1b2428" } GradientStop { position: 1; color: "#10171a" } } }
        Rectangle { width: 120; height: 8; radius: 4; x: 220; y: 30; color: "#0a0f12" }
        T { x: 50; y: 54; text: "Pixel 8"; font.pixelSize: 28; color: m.ink }
        Cell { x: 300; y: 60; dark: true }
        T { x: 50; y: 118; text: "Messages"; font.pixelSize: 17; color: m.soft }
        Chats { x: 28; y: 146; width: 504; upTo: 3 }
        Reply { x: 46; y: 390; width: 468; dark: true; text: "Reply to Sam" }
        T { x: 50; y: 466; text: "New photos"; font.pixelSize: 17; color: m.soft }
        Row { x: 44; y: 498; spacing: -14; Repeater { model: 3; Pic { required property int index; n: index; width: 168; height: 118; slant: 40 } } }
        Song { x: 44; y: 642; width: 480 }
        Grid { x: 40; y: 744; columns: 3; columnSpacing: 4; rowSpacing: 12
            Repeater { model: [["Send a file", "send"], ["Phone files", "folder"], ["Clipboard", "clipboard"], ["Ring it", "sound"], ["Photos", "photo"], ["Settings", "settings"]]
                Tile { required property var modelData; text: modelData[0]; icon: modelData[1]; dark: true; width: 158; height: 92 } } }
        SlantBox { x: 46; y: 958; width: 468; height: 64; slant: 22; round: 9; metal: false; color: Qt.rgba(1,1,1,0.04); edge: Qt.rgba(1,1,1,0.3) }
        D { x: 0; y: 978; width: 560; horizontalAlignment: Text.AlignHCenter; text: "Drop a file here to send it"; color: m.soft } }

    // 2 ── Deck: a wide low sheet, like Start's, rising from the taskbar
    Item { visible: m.which === 2; width: 2180; height: 576; x: (m.width - width) / 2; y: m.yb - height + 2
        Shade { sl: 0 }
        SlantBox { anchors.fill: parent; slant: 0; flatLeft: true; flatRight: true; loose: true; feet: true; round: 12; metal: false; color: Theme.glassDeep; color2: Theme.glassDeep2 }
        SlantBox { x: 1180; width: 1000; height: 576; slant: 300; flatRight: true; round: 0; metal: false; color: Theme.glassSheet; color2: Theme.glassSheet2 }
        Rectangle { width: parent.width; height: 5; gradient: Gradient { GradientStop { position: 0; color: Theme.rail } GradientStop { position: 1; color: Theme.rail2 } } }
        SlantBox { y: 5; width: 430; height: 86; slant: 46; flatLeft: true; round: 0; color: Theme.metalTop; color2: Theme.metalBottom }
        Icon { x: 30; y: 32; facet: "phone"; size: 30; ownInk: Theme.text } T { x: 78; y: 18; text: "Pixel 8"; font.pixelSize: 24 } Cell { x: 76; y: 54 }
        Row { x: 446; y: 24; spacing: 2; Repeater { model: [["Send a file", "send"], ["Files", "folder"], ["Clipboard", "clipboard"], ["Ring it", "sound"]]; Key { required property var modelData; text: modelData[0]; icon: modelData[1]; dark: true } } }
        Chats { x: 16; y: 108; width: 430 }
        Talk { x: 500; y: 112; width: 660; dark: true; most: 430 }
        Reply { x: 486; y: 466; width: 640; dark: true }
        Song { x: 26; y: 440; width: 420 }
        T { x: 1510; y: 28; text: "New photos"; font.pixelSize: 20 } D { x: 2060; y: 30; text: "See all"; color: Theme.accent }
        Grid { x: 1330; y: 74; columns: 3; spacing: 10; Repeater { model: 6; Pic { required property int index; readonly property int r: Math.floor(index / 3); n: index; width: 236; height: 180; slant: 60; transform: Translate { x: 70 - r * 90 } } } }
        T { x: 1250; y: 478; text: "Drag one out to keep it, or drop a file here to send it"; font.pixelSize: 17; color: Theme.dim } }

    // 3 ── Talk: a window that's mostly your conversations
    Item { visible: m.which === 3; width: 1640; height: 960; x: (m.width - width) / 2; y: 190
        Shade { sl: 0 }
        SlantBox { anchors.fill: parent; slant: 0; flatLeft: true; flatRight: true; loose: true; round: 12; metal: false; color: Theme.glassSheet; color2: Theme.glassSheet2; edge: "#fff" }
        SlantBox { width: 520; height: 960; slant: 0; flatLeft: true; flatRight: true; loose: true; round: 12; metal: false; color: Theme.glassDeep; color2: Theme.glassDeep2 }
        SlantBox { width: 474; height: 92; slant: 50; flatLeft: true; round: 0; color: Theme.metalTop; color2: Theme.metalBottom }
        Icon { x: 30; y: 32; facet: "phone"; size: 30; ownInk: Theme.text } T { x: 78; y: 20; text: "Pixel 8"; font.pixelSize: 24 } Cell { x: 76; y: 56 }
        Chats { x: 14; y: 112; width: 492 }
        Row { x: 22; y: 470; spacing: -10; Repeater { model: 3; Pic { required property int index; n: index + 1; width: 166; height: 112; slant: 38 } } }
        T { x: 40; y: 436; text: "New photos"; font.pixelSize: 17; color: m.soft }
        Song { x: 28; y: 610; width: 464 }
        Grid { x: 24; y: 716; columns: 3; columnSpacing: 2; rowSpacing: 12; Repeater { model: [["Send a file", "send"], ["Phone files", "folder"], ["Clipboard", "clipboard"], ["Ring it", "sound"], ["Photos", "photo"], ["Settings", "settings"]]; Tile { required property var modelData; text: modelData[0]; icon: modelData[1]; dark: true; width: 158; height: 92 } } }
        Face { x: 560; y: 24; sz: 60 } T { x: 652; y: 26; text: "Sam Keller"; font.pixelSize: 26 } D { x: 652; y: 60; text: "902 555 0142"; color: Theme.dim }
        Icon { x: 1590; y: 34; facet: "close"; size: 18; ownInk: Theme.text }
        Rectangle { x: 520; y: 108; width: 1120; height: 1; color: Theme.rule }
        D { x: 520; y: 128; width: 1120; horizontalAlignment: Text.AlignHCenter; text: "Today"; color: Theme.dim }
        Talk { x: 566; y: 170; width: 1028; most: 560 }
        Pic { x: 566; y: 500; width: 460; height: 270; n: 1; slant: 60; round: 12 }
        D { x: 570; y: 782; text: "7:41"; color: Theme.dim; font.pixelSize: 15 }
        Reply { x: 552; y: 876; width: 1060; height: 56 } }

    // 4 ── Side: a full height sheet on the edge of the screen
    Item { visible: m.which === 4; width: 640; height: m.yb; x: m.width - width; y: 0
        Shade { sl: 0 }
        SlantBox { anchors.fill: parent; slant: 0; flatLeft: true; flatRight: true; round: 0; metal: false; color: Theme.glassSheet; color2: Theme.glassSheet2 }
        Rectangle { width: 5; height: parent.height; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Theme.rail } GradientStop { position: 1; color: Theme.rail2 } } }
        Item { x: 5; width: 635; height: 210; Pic { anchors.fill: parent; n: 1; slant: 0; round: 0 } Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0.2; color: "transparent" } GradientStop { position: 1; color: "#cc0c1417" } } }
            T { x: 32; y: 130; text: "Pixel 8"; font.pixelSize: 34; color: "#fff" } Cell { x: 34; y: 176; dark: true } Icon { x: 590; y: 22; facet: "close"; size: 17; ownInk: "#fff" } }
        Row { x: 24; y: 230; spacing: -8; Repeater { model: [["Send", "send"], ["Files", "folder"], ["Clipboard", "clipboard"], ["Ring it", "sound"]]; Tile { required property var modelData; text: modelData[0]; icon: modelData[1]; width: 156; height: 88 } } }
        T { x: 34; y: 344; text: "Messages"; font.pixelSize: 18; color: Theme.dim }
        Chats { x: 18; y: 374; width: 604; dark: false }
        Reply { x: 34; y: 692; width: 572; text: "Reply to Sam" }
        T { x: 34; y: 770; text: "New photos"; font.pixelSize: 18; color: Theme.dim }
        Grid { x: 30; y: 802; columns: 3; spacing: 8; Repeater { model: 6; Pic { required property int index; n: index; width: 190; height: 132; slant: 34 } } }
        Item { x: 5; y: 1100; width: 635; height: 110; Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: Theme.deepTop } GradientStop { position: 1; color: Theme.deepBottom } } } Song { x: 28; y: 17; width: 590 } }
        SlantBox { x: 34; y: 1236; width: 572; height: 104; slant: 34; round: 10; metal: false; color: Qt.rgba(1,1,1,0.45); edge: Qt.rgba(0.05,0.1,0.13,0.3) }
        D { x: 0; y: 1276; width: 640; horizontalAlignment: Text.AlignHCenter; text: "Drop a file here to send it to your phone"; color: Theme.dim } }

    // 5 ── Plates: everything at once, on slanted plates
    Item { visible: m.which === 5; width: 1900; height: 900; x: (m.width - width) / 2; y: 210
        Item { x: 300; width: 560; height: 320; Shade { sl: 176; fl: false; fr: false } Metal { anchors.fill: parent; slant: 176; fl: false; fr: false }
            T { x: 200; y: 34; text: "Pixel 8"; font.pixelSize: 42 } D { x: 186; y: 90; text: "Connected at home"; color: Theme.dim } Cell { x: 164; y: 134 }
            Row { x: 86; y: 226; spacing: 0; Key { text: "Send a file"; icon: "send"; main: true } Key { text: "Ring it"; icon: "sound" } } }
        Item { x: 720; width: 1180; height: 320; Shade { sl: 176; fl: false; fr: false } SlantBox { anchors.fill: parent; slant: 176; round: 12; metal: false; color: Theme.glassSheet; color2: Theme.glassSheet2; edge: "#fff" }
            T { x: 190; y: 24; text: "New photos"; font.pixelSize: 22 } D { x: 1060; y: 26; text: "See all"; color: Theme.accent }
            Row { x: 62; y: 74; spacing: -96; Repeater { model: 4; Pic { required property int index; n: index; width: 338; height: 218; slant: 120; round: 9 } } } }
        Item { x: 0; y: 338; width: 1130; height: 562; Shade { sl: 309; fl: false; fr: false } SlantBox { anchors.fill: parent; slant: 309; round: 12; metal: false; color: Theme.glassDeep; color2: Theme.glassDeep2; edge: Theme.glint }
            Repeater { model: m.people; Item { required property var modelData; required property int index; x: 286 - index * 51; y: 22 + index * 92; width: 640; height: 84
                SlantBox { visible: index === 0; width: 720; height: 84; slant: 46; round: 9; metal: false; color: Qt.rgba(1,1,1,0.13) }
                Face { x: 46; y: 14; sz: 56; who: modelData } T { x: 134; y: 16; text: modelData[0]; font.pixelSize: 21; color: m.ink } D { x: 128; y: 44; text: modelData[1]; font.pixelSize: 18; color: m.soft } } }
            Reply { x: 104; y: 410; width: 560; dark: true; text: "Reply to Sam" } Key { x: 668; y: 411; text: "Open"; main: true } T { x: 86; y: 490; text: "All conversations"; font.pixelSize: 17; color: Theme.pal.light } }
        Item { x: 936; y: 338; width: 830; height: 210; Shade { sl: 116; fl: false; fr: false } SlantBox { anchors.fill: parent; slant: 116; round: 12; metal: false; color: "#d98a5f"; color2: "#a0522d"; edge: Qt.rgba(1,1,1,0.4) }
            Pic { x: 4; y: 4; width: 330; height: 202; n: 4; slant: 112; round: 9 } T { x: 340; y: 46; text: "Roll On, Alabama"; font.pixelSize: 26; color: "#fff" } D { x: 326; y: 84; text: "Playing on your phone"; color: "#ffe9dc" }
            Row { x: 300; y: 132; spacing: 34; Icon { facet: "back"; size: 30; ownInk: "#fff" } Icon { facet: "pause"; size: 30; ownInk: "#fff" } Icon { facet: "next"; size: 30; ownInk: "#fff" } } }
        Item { x: 748; y: 566; width: 900; height: 334; Shade { sl: 184; fl: false; fr: false } SlantBox { anchors.fill: parent; slant: 184; round: 12; metal: false; color: Theme.glassSheet; color2: Theme.glassSheet2; edge: "#fff" }
            Row { x: 150; y: 28; spacing: -8; Repeater { model: [["Phone files", "folder"], ["Clipboard", "clipboard"], ["Settings", "settings"]]; Tile { required property var modelData; text: modelData[0]; icon: modelData[1]; width: 216; height: 104 } } }
            SlantBox { x: 46; y: 154; width: 700; height: 148; slant: 82; round: 10; metal: false; color: Qt.rgba(1,1,1,0.4); edge: Qt.rgba(0.05,0.1,0.13,0.3) } D { x: 46; y: 216; width: 700; horizontalAlignment: Text.AlignHCenter; text: "Drop a file here to send it"; color: Theme.dim } } }
}
