import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// "Needs Windows" card (1.4.0, top-right): facet-anticheat asks through
// `qs -p /usr/share/vertex/quickshell/facet/shell.qml ipc call anticheat ask KEY NAME` when a game whose anti-cheat only
// works on Windows starts. Never covers the screen.
PanelWindow {
    id: ask

    visible: Ui.anticheatKey !== "" && Ui.splashDone
    anchors {
        top: true
        right: true
    }
    implicitWidth: 460
    implicitHeight: card.height + Theme.gap * 2
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "facet-anticheat"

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
        Rectangle {   // 1.7.0: same coloured edge as the other pop-ins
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
                Icon {
                    facet: "windows"
                    size: 28
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        text: Ui.anticheatName + " needs Windows"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "Its anti-cheat only works on Windows, so online play won't start here."
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 13
                        wrapMode: Text.Wrap
                    }
                }
            }
            FButton {
                Layout.fillWidth: true
                primary: true
                text: "Restart into Windows"
                onClicked: {
                    Ui.anticheatKey = "";
                    Ui.run(["facet-reboot-windows"]);
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                FButton {
                    Layout.fillWidth: true
                    text: "Try anyway"
                    onClicked: Ui.anticheatKey = ""
                }
                FButton {
                    Layout.fillWidth: true
                    text: "Don't ask for this game"
                    onClicked: {
                        Ui.run(["facet-anticheat", "ignore", Ui.anticheatKey]);
                        Ui.anticheatKey = "";
                    }
                }
            }

        }
    }
}
