import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "lib/logic.js" as Logic

// Control deck (bottom-right, above the taskbar). The main page stays short:
// greeting, six quick tiles, volume, and one line each for display and
// security. Details open as their own page inside the deck.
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
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-deck"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    property bool showWifi: false
    property bool animatedBg: true
    property string confirm: ""   // "classic" waiting for a second click

    onVisibleChanged: {
        confirm = "";
        showWifi = false;
        if (visible) {
            if (!bgStatus.running) bgStatus.running = true;
            Net.refresh();
            Display.refresh();
            Security.refresh();
        }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Hours
    }

    // First letter capitalised: "greg" -> "Greg".
    readonly property string userName: {
        var n = Quickshell.env("USER") || "friend";
        return n.charAt(0).toUpperCase() + n.slice(1);
    }
    readonly property var mainOutput: Display.outputs.length > 0 ? Display.outputs[0] : null

    Process {
        id: bgStatus
        command: ["facet-wallpaper", "status"]
        stdout: StdioCollector {
            onStreamFinished: deck.animatedBg = this.text.trim() === "on"
        }
    }

    Timer {
        id: confirmReset
        interval: 4000
        onTriggered: deck.confirm = ""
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

    Glass {
        id: card
        strong: true
        revealed: deck.visible
        revealOrigin: Item.BottomRight
        width: Math.min(420, deck.width - Theme.gap * 2)
        height: Math.min(deck.height - Theme.barHeight - Theme.gap * 4, flick.contentHeight + 36)
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        anchors.bottomMargin: Theme.barHeight + Theme.gap * 2
        anchors.rightMargin: Theme.gap
        radius: 24
        Behavior on height { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }

        MouseArea { anchors.fill: parent }   // keep clicks inside

        Flickable {
            id: flick
            anchors.fill: parent
            anchors.margins: 18
            contentHeight: Ui.deckView === "main" ? mainPage.implicitHeight : detail.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            // ---------------- Main page ----------------
            ColumnLayout {
                id: mainPage
                visible: Ui.deckView === "main"
                width: flick.width
                spacing: 16

                // Greeting
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Rectangle {
                        implicitWidth: 46
                        implicitHeight: 46
                        radius: 23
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
                            font.pixelSize: 20
                            font.weight: Font.Bold
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text {
                            text: Logic.greeting(clock.date.getHours()) + ", " + deck.userName
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: "Vertex OS " + Ui.version
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 13
                        }
                    }
                    IconButton {
                        implicitWidth: 38
                        implicitHeight: 38
                        icons: ["configure-symbolic", "preferences-system-symbolic", "preferences-system"]
                        facet: "settings"
                        iconSize: 19
                        tint: Theme.text
                        onClicked: { Ui.run(["facet-open", "settings"]); Ui.deckOpen = false; }
                    }
                }

                // Quick tiles (two rows of three)
                GridLayout {
                    Layout.fillWidth: true
                    columns: 3
                    rowSpacing: 10
                    columnSpacing: 10

                    DeckTile {
                        Layout.fillWidth: true
                        label: "Internet"
                        facet: Net.wired ? "net-wired" : "wifi-3"
                        sub: Net.wired ? "Wired" : (Net.activeSsid !== "" ? Net.activeSsid : (Net.online ? "Connected" : "Offline"))
                        icons: [Net.icon, "network-wired", "network-wireless"]
                        lit: Net.online
                        onClicked: { Ui.deckView = "internet"; if (!Net.wired) Net.scan(false); }
                    }
                    DeckTile {
                        Layout.fillWidth: true
                        label: "Bluetooth"
                        facet: "bluetooth"
                        icons: ["preferences-system-bluetooth-symbolic", "preferences-system-bluetooth", "bluetooth"]
                        onClicked: { Ui.deckOpen = false; Ui.run(["facet-open", "bluetooth"]); }
                    }
                    DeckTile {
                        Layout.fillWidth: true
                        label: "Night light"
                        facet: "night"
                        icons: ["redshift-status-on", "weather-clear-night-symbolic", "weather-clear-night"]
                        onClicked: { Ui.deckOpen = false; Ui.run(["facet-open", "nightlight"]); }
                    }
                    DeckTile {
                        Layout.fillWidth: true
                        label: "Screenshot"
                        facet: "screenshot"
                        icons: ["camera-photo-symbolic", "spectacle", "applets-screenshooter"]
                        onClicked: { Ui.deckOpen = false; Ui.run(["facet-open", "screenshot"]); }
                    }
                    DeckTile {
                        Layout.fillWidth: true
                        label: "Background"
                        facet: "background"
                        sub: deck.animatedBg ? "Animated" : "Still"
                        icons: ["preferences-desktop-wallpaper-symbolic", "preferences-desktop-wallpaper"]
                        lit: deck.animatedBg
                        onClicked: {
                            deck.animatedBg = !deck.animatedBg;
                            Ui.run(["facet-wallpaper", deck.animatedBg ? "on" : "off"]);
                        }
                    }
                    DeckTile {
                        Layout.fillWidth: true
                        label: "Updates"
                        facet: "update"
                        sub: Updates.ready ? Updates.stagedVersion + " ready" : ""
                        icons: ["system-software-update-symbolic", "system-software-update"]
                        lit: Updates.ready
                        badge: Updates.ready
                        onClicked: Ui.openUpdates()
                    }
                }

                // Volume
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    IconButton {
                        implicitWidth: 36
                        implicitHeight: 36
                        icon: Audio.icon
                        icons: ["audio-volume-high"]
                        iconSize: 19
                        tint: Audio.muted ? Theme.bad : Theme.text
                        onClicked: Audio.toggleMute()
                    }
                    FSlider {
                        Layout.fillWidth: true
                        value: Audio.volume
                        onMoved: v => Audio.setVolume(v)
                    }
                    Text {
                        text: Math.round(Audio.volume * 100) + "%"
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 13
                        Layout.preferredWidth: 40
                        horizontalAlignment: Text.AlignRight
                    }
                }

                // One-line summaries that open their detail page
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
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
                        value: ""
                        onClicked: Ui.deckView = "more"
                    }
                }

                // Power
                FButton {
                    Layout.fillWidth: true
                    implicitHeight: 44
                    text: "Power  ›"
                    onClicked: Ui.togglePower()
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
                        font.pixelSize: 17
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

                // More: rarely used options
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: Ui.deckView === "more"
                    spacing: 6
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
                        onClicked: { Ui.deckOpen = false; Ui.run(["facet-open", "sound-settings"]); }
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
                        value: Ui.taskbarAutoHide ? "On" : "Off"
                        valueColor: Ui.taskbarAutoHide ? Theme.good : Theme.dim
                        onClicked: Ui.setTaskbarAutoHide(!Ui.taskbarAutoHide)
                    }
                    DeckRow {
                        Layout.fillWidth: true
                        icons: ["tools-report-bug-symbolic", "tools-report-bug", "dialog-warning"]
                        label: "Report a problem"
                        facet: "bug"
                        onClicked: { Ui.deckOpen = false; Ui.run(["facet-report", "manual"]); }
                    }
                    DeckRow {
                        Layout.fillWidth: true
                        icons: ["preferences-desktop-symbolic", "preferences-desktop"]
                        label: deck.confirm === "classic" ? "Click again to switch" : "Classic Plasma desktop"
                        value: deck.confirm === "classic" ? "" : "Turns Vertex off"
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
