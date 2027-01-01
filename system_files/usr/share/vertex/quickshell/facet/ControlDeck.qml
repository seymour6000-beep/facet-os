import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "lib/logic.js" as Logic

// Control deck (bottom-right, above the taskbar). Alloy 2 (2.0.0): four big
// switches (internet, Bluetooth, night light, game mode), sound and brightness
// sliders and what's playing. Display and Security keep their one-line
// summaries; everything else (Screenshot, Background, Updates, Files, sound and
// controller settings, apps, Report a problem, classic desktop, auto-hide
// taskbar) lives under More. Details open as their own page inside the deck.
// The switches go through /usr/libexec/facet/deck, which does nothing harmful
// when a tool is missing.
PanelWindow {
    id: deck

    visible: Ui.deckOpen
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    BackgroundEffect.blurRegion: !Theme.glass || !visible ? null : levers.visible ? levers.glassArea : card.glassArea
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-deck"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    property bool showWifi: false
    property bool animatedBg: true
    property string confirm: ""   // "classic" waiting for a second click

    // Switch states from `deck status` ("none" = not on this PC).
    property string btState: "none"
    property string nightState: "none"
    property bool gameMode: false
    property int brightness: -1    // 0..100, -1 = can't be changed here
    property int pendingBrightness: -1

    // What's playing (from `deck media`); empty title = nothing, card hidden.
    property string mediaStatus: ""
    property string mediaTitle: ""
    property string mediaArtist: ""
    property string mediaPlayer: ""

    // Alloy: the slanted sheet (Levers.qml); small screens and other taskbar styles keep the panel
    readonly property bool sheet: width >= 1100 && height >= 800 && !Theme.tablet
    readonly property int hour: clock.date.getHours()
    function flipBt() { btState = btState === "on" ? "off" : "on"; flip("bt", btState === "on"); }
    function flipNight() { nightState = nightState === "on" ? "off" : "on"; flip("night", nightState === "on"); }
    function flipGame() { gameMode = !gameMode; flip("game", gameMode); }
    function setBright(v) {
        brightness = Math.max(1, Math.round(v * 100));
        pendingBrightness = brightness;
        if (!brightSend.running) brightSend.start();
    }

    readonly property string helper: "/usr/libexec/facet/deck"

    onVisibleChanged: {
        if (visible) Eq.look();
        confirm = "";
        showWifi = false;
        if (visible) {
            levers.enter();
            if (!bgStatus.running) bgStatus.running = true;
            deck.refreshSwitches();
            deck.refreshMedia();
            Net.refresh();
            Display.refresh();
            Security.refresh();
        }
    }

    function refreshSwitches() {
        if (!switchStatus.running) switchStatus.running = true;
    }
    function refreshMedia() {
        if (!mediaStatusProc.running) mediaStatusProc.running = true;
    }
    function parseStatus(txt) {
        var lines = (txt || "").split("\n");
        for (var i = 0; i < lines.length; i++) {
            var kv = lines[i].trim().split("=");
            if (kv.length !== 2) continue;
            if (kv[0] === "bt") deck.btState = kv[1];
            else if (kv[0] === "night") deck.nightState = kv[1];
            else if (kv[0] === "game") deck.gameMode = kv[1] === "on";
            else if (kv[0] === "bright") {
                var b = parseInt(kv[1]);
                deck.brightness = isNaN(b) ? -1 : Math.max(0, Math.min(100, b));
            }
        }
    }
    function parseMedia(txt) {
        var line = (txt || "").split("\n")[0];
        var parts = line.split("\t");
        if (parts.length < 2 || parts[1].trim() === "") {
            deck.mediaStatus = "";
            deck.mediaTitle = "";
            deck.mediaArtist = "";
            deck.mediaPlayer = "";
            return;
        }
        deck.mediaStatus = parts[0];
        deck.mediaTitle = parts[1];
        deck.mediaArtist = parts.length > 2 ? parts[2] : "";
        deck.mediaPlayer = parts.length > 3 ? parts[3] : "";
    }
    function flip(what, on) {
        Ui.run([deck.helper, what, on ? "on" : "off"]);
        recheck.restart();
    }
    function media(cmd) {
        Ui.run([deck.helper, "media", cmd]);
        if (cmd === "toggle") deck.mediaStatus = deck.mediaStatus === "Playing" ? "Paused" : "Playing";
        mediaSoon.restart();
    }

    SystemClock {
        id: clock
        precision: SystemClock.Hours
    }

    // First letter capitalised: "greg" -> "Greg".
    readonly property string userName: Ui.accountName || "friend"
    readonly property var mainOutput: Display.outputs.length > 0 ? Display.outputs[0] : null

    Process {
        id: bgStatus
        command: ["facet-wallpaper", "status"]
        stdout: StdioCollector {
            onStreamFinished: deck.animatedBg = this.text.trim() === "on"
        }
    }

    Process {
        id: switchStatus
        command: [deck.helper, "status"]
        stdout: StdioCollector {
            onStreamFinished: deck.parseStatus(this.text)
        }
    }

    Process {
        id: mediaStatusProc
        command: [deck.helper, "media"]
        stdout: StdioCollector {
            onStreamFinished: deck.parseMedia(this.text)
        }
    }

    Timer {
        id: confirmReset
        interval: 4000
        onTriggered: deck.confirm = ""
    }

    // Read the switches back a moment after flipping one (the tools are slow).
    Timer {
        id: recheck
        interval: 1500
        onTriggered: deck.refreshSwitches()
    }

    Timer {
        id: mediaSoon
        interval: 700
        onTriggered: deck.refreshMedia()
    }

    Timer {
        interval: 3000
        repeat: true
        running: deck.visible
        onTriggered: deck.refreshMedia()
    }

    // Brightness: send at most a few times a second while dragging.
    Timer {
        id: brightSend
        interval: 120
        onTriggered: {
            if (deck.pendingBrightness >= 0) {
                Ui.run([deck.helper, "bright", String(deck.pendingBrightness)]);
                deck.pendingBrightness = -1;
            }
        }
    }

    // Invisible catcher (no darkening): click outside to close.
    MouseArea {
        anchors.fill: parent
        onClicked: Ui.deckOpen = false
    }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: {
            if (Ui.deckView !== "main") Ui.deckView = "main";
            else Ui.deckOpen = false;
        }
    }

    Levers {
        id: levers
        visible: deck.sheet
        deck: deck
        pageTall: detail.implicitHeight
        width: parent.width
        height: parent.height - Theme.barHeight - Theme.gap
    }

    LiftCard {          // 5.0: rises out of the taskbar's line of light
        id: card
        visible: !deck.sheet
        strong: true
        revealed: deck.visible
        revealOrigin: Item.BottomRight
        width: Math.min(440, deck.width - Theme.gap * 2)
        height: Math.min(deck.height - Theme.barHeight - Theme.gap * 4, flick.contentHeight + 36)
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        anchors.bottomMargin: Theme.barHeight + Theme.gap + gap
        anchors.rightMargin: lifted ? 34 : Theme.gap
        radius: 24
        Behavior on height { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }

        MouseArea { anchors.fill: parent }   // keep clicks inside

        Flickable {
            id: flick
            parent: deck.sheet ? levers.page : card.inside
            visible: !deck.sheet || Ui.deckView !== "main"
            anchors.fill: parent
            anchors.margins: deck.sheet ? 0 : 18
            contentHeight: Ui.deckView === "main" ? mainPage.implicitHeight : detail.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            // ---------------- Main page ----------------
            ColumnLayout {
                id: mainPage
                visible: Ui.deckView === "main"
                width: flick.width
                spacing: 14

                // Greeting, settings and power
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Rectangle {
                        implicitWidth: 42
                        implicitHeight: 42
                        radius: Theme.cornerR(21)
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: Theme.accent }
                            GradientStop { position: 1; color: Theme.accent2 }
                        }
                        Text {
                            anchors.centerIn: parent
                            text: deck.userName.charAt(0)
                            color: "white"
                            font.family: Theme.font
                            font.pixelSize: 19
                            font.weight: Font.Bold
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            Layout.fillWidth: true
                            text: Logic.greeting(clock.date.getHours()) + ", " + deck.userName
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }
                        Text {
                            text: Ui.osLabel()
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 14
                        }
                    }
                    IconButton {
                        implicitWidth: 36
                        implicitHeight: 36
                        icons: ["configure-symbolic", "preferences-system-symbolic", "preferences-system"]
                        facet: "settings"
                        iconSize: 18
                        tint: Theme.text
                        onClicked: { Ui.run(["facet-open", "settings"]); Ui.deckOpen = false; }
                    }
                    IconButton {
                        implicitWidth: 36
                        implicitHeight: 36
                        icons: ["system-shutdown-symbolic", "system-shutdown"]
                        facet: "power"
                        iconSize: 18
                        tint: Theme.text
                        onClicked: Ui.togglePower()
                    }
                }

                // Four big switches
                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    rowSpacing: 8
                    columnSpacing: 8

                    DeckSwitch {
                        Layout.fillWidth: true
                        label: Net.wired ? "Ethernet" : "Wi-Fi"
                        facet: Net.wired ? "net-wired" : (Net.wifiEnabled ? "wifi-3" : "wifi-off")
                        icons: [Net.icon, "network-wired", "network-wireless"]
                        sub: Net.wired ? (Net.online ? "Connected" : "Not connected")
                           : !Net.wifiEnabled ? "Off"
                           : (Net.activeSsid !== "" ? Net.activeSsid : (Net.online ? "Connected" : "Not connected"))
                        active: Net.online
                        onClicked: {
                            // Wi-Fi flips on/off here; a cable just opens its page.
                            if (!Net.wired && Net.hasWifi) Net.setWifi(!Net.wifiEnabled);
                            else { Ui.deckView = "internet"; if (!Net.wired) Net.scan(false); }
                        }
                        onMore: { Ui.deckView = "internet"; if (!Net.wired) Net.scan(false); }
                    }
                    DeckSwitch {
                        Layout.fillWidth: true
                        label: "Bluetooth"
                        facet: "bluetooth"
                        icons: ["preferences-system-bluetooth-symbolic", "preferences-system-bluetooth", "bluetooth"]
                        sub: deck.btState === "on" ? "On" : deck.btState === "off" ? "Off" : "Settings"
                        active: deck.btState === "on"
                        onClicked: {
                            if (deck.btState === "none") { Ui.deckOpen = false; Ui.openSettings("bluetooth"); return; }
                            deck.btState = deck.btState === "on" ? "off" : "on";
                            deck.flip("bt", deck.btState === "on");
                        }
                        onMore: Ui.openSettings("bluetooth")
                    }
                    DeckSwitch {
                        Layout.fillWidth: true
                        label: "Night light"
                        facet: "night"
                        icons: ["redshift-status-on", "weather-clear-night-symbolic", "weather-clear-night"]
                        sub: deck.nightState === "on" ? "On" : deck.nightState === "off" ? "Off" : "Settings"
                        active: deck.nightState === "on"
                        onClicked: {
                            if (deck.nightState === "none") { Ui.deckOpen = false; Ui.run(["facet-open", "nightlight"]); return; }
                            deck.nightState = deck.nightState === "on" ? "off" : "on";
                            deck.flip("night", deck.nightState === "on");
                        }
                        onMore: { Ui.deckOpen = false; Ui.run(["facet-open", "nightlight"]); }
                    }
                    DeckSwitch {
                        Layout.fillWidth: true
                        label: "Game mode"
                        facet: "controller"
                        icons: ["input-gaming-symbolic", "input-gaming"]
                        sub: deck.gameMode ? "On · do not disturb" : "Off"
                        active: deck.gameMode
                        onClicked: {
                            deck.gameMode = !deck.gameMode;
                            deck.flip("game", deck.gameMode);
                        }
                        onMore: Ui.openSettings("gaming")
                    }
                }

                // 6.3: on a PC with a touch screen
                RowLayout {
                    visible: Theme.touch
                    Layout.fillWidth: true
                    spacing: 8
                    FButton { Layout.fillWidth: true; text: "Keyboard"; onClicked: { Ui.deckOpen = false; Ui.oskWanted = true; } }
                    FButton { Layout.fillWidth: true; text: "Turn the screen"; onClicked: Quickshell.execDetached(["/usr/libexec/facet/tablet.py", "turn"]) }
                    FButton { Layout.fillWidth: true; text: "Tablet"; onClicked: Ui.openSettings("tablet") }
                }

                // Sound
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        IconButton {
                            implicitWidth: 30
                            implicitHeight: 30
                            facet: !Audio.ready || Audio.muted || Audio.volume <= 0.001 ? "vol-muted" : Audio.volume < 0.34 ? "vol-0" : Audio.volume < 0.67 ? "vol-1" : "vol-2"
                            icon: Audio.icon
                            icons: ["audio-volume-high"]
                            iconSize: 17
                            tint: Audio.muted ? Theme.bad : Theme.text
                            onClicked: Audio.toggleMute()
                        }
                        Text {
                            text: "Sound"
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                        }
                        Text {
                            Layout.fillWidth: true
                            text: Audio.deviceName + " ›"
                            color: soundLink.containsMouse ? Theme.text : Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 14
                            elide: Text.ElideRight
                            MouseArea {
                                id: soundLink
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Ui.openSettings("sound")
                            }
                        }
                        // 6.1: the equalizer's preset; 2.1: opens its page
                        Rectangle {
                            visible: Eq.ready
                            implicitWidth: eqText.implicitWidth + 18
                            implicitHeight: 24
                            radius: Theme.cornerR(8)
                            color: Eq.on ? Theme.acc(0.22) : eqMouse.containsMouse ? Theme.hover : Theme.field
                            border.width: 1
                            border.color: Eq.on ? Theme.lit(0.45) : Theme.edge
                            Text { id: eqText; anchors.centerIn: parent; text: Eq.on ? Eq.label : "Equalizer"; textFormat: Text.PlainText; color: Eq.on || eqMouse.containsMouse ? Theme.text : Theme.dim; font.family: Theme.font; font.pixelSize: 12 }
                            MouseArea { id: eqMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Ui.openSettings("equalizer") }
                        }
                        Text {
                            text: Math.round(Audio.volume * 100) + "%"
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 15
                        }
                    }
                    FSlider {
                        Layout.fillWidth: true
                        value: Audio.volume
                        onMoved: v => Audio.setVolume(v)
                    }
                }

                // Brightness (hidden when this screen's brightness can't be set)
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: deck.brightness >= 0
                    spacing: 2
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Item {
                            implicitWidth: 30
                            implicitHeight: 30
                            Icon {
                                anchors.centerIn: parent
                                facet: "weather-clear"
                                names: ["display-brightness-symbolic", "video-display-symbolic", "video-display"]
                                size: 17
                                tint: Theme.text
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: "Brightness"
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: Math.max(0, deck.brightness) + "%"
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 15
                        }
                    }
                    FSlider {
                        Layout.fillWidth: true
                        value: Math.max(0, deck.brightness) / 100
                        onMoved: v => {
                            deck.brightness = Math.max(1, Math.round(v * 100));
                            deck.pendingBrightness = deck.brightness;
                            if (!brightSend.running) brightSend.start();
                        }
                    }
                }

                // What's playing (hidden when nothing is)
                Rectangle {
                    Layout.fillWidth: true
                    visible: deck.mediaTitle !== ""
                    implicitHeight: 64
                    radius: Theme.cornerR(14)
                    color: Theme.field
                    border.width: 1
                    border.color: Theme.edge

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 8
                        spacing: 10
                        Rectangle {
                            implicitWidth: 44
                            implicitHeight: 44
                            radius: Theme.cornerR(10)
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: Theme.accent2 }
                                GradientStop { position: 1; color: Theme.accent }
                            }
                            Icon {
                                anchors.centerIn: parent
                                facet: "music"
                                names: ["audio-x-generic-symbolic", "audio-x-generic"]
                                size: 20
                                tint: "white"
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                Layout.fillWidth: true
                                text: deck.mediaTitle
                                textFormat: Text.PlainText
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 16
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                visible: text !== ""
                                text: [deck.mediaArtist, deck.mediaPlayer].filter(x => x !== "").join(" · ")
                                textFormat: Text.PlainText
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 14
                                elide: Text.ElideRight
                            }
                        }
                        IconButton {
                            implicitWidth: 32
                            implicitHeight: 32
                            facet: "back"
                            icons: ["media-skip-backward-symbolic", "media-skip-backward"]
                            iconSize: 16
                            tint: Theme.text
                            onClicked: deck.media("prev")
                        }
                        IconButton {
                            implicitWidth: 32
                            implicitHeight: 32
                            facet: deck.mediaStatus === "Playing" ? "pause" : "play"
                            icons: deck.mediaStatus === "Playing" ? ["media-playback-pause-symbolic", "media-playback-pause"] : ["media-playback-start-symbolic", "media-playback-start"]
                            iconSize: 16
                            tint: Theme.text
                            onClicked: deck.media("toggle")
                        }
                        IconButton {
                            implicitWidth: 32
                            implicitHeight: 32
                            facet: "next"
                            icons: ["media-skip-forward-symbolic", "media-skip-forward"]
                            iconSize: 16
                            tint: Theme.text
                            onClicked: deck.media("next")
                        }
                    }
                }

                // One-line summaries that open their detail page
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    DeckRow {
                        Layout.fillWidth: true
                        visible: Updates.ready
                        icons: ["system-software-update-symbolic", "system-software-update"]
                        iconTint: Theme.good
                        label: "Updates"
                        facet: "update"
                        value: Updates.stagedVersion + " ready"
                        valueColor: Theme.good
                        onClicked: Ui.openUpdates()
                    }
                    DeckRow {
                        Layout.fillWidth: true
                        icons: ["video-display-symbolic", "video-display"]
                        label: "Display"
                        facet: "display"
                        value: deck.mainOutput && deck.mainOutput.current
                               ? deck.mainOutput.current.w + "×" + deck.mainOutput.current.h + " · " + Math.round(deck.mainOutput.current.hz) + " Hz"
                               : ""
                        onClicked: Ui.deckView = "display"
                    }
                    DeckRow {
                        Layout.fillWidth: true
                        icons: Security.protectedOk ? ["security-high-symbolic", "security-high"] : ["security-medium-symbolic", "security-medium"]
                        iconTint: Security.protectedOk ? Theme.good : Theme.warn
                        label: "Security"
                        facet: Security.protectedOk ? "shield-ok" : "shield-warn"
                        value: Security.status === null ? "Checking…" : (Security.protectedOk ? "Protected ✓" : "Needs a look")
                        valueColor: Security.protectedOk ? Theme.good : Theme.warn
                        onClicked: Ui.deckView = "security"
                    }
                    DeckRow {
                        Layout.fillWidth: true
                        icons: ["view-more-horizontal-symbolic", "view-more-symbolic", "application-menu"]
                        label: "More"
                        facet: "more"
                        value: "Screenshot, background, updates…"
                        onClicked: Ui.deckView = "more"
                    }
                }
            }

            // ---------------- Detail pages ----------------
            ColumnLayout {
                id: detail
                visible: Ui.deckView !== "main"
                width: flick.width
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    IconButton {
                        implicitWidth: 36
                        implicitHeight: 36
                        icons: ["go-previous-symbolic", "go-previous"]
                        facet: "back"
                        iconSize: 18
                        tint: Theme.text
                        onClicked: Ui.deckView = "main"
                    }
                    Text {
                        Layout.fillWidth: true
                        text: Ui.deckView === "internet" ? "Internet"
                            : Ui.deckView === "display" ? "Display"
                            : Ui.deckView === "security" ? "Security" : "More"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                    }
                }

                NetworkSection {
                    Layout.fillWidth: true
                    visible: Ui.deckView === "internet"
                    showList: !Net.wired || deck.showWifi
                }
                FButton {
                    Layout.fillWidth: true
                    visible: Ui.deckView === "internet" && Net.wired && Net.hasWifi && !deck.showWifi
                    text: "Show Wi-Fi networks"
                    onClicked: { deck.showWifi = true; Net.scan(false); }
                }

                DisplaySection {
                    Layout.fillWidth: true
                    visible: Ui.deckView === "display"
                }

                SecuritySection {
                    Layout.fillWidth: true
                    visible: Ui.deckView === "security"
                }

                // More: everything that used to be a tile, plus rarely used options
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.deckView === "more"
                    spacing: 6
                    DeckRow {
                        Layout.fillWidth: true
                        icons: ["camera-photo-symbolic", "spectacle", "applets-screenshooter"]
                        label: "Screenshot"
                        facet: "screenshot"
                        onClicked: { Ui.deckOpen = false; Ui.run(["facet-open", "screenshot"]); }
                    }
                    DeckRow {
                        Layout.fillWidth: true
                        icons: ["preferences-desktop-wallpaper-symbolic", "preferences-desktop-wallpaper"]
                        label: "Background"
                        facet: "background"
                        value: deck.animatedBg ? "Animated" : "Still"
                        valueColor: deck.animatedBg ? Theme.good : Theme.dim
                        onClicked: {
                            deck.animatedBg = !deck.animatedBg;
                            Ui.run(["facet-wallpaper", deck.animatedBg ? "on" : "off"]);
                        }
                    }
                    DeckRow {
                        Layout.fillWidth: true
                        icons: ["preferences-desktop-wallpaper-symbolic", "preferences-desktop-wallpaper"]
                        label: "Choose a background"
                        facet: "background"
                        onClicked: Ui.openSettings("appearance")
                    }
                    DeckRow {
                        Layout.fillWidth: true
                        icons: ["system-software-update-symbolic", "system-software-update"]
                        label: "Updates"
                        facet: "update"
                        value: Updates.ready ? Updates.stagedVersion + " ready" : ""
                        valueColor: Updates.ready ? Theme.good : Theme.dim
                        onClicked: Ui.openUpdates()
                    }
                    DeckRow {
                        Layout.fillWidth: true
                        icons: ["preferences-system-symbolic", "preferences-system"]
                        label: "All settings"
                        facet: "settings"
                        onClicked: { Ui.deckOpen = false; Ui.run(["facet-open", "settings"]); }
                    }
                    DeckRow {
                        Layout.fillWidth: true
                        icons: ["folder-symbolic", "system-file-manager", "folder"]
                        label: "Files"
                        facet: "files"
                        onClicked: { Ui.deckOpen = false; Ui.run(["facet-open", "files"]); }
                    }
                    DeckRow {
                        Layout.fillWidth: true
                        icons: ["audio-card-symbolic", "audio-card"]
                        label: "Sound settings"
                        facet: "sound"
                        value: Audio.deviceName
                        onClicked: Ui.openSettings("sound")
                    }
                    DeckRow {
                        Layout.fillWidth: true
                        icons: ["input-gaming-symbolic", "input-gaming"]
                        label: "Controllers"
                        facet: "controller"
                        onClicked: { Ui.deckOpen = false; Ui.run(["facet-open", "controllers"]); }
                    }
                    DeckRow {
                        Layout.fillWidth: true
                        icons: ["system-software-install-symbolic", "system-software-install"]
                        label: "Get apps"
                        facet: "store"
                        onClicked: { Ui.deckOpen = false; Ui.run(["facet-open", "store"]); }
                    }
                    DeckRow {
                        Layout.fillWidth: true
                        icons: ["go-bottom-symbolic", "go-bottom", "view-split-top-bottom"]
                        label: "Auto-hide taskbar"
                        facet: "fullscreen"
                        value: Ui.taskbarAutoHide ? "On" : "Off"
                        valueColor: Ui.taskbarAutoHide ? Theme.good : Theme.dim
                        onClicked: Ui.setTaskbarAutoHide(!Ui.taskbarAutoHide)
                    }
                    DeckRow {
                        Layout.fillWidth: true
                        icons: ["tools-report-bug-symbolic", "tools-report-bug", "dialog-warning"]
                        label: "Report a problem"
                        facet: "bug"
                        onClicked: Ui.reportProblem()
                    }
                    DeckRow {
                        Layout.fillWidth: true
                        // KDE sessions only: inside Alloy on Niri there's no Plasma to switch to
                        // (click the version number on the sign-in screen for the KDE desktop)
                        visible: Quickshell.env("VERTEX_COMPOSITOR") !== "niri"
                        facet: "logout"
                        icons: ["preferences-desktop-symbolic", "preferences-desktop"]
                        label: deck.confirm === "classic" ? "Click again to switch" : "Classic Plasma desktop"
                        value: deck.confirm === "classic" ? "" : "Turns Aphelion off"
                        onClicked: {
                            if (deck.confirm !== "classic") {
                                deck.confirm = "classic";
                                confirmReset.restart();
                            } else {
                                Ui.deckOpen = false;
                                Ui.run(["facet-session", "--classic"]);
                            }
                        }
                    }
                }
            }
        }
    }
}
