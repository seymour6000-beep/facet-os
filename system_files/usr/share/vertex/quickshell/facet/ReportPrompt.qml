import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Small "Facet hit a problem — report it?" card (top-right). facet-report asks
// through `qs -p /usr/share/vertex/quickshell/facet/shell.qml ipc call report ask FILE TITLE`. Never covers the screen.
PanelWindow {
    id: ask

    visible: Ui.reportAskPath !== "" && Ui.splashDone && !Ui.reportShown
    anchors {
        top: true
        right: true
    }
    implicitWidth: 420
    implicitHeight: card.height + Theme.gap * 2
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "facet-report-ask"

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
                GradientStop { position: 0; color: Theme.warn }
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
                    facet: "bug"
                    names: ["dialog-warning-symbolic", "dialog-warning"]
                    size: 28
                    tint: Theme.warn
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        text: "Vertex hit a problem — report it?"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        text: Ui.reportAskTitle
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                FButton {
                    Layout.fillWidth: true
                    primary: true
                    text: "Review and report"
                    onClicked: {
                        Ui.reportPath = Ui.reportAskPath;
                        Ui.reportAskPath = "";
                        Ui.reportShown = true;
                    }
                }
                FButton {
                    Layout.fillWidth: true
                    text: "Not now"
                    onClicked: Ui.reportAskPath = ""
                }
            }
        }
    }
}
