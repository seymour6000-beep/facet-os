import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "lib/logic.js" as Logic

// Alloy's Quick controls: a light sheet that comes in from the right on the taskbar's
// slant. Switches as plain lines, then levers for sound, the microphone, the screen
// and whatever apps are playing. Click a line's name for its page, which opens in this
// same sheet (ControlDeck.qml has the pages and does the work: `deck` is that window).
Item {
    id: sheet
    required property var deck
    property alias page: pageArea
    readonly property bool main: Ui.deckView === "main"
    readonly property real k: Theme.leanBy
    readonly property int topW: 470
    readonly property real footW: Math.min(width * 0.92, topW + height * k)
    readonly property real slantW: footW - topW
    function edgeAt(y) { return width - topW - slantW * y / Math.max(1, height); }

    readonly property alias glassArea: area                 // for the window's BackgroundEffect.blurRegion
    GlassShape { id: area; on: sheet.visible && sheet.slide === 0; left: sheet.x + sheet.width - sheet.footW; top: sheet.y; w: sheet.footW; h: sheet.height; slant: sheet.slantW; flatRight: true }

    property real slide: 0
    NumberAnimation { id: come; target: sheet; property: "slide"; from: Theme.reduceMotion ? 0 : 120; to: 0; duration: Theme.reduceMotion ? 0 : 260; easing.type: Easing.OutQuint }
    NumberAnimation { id: fade; target: sheet; property: "opacity"; from: Theme.reduceMotion ? 1 : 0; to: 1; duration: Theme.motionFast }
    function enter() { come.restart(); fade.restart(); if (!dndProc.running) dndProc.running = true; }

    // do not disturb
    property bool quiet: false
    Process { id: dndProc; command: ["facet-dnd", "status"]; stdout: StdioCollector { onStreamFinished: sheet.quiet = this.text.trim() === "on" } }

    // what else has a volume: the microphone, and apps that are playing (the same as Settings > Sound)
    readonly property var nodes: Pipewire.nodes ? Pipewire.nodes.values : []
    readonly property var mic: Pipewire.defaultAudioSource
    readonly property bool micReady: mic !== null && mic !== undefined && mic.ready !== false && !!mic.audio
    readonly property var playing: sheet.nodes.filter(n => n && n.isStream && n.audio && String(n.name).indexOf("vertex.equalizer") !== 0 && plays(n)).slice(0, 2)
    function plays(n) { var c = String((n.properties || {})["media.class"] || ""); return c !== "" ? c === "Stream/Output/Audio" : n.isSink === true; }
    PwObjectTracker { objects: (sheet.mic ? [sheet.mic] : []).concat(sheet.playing) }
    function appName(n) { return (n.properties && n.properties["application.name"]) || n.nickname || n.description || n.name || "App"; }

    MouseArea {
        anchors.fill: parent
        onClicked: mouse => { if (mouse.x < sheet.edgeAt(mouse.y)) Ui.deckOpen = false; }
    }

    Item {
        x: sheet.slide
        width: parent.width
        height: parent.height

        Repeater {      // a soft shadow beside the sheet
            model: 6
            SlantBox {
                required property int index
                x: sheet.width - sheet.footW - (index + 1) * 7
                width: (index + 1) * 7 + slant          // (only beside it: the sheet is glass)
                height: parent.height
                slant: sheet.slantW
                color: Qt.rgba(0.04, 0.07, 0.09, 0.045)
            }
        }
        SlantBox {
            x: sheet.width - sheet.footW
            width: sheet.footW
            height: parent.height
            slant: sheet.slantW
            flatRight: true
            color: Theme.glassSheet
            brushing: 0.6                // (you read on it)
            color2: Theme.glassSheet2
        }
        Grain { visible: Theme.glass && GraphicsInfo.api !== GraphicsInfo.Software; x: sheet.width - sheet.footW; width: sheet.footW; height: parent.height; slantLeft: sheet.slantW; strength: 0; sheen: Theme.gloss * 1.3 }
        SlantBox {      // its metal edge
            x: sheet.width - sheet.footW - 4
            width: 10 + slant
            height: parent.height
            slant: sheet.slantW
            round: 0
            brushing: 0
            color: Theme.metalTop
            color2: Theme.metalBottom
        }

        // a page (Internet, Display, Security, More) uses the straight part on the right
        Item { id: pageArea; x: sheet.width - 446; y: 26; width: 416; height: parent.height - 52 }

        Item {
            visible: sheet.main
            anchors.fill: parent

            Text {
                x: sheet.width - width - 34
                y: 36
                text: Logic.greeting(sheet.deck.hour) + ", " + sheet.deck.userName
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 40
                font.weight: Font.DemiBold
            }

            // 2.0: a key: click it to switch, or its arrow for its page. Lit in your accent while on.
            component Line: Item {
                id: line
                property string label: ""
                property string sub: ""
                property color subColor: Theme.dim
                property string facet: ""
                property bool on: false
                property bool isSwitch: true
                readonly property bool lit: isSwitch && on
                readonly property color ink: lit ? "#ffffff" : Theme.text
                signal flipped()
                signal more()
                property bool wanted: true
                visible: wanted
                readonly property rect spot: parent && parent.place ? parent.place(line) : Qt.rect(0, 0, 100, 84)
                x: spot.x
                y: spot.y
                width: spot.width
                height: 84
                SlantBox { anchors.fill: parent; anchors.topMargin: 5; anchors.bottomMargin: -5; anchors.leftMargin: -3; anchors.rightMargin: 3; round: 10; color: Qt.rgba(0.05, 0.09, 0.11, 0.07) }
                SlantBox {
                    anchors.fill: parent
                    round: 10
                    color: line.lit ? (lineHit.containsMouse ? Qt.lighter(Theme.accent, 1.12) : Theme.accent) : lineHit.containsMouse ? Theme.plateHover : Theme.glassKey
                    color2: line.lit ? Qt.darker(Theme.accent, 1.2) : color
                }
                Icon { id: lineIcon; x: 58; anchors.verticalCenter: parent.verticalCenter; facet: line.facet; size: 30; tint: line.lit ? "#ffffff" : "transparent" }
                Column {
                    anchors.left: lineIcon.right
                    anchors.leftMargin: 16
                    anchors.right: arrow.left
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    Text { width: parent.width; text: line.label; color: line.ink; font.family: Theme.font; font.pixelSize: 21; font.weight: Font.DemiBold; elide: Text.ElideRight }
                    Text { width: parent.width; visible: text !== ""; text: line.sub; textFormat: Text.PlainText; color: line.lit ? Qt.rgba(1, 1, 1, 0.82) : line.subColor; font.family: Theme.font; font.pixelSize: 17; elide: Text.ElideRight }
                }
                MouseArea { id: lineHit; anchors.fill: parent; anchors.leftMargin: 20; anchors.rightMargin: 20; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: Qt.PointingHandCursor; onClicked: mouse => { if (line.isSwitch && mouse.button === Qt.LeftButton) line.flipped(); else line.more(); } }
                Item {
                    id: arrow
                    anchors.right: parent.right
                    anchors.rightMargin: 30
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34
                    height: 44
                    Rectangle { anchors.fill: parent; radius: 8; visible: arrowHit.containsMouse; color: line.lit ? Qt.rgba(1, 1, 1, 0.18) : Theme.over(0.09) }
                    Icon { anchors.centerIn: parent; facet: "chevron-right"; size: 16; tint: line.lit ? "#ffffff" : Theme.dim }
                    MouseArea { id: arrowHit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: line.more() }
                }
            }

            Item {
                id: lines
                y: 112
                x: 0
                width: parent.width
                readonly property int step: 98
                // two across, wider the further down the slant goes
                readonly property var keys: { var k = []; for (var i = 0; i < children.length; i++) if (children[i].flipped !== undefined && children[i].wanted) k.push(children[i]); return k; }
                readonly property int rows: Math.ceil(keys.length / 2)
                height: rows * step - 14
                function place(k) {
                    var n = keys.indexOf(k), row = Math.floor(n / 2), left = sheet.edgeAt(y + row * step + 84) + 34, room = sheet.width - 26 - left, two = !(n === keys.length - 1 && n % 2 === 0), w = two ? (room + 32) / 2 : room;
                    return Qt.rect(left + (n % 2) * (w - 32), row * step, w, 84);
                }
                Line {
                    label: Net.wired ? "Ethernet" : "Wi-Fi"
                    facet: Net.wired ? "net-wired" : Net.wifiEnabled ? "wifi-3" : "wifi-off"
                    sub: Net.wired ? (Net.online ? "Connected" : "Not connected") : !Net.wifiEnabled ? "Off" : Net.activeSsid !== "" ? Net.activeSsid : "Not connected"
                    isSwitch: !Net.wired && Net.hasWifi
                    on: Net.wifiEnabled
                    onFlipped: Net.setWifi(!Net.wifiEnabled)
                    onMore: { Ui.deckView = "internet"; if (!Net.wired) Net.scan(false); }
                }
                Line {
                    label: "Bluetooth"
                    facet: "bluetooth"
                    isSwitch: sheet.deck.btState !== "none"
                    on: sheet.deck.btState === "on"
                    sub: isSwitch ? (on ? "On" : "Off") : "Settings"
                    onFlipped: sheet.deck.flipBt()
                    onMore: Ui.openSettings("bluetooth")
                }
                Line {
                    label: "Night light"
                    facet: "night"
                    isSwitch: sheet.deck.nightState !== "none"
                    on: sheet.deck.nightState === "on"
                    sub: isSwitch ? (on ? "On" : "Off") : "Settings"
                    onFlipped: sheet.deck.flipNight()
                    onMore: { Ui.deckOpen = false; Ui.run(["facet-open", "nightlight"]); }
                }
                Line {
                    label: "Game mode"
                    facet: "controller"
                    on: sheet.deck.gameMode
                    sub: on ? "On, and quiet" : "Off"
                    onFlipped: sheet.deck.flipGame()
                    onMore: Ui.openSettings("gaming")
                }
                Line {
                    label: "Quiet"
                    facet: sheet.quiet ? "bell-off" : "bell"
                    on: sheet.quiet
                    sub: on ? "No alerts" : "Off"
                    onFlipped: { sheet.quiet = !sheet.quiet; Ui.run(["facet-dnd", sheet.quiet ? "on" : "off"]); }
                    onMore: flipped()
                }
                Line {
                    wanted: Theme.touch
                    label: "Touch and tablet"
                    facet: "keyboard"
                    isSwitch: false
                    sub: "Keyboard, turning the screen"
                    onMore: Ui.openSettings("tablet")
                }
                Line {
                    label: "Screen"
                    facet: "display"
                    isSwitch: false
                    readonly property var now: sheet.deck.mainOutput ? sheet.deck.mainOutput.current : null
                    sub: now ? now.w + "×" + now.h + ", " + Math.round(now.hz) + " Hz" : ""
                    onMore: Ui.deckView = "display"
                }
                Line {
                    label: "Security"
                    facet: Security.protectedOk ? "shield-ok" : "shield-warn"
                    isSwitch: false
                    sub: Security.status === null ? "Checking…" : Security.protectedOk ? "Protected" : "Needs a look"
                    subColor: Security.status !== null && !Security.protectedOk ? Theme.warn : Theme.dim
                    onMore: Ui.deckView = "security"
                }
                Line {
                    wanted: Updates.ready
                    label: "Update"
                    facet: "update"
                    isSwitch: false
                    sub: Updates.stagedVersion + " is ready"
                    subColor: Theme.good
                    onMore: Ui.openUpdates()
                }
            }

            // what's playing
            Item {
                id: media
                visible: sheet.deck.mediaTitle !== "" && y + height < levers.y
                y: lines.y + lines.height + 24
                x: sheet.edgeAt(y + height) + 42
                width: sheet.width - 34 - x
                height: 56
                Icon { anchors.verticalCenter: parent.verticalCenter; facet: "music"; size: 28 }
                Column {
                    x: 44
                    width: parent.width - 44 - 150
                    anchors.verticalCenter: parent.verticalCenter
                    Text { width: parent.width; text: sheet.deck.mediaTitle; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 20; font.weight: Font.DemiBold; elide: Text.ElideRight }
                    Text { width: parent.width; text: [sheet.deck.mediaArtist, sheet.deck.mediaPlayer].filter(x => x !== "").join(", "); textFormat: Text.PlainText; color: Theme.dim; font.family: Theme.font; font.pixelSize: 16; elide: Text.ElideRight }
                }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    IconButton { facet: "back"; iconSize: 20; onClicked: sheet.deck.media("prev") }
                    IconButton { facet: sheet.deck.mediaStatus === "Playing" ? "pause" : "play"; iconSize: 22; onClicked: sheet.deck.media("toggle") }
                    IconButton { facet: "next"; iconSize: 20; onClicked: sheet.deck.media("next") }
                }
            }

            // the levers
            Row {
                id: levers
                readonly property int h: Math.max(200, Math.min(400, sheet.height - lines.y - lines.height - (sheet.deck.mediaTitle !== "" ? 110 : 40) - 90))
                y: sheet.height - h - 98
                x: sheet.edgeAt(y + h - 62) + 44
                spacing: Math.max(44 - (h - 62) * 0.55, Math.min(100 - (h - 62) * 0.55, (sheet.width - 40 - x - count * (86 + (h - 62) * 0.55)) / Math.max(1, count - 1)))
                readonly property int count: 1 + (sheet.micReady ? 1 : 0) + (sheet.deck.brightness >= 0 ? 1 : 0) + sheet.playing.length
                Lever {
                    height: levers.h
                    label: "Sound"
                    facet: Audio.muted ? "vol-muted" : "vol-2"
                    value: Audio.volume
                    off: Audio.muted
                    canMute: true
                    onMoved: v => Audio.setVolume(v)
                    onMuteClicked: Audio.toggleMute()
                }
                Lever {
                    visible: sheet.deck.brightness >= 0
                    height: levers.h
                    label: "Screen"
                    facet: "weather-clear"
                    value: Math.max(0, sheet.deck.brightness) / 100
                    onMoved: v => sheet.deck.setBright(v)
                }
                Lever {
                    visible: sheet.micReady
                    height: levers.h
                    label: "Mic"
                    facet: "mic"
                    value: sheet.micReady ? sheet.mic.audio.volume : 0
                    off: sheet.micReady && sheet.mic.audio.muted
                    canMute: true
                    onMoved: v => { sheet.mic.audio.muted = false; sheet.mic.audio.volume = v; }
                    onMuteClicked: sheet.mic.audio.muted = !sheet.mic.audio.muted
                }
                Repeater {
                    model: sheet.playing
                    Lever {
                        required property var modelData
                        height: levers.h
                        label: sheet.appName(modelData)
                        facet: "music"
                        value: modelData.audio ? modelData.audio.volume : 0
                        off: modelData.audio ? modelData.audio.muted : false
                        canMute: true
                        onMoved: v => { modelData.audio.muted = false; modelData.audio.volume = v; }
                        onMuteClicked: modelData.audio.muted = !modelData.audio.muted
                    }
                }
            }

            // along the bottom
            Row {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 16
                anchors.right: parent.right
                anchors.rightMargin: 20
                spacing: Theme.leanBy > 0 ? -18 : 8
                Repeater {
                    model: [["Equalizer", Eq.ready], ["Sound settings", true], ["All settings", true], ["More", true]]
                    delegate: Item {
                        id: foot
                        required property var modelData
                        required property int index
                        visible: modelData[1]
                        width: footText.implicitWidth + 70
                        height: 54
                        SlantBox { anchors.fill: parent; flatRight: foot.index === 3; loose: true; color: footHit.containsMouse ? Theme.plateHover : foot.index === 0 && Eq.on ? Theme.accent : Theme.over(0.11) }
                        Text { id: footText; anchors.centerIn: parent; text: foot.index === 0 && Eq.on ? "Equalizer: " + Eq.label : foot.modelData[0]; textFormat: Text.PlainText; color: foot.index === 0 && Eq.on && !footHit.containsMouse ? "#ffffff" : Theme.text; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.DemiBold }
                        MouseArea {
                            id: footHit
                            anchors.fill: parent
                            anchors.margins: 6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: foot.index === 0 ? Ui.openSettings("equalizer") : foot.index === 1 ? Ui.openSettings("sound") : foot.index === 2 ? Ui.openSettings("") : (Ui.deckView = "more")
                        }
                    }
                }
            }
        }
    }
}
