import QtQuick
import Quickshell
import Quickshell.Wayland

// 3.3: your Software Inc. company: money on a big plate, the last months beside it, and
// your products under that. Company.qml has the figures.
PanelWindow {
    id: win
    visible: Company.open
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-company"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property int fullW: 2704
    readonly property int fullH: 960
    readonly property real fit: Math.min(1, (width - 60) / fullW, (height - Theme.barHeight - 60) / fullH)
    readonly property var it: Company.it
    readonly property var months: it ? it.months : []
    readonly property real most: { var m = 1; for (var i = 0; i < months.length; i++) m = Math.max(m, Math.abs(months[i])); return m; }
    readonly property var list: it ? it.making.map(n => ({ name: n, making: true })).concat(it.products) : []
    property bool sure: false
    Component.onCompleted: keys.forceActiveFocus()
    onVisibleChanged: if (visible) { sure = false; keys.forceActiveFocus(); }

    component Words: Text { textFormat: Text.PlainText; color: "#ffffff"; font.family: Theme.font; font.pixelSize: 36; font.weight: Font.DemiBold; elide: Text.ElideRight }
    component Small: Words { font.pixelSize: 32; font.weight: Font.Medium; color: "#dfe7ea" }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0.03, 0.06, 0.08, 0.42) }
    MouseArea { anchors.fill: parent; onClicked: Company.open = false }
    Item { id: keys; anchors.fill: parent; focus: true; Keys.onEscapePressed: Company.open = false; Keys.onUpPressed: rows.flick(0, 1400); Keys.onDownPressed: rows.flick(0, -1400) }

    Item {
        width: win.fullW
        height: win.fullH
        scale: win.fit
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round((parent.height - Theme.barHeight - height) / 2)
        MouseArea { anchors.fill: parent }

        GlassPlate {
            id: face
            width: 1240; height: 960
            kind: "picture"
            SlantPic { anchors.fill: parent; anchors.margins: 3; shade: 0.97; source: Theme.wallpaperFile("firstlight", 1920, 1080) }
            Small { x: face.west(y + 20) + 64; y: 236; text: win.it ? "Your company, " + win.it.year : "Software Inc." }
            Words { x: face.west(y + 40) + 64; y: 284; width: 940; text: win.it ? win.it.name : Company.on ? "Nothing to show yet" : "Your company here"; font.pixelSize: 76; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 40; font.weight: Font.Bold }
            Words { visible: win.it !== null; x: face.west(y + 60) + 64; y: 414; width: 960; text: win.it ? Company.money(win.it.money) : ""; font.pixelSize: 112; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 60; font.weight: Font.Bold; color: win.it && win.it.money < 0 ? "#ff9d6b" : Theme.pal.light }
            Repeater {
                model: win.it ? [win.it.up === null ? "" : (win.it.up < 0 ? "Down " : "Up ") + Company.money(Math.abs(win.it.up)) + " in the last month", Company.many(win.it.people) + (win.it.people === 1 ? " person" : " people") + (win.it.teams > 0 ? " in " + win.it.teams + (win.it.teams === 1 ? " team" : " teams") : ""),
                    win.it.making.length === 0 ? "Nothing being built" : win.it.making.length === 1 ? "1 product being built" : win.it.making.length + " products being built"].filter(s => s !== "")
                    : !Company.book ? [] : !Company.here ? ["Software Inc. isn't installed on this PC."]
                    : Company.book.stopped ? ["The add-on doesn't fit this version of the game.", "Your game is fine. A Sunholm update can fix it."]
                    : Company.on ? ["In the game, open Options, then Mods,", "and switch on \"Alloy company page\". Just once.", "Then play a month, and your company is here."]
                    : ["Money, staff and products, here on your desktop.", "It adds one small mod to the game's folder.", "It only reads. Nothing in your game changes."]
                Words { required property string modelData; required property int index; x: face.west(y + 20) + 64; y: (win.it ? 588 : 430) + index * 62; width: 1000; text: modelData; font.weight: Font.Medium }
            }
            Words { visible: Company.error !== ""; x: face.west(y + 20) + 64; y: 770; width: 900; text: Company.error; font.pixelSize: 26; color: "#ff9d6b" }
            Row {
                x: face.west(y + 32) + 64; y: 826
                spacing: 14
                SlantKey { height: 66; visible: Company.here && !Company.on; enabled: !Company.busy; main: true; icon: "check"; text: "Turn it on"; onClicked: Company.turn(true) }
                SlantKey { height: 66; visible: Company.here && Company.on; main: true; icon: "play"; text: "Play"; onClicked: Company.start() }
                SlantKey { height: 66; dark: true; visible: Company.here; icon: "restart"; text: "Time machine"; onClicked: { Company.open = false; Rewind.open = true; } }
                SlantKey { height: 66; dark: true; visible: Company.on; enabled: !Company.busy; icon: "close"; text: win.sure ? "Yes, take it out" : "Turn it off"; onClicked: { if (!win.sure) { win.sure = true; return; } win.sure = false; Company.turn(false); } }
            }
        }
        GlassPlate {
            id: sum
            x: 1264; width: 1440; height: 440
            kind: "sheet"
            Words { x: sum.west(60) + 60; y: 34; width: 900; text: win.months.length > 1 ? "Money, last " + win.months.length + " months" : "Money, month by month"; font.pixelSize: 44; font.weight: Font.Bold; color: Theme.text }
            Small { visible: win.months.length < 2; anchors.centerIn: parent; text: "It fills in as you play"; color: Theme.dim }
            Repeater {
                model: win.months.length > 1 ? win.months : []
                SlantBox {
                    required property real modelData
                    required property int index
                    height: Math.max(10, 250 * Math.abs(modelData) / win.most)
                    x: 64 + index * 110; y: 400 - height; width: 78
                    round: 12; metal: false
                    color2: index === win.months.length - 1 && modelData >= 0 ? Theme.accentMid : color
                    color: modelData < 0 ? "#b3432b" : index === win.months.length - 1 ? Theme.glow : Theme.hereDark
                }
            }
        }
        GlassPlate {
            id: all
            x: 1264; y: 464; width: 1440; height: 496
            kind: "dark"
            Words { visible: win.list.length === 0; anchors.centerIn: parent; text: "Your products will be listed here"; color: Theme.plateDim; font.weight: Font.Medium }
            ListView {
                cacheBuffer: 0      // see Launcher.qml: rows made ahead, in the background, can take the desktop down
                id: rows
                y: 26
                width: parent.width; height: parent.height - 52
                clip: true
                model: win.list
                spacing: 10
                boundsBehavior: Flickable.StopAtBounds
                delegate: Item {
                    id: row
                    required property var modelData
                    width: rows.width; height: 108
                    readonly property real into: all.west(26 + y - rows.contentY + height)
                    SlantBox { id: back; x: row.into + 24; width: parent.width - 48; height: parent.height; round: 16; metal: false; color: Qt.rgba(1, 1, 1, 0.055) }
                    Words { x: back.x + 36; width: 620; anchors.verticalCenter: parent.verticalCenter; text: row.modelData.name }
                    Small { x: back.x + 720; anchors.verticalCenter: parent.verticalCenter; visible: row.modelData.making !== true && row.modelData.price > 0; text: row.modelData.price ? Company.money(row.modelData.price) + " each" : "" }
                    Words { x: back.x + back.width - 36 - width; anchors.verticalCenter: parent.verticalCenter; text: row.modelData.making ? "being built" : Company.many(row.modelData.users) + (row.modelData.users === 1 ? " user" : " users"); color: row.modelData.making ? "#f2c078" : Theme.pal.light }
                }
            }
        }
    }
}
