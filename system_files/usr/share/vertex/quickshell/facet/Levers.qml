import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// Aphelion's quick controls: the taskbar's line of light goes up and around them, at the right.
// Keys that light up while they're on, a slider for the sound and whatever else has one, and
// what's playing. A key's arrow (or a right click) opens its page, which opens in this same
// panel (ControlDeck.qml has the pages and does the work: `deck` is that window).
Item {
    id: sheet
    required property var deck
    property alias page: pageArea
    readonly property bool main: Ui.deckView === "main"
    readonly property int panelW: 524
    readonly property int pad: 28
    readonly property real x1: width - 56                    // the panel, from x0 to x1
    readonly property real x0: x1 - panelW
    readonly property real room: height - 40
    property real pageTall: 0                                // the open page (ControlDeck.qml says)
    // as tall as what's in it
    property real tall: Math.min(room, main ? body.height + 2 * pad : Math.max(360, pageTall + 2 * pad + 24))
    Behavior on tall { enabled: sheet.up === 1; NumberAnimation { duration: Theme.reduceMotion ? 0 : 220; easing.type: Easing.OutCubic } }

    readonly property alias glassArea: area                 // for the window's BackgroundEffect.blurRegion
    GlassShape { id: area; on: sheet.visible && sheet.up === 1; left: sheet.x + sheet.x0 + 6; top: sheet.y + sheet.height - sheet.tall + 6; w: sheet.panelW - 12; h: sheet.tall - 6; slant: 0 }

    // the line lifts, with the panel under it
    property real up: 1
    NumberAnimation { id: come; target: sheet; property: "up"; from: Theme.reduceMotion ? 1 : 0; to: 1; duration: Theme.reduceMotion ? 0 : 300; easing.type: Easing.OutQuint }
    function enter() { come.restart(); if (!dndProc.running) dndProc.running = true; }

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

    MouseArea { anchors.fill: parent; onClicked: Ui.deckOpen = false }

    Item {
        id: panel
        y: sheet.height                                     // 0 is the line
        width: parent.width
        readonly property real rise: sheet.tall * sheet.up
        Repeater {      // a soft shadow around it
            model: 5
            Rectangle {
                required property int index
                readonly property real o: (index + 1) * 7
                x: sheet.x0 - o
                y: -panel.rise - o
                width: sheet.panelW + 2 * o
                height: panel.rise + o
                radius: 30 + o
                color: "transparent"
                border.width: 7
                border.color: Qt.rgba(0, 0.02, 0.04, (0.13 - index * 0.024) * (Theme.light ? 0.4 : 1))
            }
        }
        Shape {
            width: parent.width
            height: 1
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                strokeColor: "transparent"
                fillGradient: LinearGradient {
                    y1: -panel.rise
                    y2: 0
                    GradientStop { position: 0; color: Theme.glassSheet }
                    GradientStop { position: 1; color: Theme.glassSheet2 }
                }
                PathSvg { path: "M0 0" + light.over(0, false) + "Z" }
            }
        }
        LightLine { id: light; width: parent.width; x0: sheet.x0; x1: sheet.x1; rise: panel.rise; corner: 30 }
        MouseArea { x: sheet.x0; y: -panel.rise; width: sheet.panelW; height: panel.rise }      // clicks on it don't close it
    }

    Item {
        id: inside
        x: sheet.x0 + sheet.pad
        y: sheet.height - sheet.tall + sheet.pad + (1 - sheet.up) * 60
        width: sheet.panelW - 2 * sheet.pad
        height: sheet.tall - sheet.pad
        clip: true
        opacity: Math.max(0, sheet.up * 1.6 - 0.6)

        // a page (Internet, Display, Security, More)
        Item { id: pageArea; anchors.fill: parent; anchors.bottomMargin: 20 }

        // 2.0: a key: click it to switch, or its arrow for its page. Lit while it's on.
        component Line: Item {
            id: line
            property string label: ""
            property string sub: ""
            property string facet: ""
            property bool on: false
            property bool isSwitch: true
            property bool lit: isSwitch && on
            readonly property color ink: lit && !Theme.light ? Theme.ink : lit ? "#ffffff" : Theme.text
            signal flipped()
            signal more()
            property bool wanted: true
            visible: wanted
            readonly property rect spot: parent && parent.place ? parent.place(line) : Qt.rect(0, 0, 100, 104)
            x: spot.x
            y: spot.y
            width: spot.width
            height: 104
            SlantBox {
                anchors.fill: parent
                round: 16
                metal: false
                color: line.lit ? (Theme.light ? Theme.accent : lineHit.containsMouse ? Qt.lighter(Theme.glow, 1.08) : Theme.glow) : lineHit.containsMouse ? Theme.over(0.13) : Theme.over(0.065)
                color2: line.lit ? (Theme.light ? Qt.darker(Theme.accent, 1.15) : Theme.accentMid) : color
                edge: line.lit ? "transparent" : Theme.over(0.13)
            }
            Icon { x: 16; y: 15; facet: line.facet; size: 27; tint: line.lit ? line.ink : "transparent" }
            Column {
                x: 16
                width: parent.width - 26
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 11
                Text { width: parent.width; text: line.label; color: line.ink; font.family: Theme.font; font.pixelSize: 19; font.weight: Font.DemiBold; elide: Text.ElideRight }
                Text { width: parent.width; text: line.sub; textFormat: Text.PlainText; color: line.lit ? line.ink : Theme.dim; opacity: line.lit ? 0.8 : 1; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.Medium; elide: Text.ElideRight }
            }
            MouseArea { id: lineHit; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: Qt.PointingHandCursor; onClicked: mouse => { if (line.isSwitch && mouse.button === Qt.LeftButton) line.flipped(); else line.more(); } }
            Item {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 6
                width: 36
                height: 42
                Rectangle { anchors.fill: parent; radius: 10; visible: arrowHit.containsMouse; color: line.lit ? Qt.rgba(line.ink.r, line.ink.g, line.ink.b, 0.14) : Theme.over(0.10) }
                Icon { anchors.centerIn: parent; facet: "chevron-right"; size: 15; tint: line.lit ? line.ink : Theme.dim }
                MouseArea { id: arrowHit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: line.more() }
            }
        }

        Flickable {
            visible: sheet.main
            anchors.fill: parent
            contentHeight: body.height + 20
            interactive: contentHeight > height + 24
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: body
                width: parent.width
                spacing: 18

                Item {
                    id: lines
                    width: parent.width
                    // three across; what's left over shares the last row
                    readonly property var keys: { var k = []; for (var i = 0; i < children.length; i++) if (children[i].flipped !== undefined && children[i].wanted) k.push(children[i]); return k; }
                    height: Math.ceil(keys.length / 3) * 114 - 10
                    function place(k) {
                        var n = keys.indexOf(k), row = Math.floor(n / 3), across = Math.min(3, keys.length - row * 3), w = (width - 10 * (across - 1)) / across;
                        return Qt.rect((n % 3) * (w + 10), row * 114, w, 104);
                    }
                    Line {
                        label: Net.wired ? "Ethernet" : "Wi-Fi"
                        facet: Net.wired ? "net-wired" : Net.wifiEnabled ? "wifi-3" : "wifi-off"
                        sub: Net.wired ? (Net.online ? "Connected" : "Not connected") : !Net.wifiEnabled ? "Off" : Net.activeSsid !== "" ? Net.activeSsid : "Not connected"
                        isSwitch: !Net.wired && Net.hasWifi
                        on: Net.wifiEnabled
                        lit: Net.wired ? Net.online : isSwitch && on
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
                        sub: on ? "On" : "Off"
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
                        wanted: Eq.ready
                        label: "Equalizer"
                        facet: "sound"
                        isSwitch: false
                        lit: Eq.on
                        sub: Eq.label
                        onMore: Ui.openSettings("equalizer")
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
                        wanted: Updates.ready
                        label: "Update"
                        facet: "update"
                        isSwitch: false
                        sub: Updates.stagedVersion + " is ready"
                        onMore: Ui.openUpdates()
                    }
                }

                // the sliders
                Column {
                    width: parent.width
                    QuickSlider {
                        width: parent.width
                        label: "Sound"
                        facet: Audio.muted ? "vol-muted" : "vol-2"
                        value: Audio.volume
                        off: Audio.muted
                        canMute: true
                        more: true
                        onMoved: v => Audio.setVolume(v)
                        onMuteClicked: Audio.toggleMute()
                        onOpened: Ui.openSettings("sound")
                    }
                    QuickSlider {
                        visible: sheet.deck.brightness >= 0
                        width: parent.width
                        label: "Screen"
                        facet: "weather-clear"
                        value: Math.max(0, sheet.deck.brightness) / 100
                        onMoved: v => sheet.deck.setBright(v)
                    }
                    QuickSlider {
                        visible: sheet.micReady
                        width: parent.width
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
                        QuickSlider {
                            required property var modelData
                            width: lines.width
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

                // what's playing
                Item {
                    visible: sheet.deck.mediaTitle !== ""
                    width: parent.width
                    height: 76
                    SlantBox { anchors.fill: parent; round: 16; metal: false; color: Theme.over(0.065); edge: Theme.over(0.13) }
                    Icon { x: 20; anchors.verticalCenter: parent.verticalCenter; facet: "music"; size: 28 }
                    Column {
                        x: 64
                        width: parent.width - 64 - 142
                        anchors.verticalCenter: parent.verticalCenter
                        Text { width: parent.width; text: sheet.deck.mediaTitle; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 19; font.weight: Font.DemiBold; elide: Text.ElideRight }
                        Text { width: parent.width; visible: text !== ""; text: [sheet.deck.mediaArtist, sheet.deck.mediaPlayer].filter(x => x !== "").join(", "); textFormat: Text.PlainText; color: Theme.dim; font.family: Theme.font; font.pixelSize: 16; elide: Text.ElideRight }
                    }
                    Row {
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        IconButton { facet: "back"; iconSize: 19; onClicked: sheet.deck.media("prev") }
                        IconButton { facet: sheet.deck.mediaStatus === "Playing" ? "pause" : "play"; iconSize: 22; onClicked: sheet.deck.media("toggle") }
                        IconButton { facet: "next"; iconSize: 19; onClicked: sheet.deck.media("next") }
                    }
                }

                // along the bottom: the pages
                Row {
                    width: parent.width
                    Repeater {
                        model: [["Screen", "display"], [Security.status !== null && !Security.protectedOk ? "Check security" : "Security", "security"], ["Settings", ""], ["More", "more"]]
                        delegate: Item {
                            id: foot
                            required property var modelData
                            required property int index
                            readonly property bool wrong: index === 1 && Security.status !== null && !Security.protectedOk
                            width: lines.width / 4
                            height: 46
                            SlantBox { anchors.fill: parent; round: 12; metal: false; color: footHit.containsMouse ? Theme.over(0.11) : Theme.over(0.0) }
                            Text { anchors.centerIn: parent; text: foot.modelData[0]; color: foot.wrong ? Theme.warn : footHit.containsMouse ? Theme.text : Theme.dim; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
                            MouseArea {
                                id: footHit
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: foot.index === 2 ? Ui.openSettings("") : (Ui.deckView = foot.modelData[1])
                            }
                        }
                    }
                }
            }
        }
    }
}
