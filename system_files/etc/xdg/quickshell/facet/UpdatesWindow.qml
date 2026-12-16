import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Facet Updates: your version and what's new, check / download / restart,
// app updates, automatic updates on or off, and going back a version.
PanelWindow {
    id: win

    visible: Ui.updatesOpen
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "facet-updates"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    property bool confirmRollback: false

    onVisibleChanged: {
        confirmRollback = false;
        if (!visible) Updates.whatsNewOpen = false;
        if (visible) {
            Updates.refresh();
            Updates.checkServer();
            if (!Updates.whatsNewOpen && (Updates.notesVersion === "" || Updates.notes === ""))
                Updates.loadNotes(Updates.stagedVersion);
            keys.forceActiveFocus();
        }
    }

    Timer {
        id: rollbackReset
        interval: 5000
        onTriggered: win.confirmRollback = false
    }

    // Invisible catcher (no darkening): click outside to close.
    MouseArea {
        anchors.fill: parent
        onClicked: Ui.updatesOpen = false
    }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Ui.updatesOpen = false
    }

    Glass {
        id: card
        strong: true
        revealed: win.visible
        width: Math.min(win.width - 40, 720)
        height: Math.min(win.height - 60, 700)
        anchors.centerIn: parent
        radius: 26

        MouseArea { anchors.fill: parent }   // keep clicks inside

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 24
            spacing: 18

            // Title
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Icon {
                    names: ["system-software-update-symbolic", "system-software-update"]
                    size: 26
                    facet: "update"
                    tint: Theme.text
                }
                Text {
                    Layout.fillWidth: true
                    text: "Vertex Updates"
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 22
                    font.weight: Font.DemiBold
                }
                IconButton {
                    implicitWidth: 38
                    implicitHeight: 38
                    icons: ["window-close-symbolic", "window-close"]
                    facet: "close"
                    iconSize: 18
                    tint: Theme.text
                    onClicked: Ui.updatesOpen = false
                }
            }

            // Status
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: statusCol.implicitHeight + 36
                radius: 20
                color: Updates.ready ? Qt.rgba(0.2, 0.83, 0.6, 0.12) : Theme.field
                border.width: 1
                border.color: Updates.ready ? Qt.rgba(0.2, 0.83, 0.6, 0.4) : Theme.edge

                ColumnLayout {
                    id: statusCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 18
                    spacing: 12

                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: Updates.ready ? "Vertex OS " + Updates.stagedVersion + " is ready"
                            : Updates.canDownload ? "Vertex OS " + Updates.availableVersion + " is available"
                            : "You're on Vertex OS " + Ui.version
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 19
                        font.weight: Font.DemiBold
                    }
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: Updates.working || Updates.message !== "" ? Updates.message
                            : Updates.busy ? "Downloading the update in the background…"
                            : Updates.ready ? "Restart your PC to install it. Your apps and files won't change."
                            : Updates.canDownload ? "Download it now. It installs the next time you restart your PC."
                            : Updates.autoOn ? "Vertex checks for updates once a day and downloads them for you." : "Automatic updates are off. Press Check for updates to look for one."
                        color: Updates.messageIsError ? Theme.bad : Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 14
                    }
                    // 1.3.3: download progress (a moving bar until the size is known)
                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: (Updates.working && Updates.downloading) || Updates.busy
                        spacing: 6
                        Rectangle {
                            id: track
                            Layout.fillWidth: true
                            implicitHeight: 8
                            radius: 4
                            clip: true
                            color: Qt.rgba(1, 1, 1, 0.10)
                            readonly property bool known: Updates.downloading && Updates.progress >= 0
                            Rectangle {
                                height: parent.height
                                radius: 4
                                width: track.known ? Math.max(8, track.width * Updates.progress) : track.width * 0.28
                                x: track.known ? 0 : sweep.value * (track.width * 1.28) - track.width * 0.28
                                Behavior on width { enabled: track.known; NumberAnimation { duration: Theme.motionNormal } }
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0; color: Theme.accent }
                                    GradientStop { position: 1; color: Theme.accent2 }
                                }
                            }
                            NumberAnimation {
                                id: sweep
                                property real value: 0
                                target: sweep
                                property: "value"
                                from: 0
                                to: 1
                                duration: 1400
                                loops: Animation.Infinite
                                running: track.visible && !track.known
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: track.known ? Math.round(Updates.progress * 100) + "%" + (Updates.progressText !== "" ? "  ·  " + Updates.progressText : "") : "Getting ready…"
                            color: Theme.faint
                            font.family: Theme.font
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        // 1.7.0: what's in the update that's downloaded or available
                        FButton {
                            visible: Updates.ready || Updates.canDownload
                            implicitHeight: 42
                            text: "What's in this update"
                            onClicked: Updates.showWhatsNew()
                        }
                        FButton {
                            visible: Updates.ready
                            primary: true
                            implicitHeight: 42
                            text: "Restart and install"
                            onClicked: Ui.restartForUpdate()
                        }
                        FButton {
                            visible: !Updates.ready && Updates.canDownload
                            primary: true
                            implicitHeight: 42
                            enabled2: !Updates.working && !Updates.busy
                            text: "Download"
                            onClicked: Updates.act("download")
                        }
                        FButton {
                            visible: !Updates.ready
                            implicitHeight: 42
                            enabled2: !Updates.working && !Updates.busy
                            text: "Check for updates"
                            onClicked: { Updates.act("check"); Updates.checkServer(); }
                        }
                        FButton {
                            implicitHeight: 42
                            enabled2: !Updates.working && !Updates.busy
                            text: "Update my apps"
                            onClicked: Updates.act("apps")
                        }
                    }
                }
            }

            // Automatic updates
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: "Install updates automatically"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                    }
                    // 1.2.5 fix: this line must wrap. In 1.2.4 it was too long to fit,
                    // which pushed the whole window wider than its glass (cut-off switch).
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: "Vertex checks once a day and downloads new versions for you. A pop-up tells you when one is ready to install."
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 13
                    }
                }
                FSwitch {
                    checked: Updates.autoOn
                    enabled2: !Updates.working
                    onToggled: checked => Updates.act(checked ? "auto-on" : "auto-off")
                }
            }

            // What's new
            Text {
                text: Updates.whatsNewOpen ? "What's in " + Updates.notesVersion + " (everything since " + Ui.version + ")"
                                           : "What's new" + (Updates.notesVersion !== "" ? " in " + Updates.notesVersion : "")
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 16
                color: Theme.field
                Flickable {
                    id: notesFlick
                    anchors.fill: parent
                    anchors.margins: 16
                    contentHeight: notesText.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    Text {
                        id: notesText
                        width: notesFlick.width
                        wrapMode: Text.WordWrap
                        textFormat: Text.MarkdownText
                        text: Updates.notes !== "" ? Updates.notes : "Loading…"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 14
                    }
                }
            }

            // Go back a version
            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: win.confirmRollback ? "Click again to confirm. Your PC goes back to the previous version when you next restart (you'll need your password)."
                                              : "Problem with this version? Go back to the previous one"
                    color: win.confirmRollback ? Theme.warn : Theme.accent
                    font.family: Theme.font
                    font.pixelSize: 13
                    wrapMode: Text.WordWrap
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!win.confirmRollback) {
                                win.confirmRollback = true;
                                rollbackReset.restart();
                            } else {
                                win.confirmRollback = false;
                                Updates.act("rollback");
                            }
                        }
                    }
                }
            }
        }
    }
}
