import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// 1.7.1: an update asked to be installed with a restart. Top-right card with a
// one-minute countdown; "Not now" waits an hour. /usr/libexec/facet/auto-restart
// only asks when no game is running.
PanelWindow {
    id: ask

    property int secondsLeft: 60

    visible: Ui.restartAskVersion !== "" && Ui.splashDone
    anchors {
        top: true
        right: true
    }
    implicitWidth: 460
    implicitHeight: card.height + Theme.gap * 2
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-restart"

    onVisibleChanged: if (visible) secondsLeft = 60

    Timer {
        interval: 1000
        repeat: true
        running: ask.visible
        onTriggered: {
            ask.secondsLeft -= 1;
            if (ask.secondsLeft <= 0) {
                Ui.restartAskVersion = "";
                Ui.run(["facet-power", "restart"]);
            }
        }
    }

    Glass {
        id: card
        strong: true
        revealed: ask.visible
        revealOrigin: Item.TopRight
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.rightMargin: Theme.gap
        anchors.topMargin: Theme.gap
        width: ask.implicitWidth - Theme.gap * 2
        height: body.implicitHeight + 36
        radius: 22
        clip: true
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
        // the minute running out, along the bottom edge
        Rectangle {
            anchors.bottom: parent.bottom
            readonly property var cuts: Theme.cutsFor(Theme.cornerStyle, card.cutSize)
            x: Math.max(4, cuts[3])
            height: 3
            width: (parent.width - x - cuts[2]) * ask.secondsLeft / 60
            color: Theme.accent
            Behavior on width { NumberAnimation { duration: 1000 } }
        }

        ColumnLayout {
            id: body
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 18
            anchors.leftMargin: 22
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
                    Text {
                        anchors.centerIn: parent
                        text: ask.secondsLeft
                        color: "white"
                        font.family: Theme.font
                        font.pixelSize: 16
                        font.weight: Font.Bold
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        text: "Restarting to install Vertex OS " + Ui.restartAskVersion
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        wrapMode: Text.WordWrap
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "This update asked for a restart. Save your work. Your apps and files stay as they are."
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
                    text: "Restart now"
                    onClicked: { Ui.restartAskVersion = ""; Ui.run(["facet-power", "restart"]); }
                }
                FButton {
                    Layout.fillWidth: true
                    text: "Not now (1 hour)"
                    onClicked: {
                        Ui.run(["facet-update", "restart-later", Ui.restartAskVersion]);
                        Ui.restartAskVersion = "";
                    }
                }
            }
        }
    }
}
