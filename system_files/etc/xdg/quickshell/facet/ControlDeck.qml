import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "lib/logic.js" as Logic

// Control deck (top-right): greeting, internet, sound, power, Facet options.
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

    property string confirm: ""   // power action waiting for a second click

    onVisibleChanged: {
        confirm = "";
        if (visible) {
            Net.refresh();
            Net.scan(false);
        }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Hours
    }

    function power(action, needsConfirm) {
        if (needsConfirm && confirm !== action) {
            confirm = action;
            confirmReset.restart();
            return;
        }
        confirm = "";
        Ui.deckOpen = false;
        Ui.run(["facet-power", action]);
    }

    Timer {
        id: confirmReset
        interval: 4000
        onTriggered: deck.confirm = ""
    }

    // Click outside to close.
    MouseArea {
        anchors.fill: parent
        onClicked: Ui.deckOpen = false
    }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Ui.deckOpen = false
    }

    Glass {
        id: card
        strong: true
        width: Math.min(400, deck.width - Theme.gap * 2)
        height: Math.min(deck.height - Theme.barHeight - Theme.gap * 4, flick.contentHeight + 32)
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: Theme.barHeight + Theme.gap * 2
        anchors.rightMargin: Theme.gap
        radius: 22

        MouseArea { anchors.fill: parent }   // keep clicks inside

        Flickable {
            id: flick
            anchors.fill: parent
            anchors.margins: 16
            contentHeight: body.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: body
                width: flick.width
                spacing: 14

                // Greeting
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Rectangle {
                        implicitWidth: 42
                        implicitHeight: 42
                        radius: 21
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: Theme.accent }
                            GradientStop { position: 1; color: Theme.accent2 }
                        }
                        Text {
                            anchors.centerIn: parent
                            text: (Quickshell.env("USER") || "?").charAt(0).toUpperCase()
                            color: "white"
                            font.family: Theme.font
                            font.pixelSize: 18
                            font.weight: Font.Bold
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            text: Logic.greeting(clock.date.getHours()) + ", " + (Quickshell.env("USER") || "friend")
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                        }
                        Text {
                            text: "Facet OS " + Ui.version
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                    }
                    IconButton {
                        implicitWidth: 34
                        implicitHeight: 34
                        icons: ["configure-symbolic", "preferences-system-symbolic", "preferences-system"]
                        iconSize: 18
                        tint: Theme.text
                        onClicked: { Ui.run(["facet-open", "settings"]); Ui.deckOpen = false; }
                    }
                }

                // Quick actions
                GridLayout {
                    Layout.fillWidth: true
                    columns: 4
                    rowSpacing: 8
                    columnSpacing: 8
                    Repeater {
                        model: [
                            { id: "bluetooth",   label: "Bluetooth",   icons: ["preferences-system-bluetooth-symbolic", "preferences-system-bluetooth", "bluetooth"] },
                            { id: "screenshot",  label: "Screenshot",  icons: ["camera-photo-symbolic", "spectacle", "applets-screenshooter"] },
                            { id: "update",      label: "Updates",     icons: ["system-software-update-symbolic", "system-software-update"] },
                            { id: "controllers", label: "Controllers", icons: ["input-gaming-symbolic", "input-gaming"] },
                            { id: "nightlight",  label: "Night light", icons: ["redshift-status-on", "weather-clear-night-symbolic", "weather-clear-night"] },
                            { id: "sound-settings", label: "Sound",    icons: ["audio-card-symbolic", "audio-card", "preferences-desktop-sound"] },
                            { id: "files",       label: "Files",       icons: ["folder-symbolic", "system-file-manager", "folder"] },
                            { id: "store",       label: "Apps",        icons: ["system-software-install-symbolic", "plasmadiscover", "system-software-install"] }
                        ]
                        delegate: Rectangle {
                            id: qa
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: 58
                            radius: 14
                            color: qaMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Theme.field
                            border.width: 1
                            border.color: Theme.edge
                            Column {
                                anchors.centerIn: parent
                                spacing: 4
                                Icon {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    names: qa.modelData.icons
                                    size: 18
                                    tint: Theme.text
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: qa.modelData.label
                                    color: Theme.text
                                    font.family: Theme.font
                                    font.pixelSize: 10
                                }
                            }
                            MouseArea {
                                id: qaMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { Ui.deckOpen = false; Ui.run(["facet-open", qa.modelData.id]); }
                            }
                        }
                    }
                }

                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.edge }

                NetworkSection {
                    Layout.fillWidth: true
                }

                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.edge }

                // Sound
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        IconButton {
                            implicitWidth: 32
                            implicitHeight: 32
                            icon: Audio.icon
                            icons: ["audio-volume-high"]
                            iconSize: 18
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
                            font.pixelSize: 12
                            Layout.preferredWidth: 36
                            horizontalAlignment: Text.AlignRight
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: Audio.deviceName
                        color: Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }

                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.edge }

                DisplaySection {
                    Layout.fillWidth: true
                }

                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.edge }

                SecuritySection {
                    Layout.fillWidth: true
                }

                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.edge }

                // Power
                GridLayout {
                    Layout.fillWidth: true
                    columns: 3
                    rowSpacing: 8
                    columnSpacing: 8

                    Repeater {
                        model: [
                            { id: "lock",     label: "Lock",            icons: ["system-lock-screen-symbolic", "system-lock-screen"], confirm: false },
                            { id: "sleep",    label: "Sleep",           icons: ["system-suspend-symbolic", "system-suspend"], confirm: false },
                            { id: "logout",   label: "Sign out",        icons: ["system-log-out-symbolic", "system-log-out"], confirm: true },
                            { id: "restart",  label: "Restart",         icons: ["system-reboot-symbolic", "system-reboot"], confirm: true },
                            { id: "windows",  label: "Windows",         icons: ["computer-symbolic", "computer"], confirm: true },
                            { id: "shutdown", label: "Shut down",       icons: ["system-shutdown-symbolic", "system-shutdown"], confirm: true }
                        ]
                        delegate: Rectangle {
                            id: pbtn
                            required property var modelData
                            readonly property bool asking: deck.confirm === modelData.id
                            Layout.fillWidth: true
                            implicitHeight: 62
                            radius: 14
                            color: asking ? Qt.rgba(0.97, 0.44, 0.44, 0.28) : (pm.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Theme.field)
                            border.width: 1
                            border.color: asking ? Qt.rgba(0.97, 0.44, 0.44, 0.6) : Theme.edge

                            Column {
                                anchors.centerIn: parent
                                spacing: 5
                                Icon {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    names: pbtn.modelData.icons
                                    size: 18
                                    tint: Theme.text
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: pbtn.asking ? "Click again" : pbtn.modelData.label
                                    color: Theme.text
                                    font.family: Theme.font
                                    font.pixelSize: 11
                                }
                            }
                            MouseArea {
                                id: pm
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: deck.power(pbtn.modelData.id, pbtn.modelData.confirm)
                            }
                        }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    visible: deck.confirm === "windows"
                    wrapMode: Text.WordWrap
                    text: "Restarts once into Windows. You'll be asked for your password."
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 11
                }

                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.edge }

                // Facet options
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            text: "Classic Plasma desktop"
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 13
                        }
                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: "Turns Facet off for this account. Run facet-session --facet to come back."
                            color: Theme.faint
                            font.family: Theme.font
                            font.pixelSize: 11
                        }
                    }
                    FButton {
                        text: deck.confirm === "classic" ? "Sure?" : "Switch"
                        danger: deck.confirm === "classic"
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
