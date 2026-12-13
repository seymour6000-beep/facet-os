import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.SystemTray

// Floating glass bar across the top: launcher + overview on the left,
// clock in the middle, tray and status on the right.
PanelWindow {
    id: bar

    anchors {
        top: true
        left: true
        right: true
    }
    implicitHeight: Theme.barHeight + Theme.gap
    exclusiveZone: implicitHeight
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "facet-bar"

    mask: Region { item: panel }

    // Narrow screens (portrait monitors, small laptops at high scale) drop text labels.
    readonly property bool roomy: width > 1000

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Glass {
        id: panel
        anchors.fill: parent
        anchors.topMargin: Theme.gap
        anchors.leftMargin: Theme.gap
        anchors.rightMargin: Theme.gap
        radius: 14

        // Left
        RowLayout {
            anchors.left: parent.left
            anchors.leftMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            IconButton {
                implicitWidth: 34
                implicitHeight: 30
                active: Ui.launcherOpen
                onClicked: Ui.toggleLauncher()
                FacetLogo {
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                }
            }

            IconButton {
                implicitWidth: bar.roomy ? 92 : 34
                implicitHeight: 30
                onClicked: Ui.run(["facet-open", "overview"])
                Row {
                    anchors.centerIn: parent
                    spacing: 6
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        names: ["view-grid-symbolic", "view-app-grid-symbolic", "window-duplicate"]
                        size: 15
                        tint: Theme.text
                    }
                    Text {
                        visible: bar.roomy
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Overview"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 13
                    }
                }
            }
        }

        // Centre: clock
        MouseArea {
            anchors.centerIn: parent
            width: clockRow.implicitWidth + 24
            height: parent.height
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Ui.toggleDeck()
            Row {
                id: clockRow
                anchors.centerIn: parent
                spacing: 10
                Text {
                    text: Qt.formatDateTime(clock.date, "h:mm AP")
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                }
                Text {
                    visible: bar.width > 760
                    text: Qt.formatDateTime(clock.date, "ddd, MMM d")
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 13
                }
            }
        }

        // Right
        RowLayout {
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Repeater {
                model: SystemTray.items
                delegate: IconButton {
                    required property var modelData
                    implicitWidth: 30
                    implicitHeight: 30
                    onClicked: {
                        if (modelData.onlyMenu && modelData.hasMenu) {
                            var p = mapToItem(null, 0, height);
                            modelData.display(bar, p.x, p.y + 4);
                        } else {
                            modelData.activate();
                        }
                    }
                    onRightClicked: {
                        if (modelData.hasMenu) {
                            var p = mapToItem(null, 0, height);
                            modelData.display(bar, p.x, p.y + 4);
                        } else {
                            modelData.secondaryActivate();
                        }
                    }
                    Image {
                        anchors.centerIn: parent
                        width: 18
                        height: 18
                        sourceSize: Qt.size(36, 36)
                        source: modelData.icon
                        smooth: true
                    }
                }
            }

            Rectangle {
                visible: SystemTray.items.values.length > 0
                implicitWidth: 1
                implicitHeight: 18
                color: Theme.edge
                Layout.leftMargin: 4
                Layout.rightMargin: 4
            }

            // Status cluster: one button opens the control deck.
            IconButton {
                implicitWidth: statusRow.implicitWidth + 18
                implicitHeight: 30
                active: Ui.deckOpen
                onClicked: Ui.toggleDeck()
                onWheeled: delta => Audio.nudge(delta > 0 ? 0.05 : -0.05)
                Row {
                    id: statusRow
                    anchors.centerIn: parent
                    spacing: 10
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: Net.icon
                        names: ["network-wireless", "network-wired"]
                        size: 16
                        tint: Net.online || Net.wired || Net.activeSsid !== "" ? Theme.text : Theme.warn
                    }
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: Audio.icon
                            names: ["audio-volume-high"]
                            size: 16
                            tint: Theme.text
                        }
                        Text {
                            visible: bar.roomy
                            anchors.verticalCenter: parent.verticalCenter
                            text: Audio.ready ? Math.round(Audio.volume * 100) + "%" : ""
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                    }
                    Row {
                        visible: Battery.present
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: Battery.icon
                            names: ["battery"]
                            size: 16
                            tint: Battery.percent <= 15 && !Battery.charging ? Theme.bad : Theme.text
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Battery.percent + "%"
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                    }
                    Icon {
                        // Only shown when something needs attention (firewall off, threat found…)
                        visible: Security.status !== null && !Security.protectedOk
                        anchors.verticalCenter: parent.verticalCenter
                        names: ["security-medium-symbolic", "security-medium"]
                        size: 16
                        tint: Theme.warn
                    }
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        names: ["system-shutdown-symbolic", "system-shutdown"]
                        size: 15
                        tint: Theme.text
                    }
                }
            }
        }
    }
}
