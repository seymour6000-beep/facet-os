import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// "Update ready" card, top-right (1.7.0: moved up there with the rest of the
// pop-ins, new look). Doesn't cover or darken anything else on screen. facet-update decides when it may show (once per
// version, "Later" snoozes, never during a game).
PanelWindow {
    id: pop

    readonly property bool normal: Updates.popup && (Updates.ready || Updates.canDownload)
    readonly property bool alloy: !normal && Updates.offerPopup && Updates.offered && !Updates.ready     // 6.4.0
    visible: (normal || alloy) && !Ui.updatesOpen && !Ui.powerOpen
    anchors {
        top: true
        right: true
    }
    // sit below the "Report it?" / "Needs Windows" cards when one of those is up
    margins.top: (Ui.reportAskPath !== "" || Ui.anticheatKey !== "") ? 190 : 0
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
        revealOrigin: Item.TopRight
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.rightMargin: Theme.gap
        anchors.topMargin: Theme.gap
        width: pop.implicitWidth - Theme.gap * 2
        height: body.implicitHeight + 36
        radius: 22
        clip: true

        // 1.7.0 look: a blue-to-violet edge down the left, and a close button
        Rectangle {
            // 4.0: from the cut corner down, not poking out past it
            readonly property var cuts: Theme.cutsFor(Theme.cornerStyle, card.cutSize)
            y: cuts[0]
            width: 4
            height: parent.height - cuts[0] - cuts[3]
            gradient: Gradient {
                GradientStop { position: 0; color: Theme.accent }
                GradientStop { position: 1; color: Theme.accent2 }
            }
        }
        IconButton {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 10
            implicitWidth: 28
            implicitHeight: 28
            facet: "close"
            iconSize: 14
            onClicked: pop.alloy ? Updates.offerLater() : Updates.later()
        }

        ColumnLayout {
            id: body
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 18
            anchors.leftMargin: 22
            anchors.rightMargin: 44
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
                        text: pop.alloy ? "Upgrade to Alloy " + Updates.offerVersion : (Updates.ready ? Updates.readyName : "Vertex OS") + " " + pop.version + (Updates.ready ? " is ready" : " is available")
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        text: pop.alloy ? "The system after Vertex. Your files, apps and settings come along." : Updates.ready ? "Restart your PC to install it." : "Download it now, or press Later for a reminder."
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
                    text: pop.alloy ? "Upgrade" : Updates.ready ? "Restart now" : "Download"
                    onClicked: {
                        if (pop.alloy) { Updates.offerPopup = false; Updates.act("alloy"); Ui.openUpdates(); return; }
                        if (Updates.ready) Ui.restartForUpdate();
                        else { Updates.act("download"); Ui.openUpdates(); }
                    }
                }
                FButton {
                    Layout.fillWidth: true
                    text: "What's new"
                    onClicked: { Ui.openUpdates(); if (pop.alloy) Updates.showAlloy(); else Updates.showWhatsNew(); }
                }
                FButton {
                    Layout.fillWidth: true
                    text: "Later"
                    onClicked: pop.alloy ? Updates.offerLater() : Updates.later()
                }
            }
        }
    }
}
