import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Facet Settings (1.2.0): one calm window for the things you change. A column
// of pages on the left, the page on the right. KDE's full System Settings is
// one click away under "Advanced".
PanelWindow {
    id: win

    visible: Ui.settingsOpen
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "facet-settings"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    property var cfg: ({ wallpaper: "on", mouse: "flat", search: "on", motion: "full" })

    readonly property var pages: [
        { id: "display",    label: "Display",        facet: "display" },
        { id: "sound",      label: "Sound",          facet: "sound" },
        { id: "internet",   label: "Internet",       facet: "internet" },
        { id: "appearance", label: "Appearance",     facet: "background" },
        { id: "gaming",     label: "Gaming",         facet: "controller" },
        { id: "files",      label: "Files & search", facet: "files" },
        { id: "security",   label: "Security",       facet: "shield-ok" },
        { id: "account",    label: "Account & PIN",  facet: "lock" },
        { id: "updates",    label: "Updates",        facet: "update" },
        { id: "about",      label: "About",          facet: "settings" }
    ]

    onVisibleChanged: {
        if (visible) {
            if (!getProc.running) getProc.running = true;
            Display.refresh();
            Net.refresh();
            Security.refresh();
            Updates.refresh();
            keys.forceActiveFocus();
        }
    }

    function set(key, value) {
        var s = Object.assign({}, cfg);
        s[key] = value;
        cfg = s;
        Ui.run(["facet-settings", "set", key, value]);
        if (key === "motion") Theme.reduceMotion = value === "reduced";
    }

    Process {
        id: getProc
        command: ["facet-settings", "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { win.cfg = JSON.parse(this.text); } catch (e) { }
                Theme.reduceMotion = win.cfg.motion === "reduced";
            }
        }
    }

    // Invisible catcher (no darkening).
    MouseArea {
        anchors.fill: parent
        onClicked: Ui.settingsOpen = false
    }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Ui.settingsOpen = false
    }

    Glass {
        id: card
        strong: true
        revealed: win.visible
        width: Math.min(win.width - 40, 1120)
        height: Math.min(win.height - Theme.barHeight - 60, 780)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -Math.round(Theme.barHeight / 2)
        radius: 28

        MouseArea { anchors.fill: parent }

        RowLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 18

            // Pages
            ColumnLayout {
                Layout.preferredWidth: 250
                Layout.fillHeight: true
                spacing: 4

                RowLayout {
                    Layout.bottomMargin: 10
                    Layout.leftMargin: 8
                    spacing: 10
                    FacetLogo { implicitWidth: 28; implicitHeight: 28 }
                    Text {
                        text: "Settings"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 22
                        font.weight: Font.DemiBold
                    }
                }

                Repeater {
                    model: win.pages
                    delegate: Rectangle {
                        id: pg
                        required property var modelData
                        readonly property bool cur: Ui.settingsPage === modelData.id
                        Layout.fillWidth: true
                        implicitHeight: 46
                        radius: 14
                        color: cur ? Qt.rgba(0.36, 0.55, 1, 0.22) : (pm.containsMouse ? Theme.hover : "transparent")
                        border.width: cur ? 1 : 0
                        border.color: Qt.rgba(0.36, 0.55, 1, 0.45)
                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            spacing: 12
                            Icon { facet: pg.modelData.facet; size: 20; tint: pg.cur ? Theme.text : Theme.dim }
                            Text {
                                Layout.fillWidth: true
                                text: pg.modelData.label
                                color: pg.cur ? Theme.text : Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 15
                                font.weight: pg.cur ? Font.DemiBold : Font.Normal
                            }
                        }
                        MouseArea {
                            id: pm
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Ui.settingsPage = pg.modelData.id
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                DeckRow {
                    Layout.fillWidth: true
                    facet: "more"
                    label: "Advanced"
                    value: "KDE settings"
                    onClicked: { Ui.settingsOpen = false; Ui.run(["facet-open", "advanced-settings"]); }
                }
            }

            Rectangle {
                Layout.fillHeight: true
                implicitWidth: 1
                color: Theme.edge
            }

            // Page
            Flickable {
                id: flick
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: page.implicitHeight + 20
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: page
                    width: flick.width - 12
                    spacing: 16

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: {
                                for (var i = 0; i < win.pages.length; i++)
                                    if (win.pages[i].id === Ui.settingsPage) return win.pages[i].label;
                                return "";
                            }
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 24
                            font.weight: Font.DemiBold
                        }
                        IconButton {
                            implicitWidth: 38
                            implicitHeight: 38
                            facet: "close"
                            iconSize: 18
                            tint: Theme.text
                            onClicked: Ui.settingsOpen = false
                        }
                    }

                    DisplaySection { Layout.fillWidth: true; visible: Ui.settingsPage === "display" }

                    // Sound
                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: Ui.settingsPage === "sound"
                        spacing: 12
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12
                            IconButton {
                                implicitWidth: 40; implicitHeight: 40
                                facet: Audio.muted ? "vol-muted" : "vol-2"
                                iconSize: 20; tint: Audio.muted ? Theme.bad : Theme.text
                                onClicked: Audio.toggleMute()
                            }
                            FSlider { Layout.fillWidth: true; value: Audio.volume; onMoved: v => Audio.setVolume(v) }
                            Text { text: Math.round(Audio.volume * 100) + "%"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 14 }
                        }
                        SettingRow { title: "Output"; detail: Audio.deviceName }
                        FButton { text: "More sound settings"; onClicked: { Ui.settingsOpen = false; Ui.run(["facet-open", "sound-settings"]); } }
                    }

                    NetworkSection { Layout.fillWidth: true; visible: Ui.settingsPage === "internet" }

                    // Appearance
                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: Ui.settingsPage === "appearance"
                        spacing: 10
                        SettingRow {
                            title: "Animated background"
                            detail: "The aurora slowly drifts. Stops during games."
                            switchable: true
                            checked: win.cfg.wallpaper === "on"
                            onToggled: on => win.set("wallpaper", on ? "on" : "off")
                        }
                        SettingRow {
                            title: "Reduce motion"
                            detail: "Fewer animations in menus and windows."
                            switchable: true
                            checked: win.cfg.motion === "reduced"
                            onToggled: on => win.set("motion", on ? "reduced" : "full")
                        }
                        SettingRow {
                            title: "Auto-hide taskbar"
                            detail: "Slides away so windows and games get the whole screen. Touch the bottom edge to bring it back."
                            switchable: true
                            checked: Ui.taskbarAutoHide
                            onToggled: on => Ui.setTaskbarAutoHide(on)
                        }
                        SettingRow {
                            title: "Classic Plasma desktop"
                            detail: "Turns Facet off for this account (run facet-session --facet to come back)."
                            action: "Switch"
                            onActivated: { Ui.settingsOpen = false; Ui.run(["facet-session", "--classic"]); }
                        }
                    }

                    // Gaming
                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: Ui.settingsPage === "gaming"
                        spacing: 10
                        SettingRow {
                            title: "Mouse acceleration"
                            detail: "Off: the pointer moves exactly as far as your mouse (best for aiming)."
                            switchable: true
                            checked: win.cfg.mouse === "adaptive"
                            onToggled: on => win.set("mouse", on ? "adaptive" : "flat")
                        }
                        SettingRow {
                            title: "Game boost (HDR, DLSS, full performance)"
                            detail: "In Steam: game > Properties > Launch Options:  facet-game %command%"
                        }
                        SettingRow {
                            title: "Controllers"
                            action: "Open"
                            onActivated: { Ui.settingsOpen = false; Ui.run(["facet-open", "controllers"]); }
                        }
                    }

                    // Files & search
                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: Ui.settingsPage === "files"
                        spacing: 10
                        SettingRow {
                            title: "Fast file search"
                            detail: "Keeps a list of file names (not what's inside them) so searching in Files is instant. Game and cache folders are skipped."
                            switchable: true
                            checked: win.cfg.search === "on"
                            onToggled: on => win.set("search", on ? "on" : "off")
                        }
                    }

                    SecuritySection { Layout.fillWidth: true; visible: Ui.settingsPage === "security" }

                    // Account
                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: Ui.settingsPage === "account"
                        spacing: 10
                        SettingRow {
                            title: "Name and 4-digit PIN"
                            detail: "Change how Facet greets you and the PIN that unlocks this PC."
                            action: "Change"
                            onActivated: { Ui.settingsOpen = false; Ui.setupOpen = true; }
                        }
                    }

                    // Updates
                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: Ui.settingsPage === "updates"
                        spacing: 10
                        SettingRow {
                            title: "Facet OS " + Ui.version
                            detail: Updates.ready ? "Facet OS " + Updates.stagedVersion + " is ready — restart to finish." : "Check for updates, see what's new, or go back a version."
                            action: "Open Facet Updates"
                            onActivated: Ui.openUpdates()
                        }
                        SettingRow {
                            title: "Install updates automatically"
                            detail: "Downloads quietly once a day. A pop-up tells you when it's ready."
                            switchable: true
                            checked: Updates.autoOn
                            onToggled: on => Updates.act(on ? "auto-on" : "auto-off")
                        }
                    }

                    // About
                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: Ui.settingsPage === "about"
                        spacing: 10
                        RowLayout {
                            spacing: 16
                            FacetLogo { implicitWidth: 64; implicitHeight: 64 }
                            ColumnLayout {
                                spacing: 2
                                Text { text: "Facet OS " + Ui.version; color: Theme.text; font.family: Theme.font; font.pixelSize: 20; font.weight: Font.DemiBold }
                                Text { text: "Built on Bazzite · KDE Plasma · Linux"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 14 }
                            }
                        }
                        SettingRow {
                            title: "Report a problem"
                            action: "Report"
                            onActivated: { Ui.settingsOpen = false; Ui.run(["facet-report", "manual"]); }
                        }
                        SettingRow {
                            title: "Welcome tour"
                            action: "Show"
                            onActivated: { Ui.settingsOpen = false; Ui.welcomeOpen = true; }
                        }
                    }
                }
            }
        }
    }
}
