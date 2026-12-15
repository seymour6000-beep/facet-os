import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// "Update ready" card, bottom-right above the taskbar. Doesn't cover or darken
// anything else on screen. facet-update decides when it may show (once per
// version, "Later" snoozes, never during a game).
PanelWindow {
    id: pop

    visible: Updates.popup && Ui.splashDone && !Ui.updatesOpen && !Ui.powerOpen
             && (Updates.ready || Updates.canDownload)
    anchors {
        bottom: true
        right: true
    }
    implicitWidth: 420
    implicitHeight: card.height + Theme.gap * 2
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "facet-update-ready"

    readonly property string version: Updates.ready ? Updates.stagedVersion : Updates.availableVersion

    Glass {
        id: card
        strong: true
        revealed: pop.visible
        revealOrigin: Item.BottomRight
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: Theme.gap
        anchors.bottomMargin: Theme.gap
        width: pop.implicitWidth - Theme.gap * 2
        height: body.implicitHeight + 36
        radius: 22

        ColumnLayout {
            id: body
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 18
            spacing: 12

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
                    Icon {
                        anchors.centerIn: parent
                        names: ["system-software-update-symbolic", "system-software-update"]
                        facet: "update"
                        size: 22
                        tint: "white"
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        text: "Vertex OS " + pop.version + (Updates.ready ? " is ready" : " is available")
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        text: Updates.ready ? "Restart your PC to install it." : "Download it now, or press Later for a reminder."
                        wrapMode: Text.WordWrap
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 13
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                FButton {
                    Layout.fillWidth: true
                    primary: true
                    text: Updates.ready ? "Restart now" : "Download"
                    onClicked: {
                        if (Updates.ready) Ui.restartForUpdate();
                        else { Updates.act("download"); Ui.openUpdates(); }
                    }
                }
                FButton {
                    Layout.fillWidth: true
                    text: "What's new"
                    onClicked: { Updates.loadNotes(pop.version); Ui.openUpdates(); }
                }
                FButton {
                    Layout.fillWidth: true
                    text: "Later"
                    onClicked: Updates.later()
                }
            }
        }
    }
}
