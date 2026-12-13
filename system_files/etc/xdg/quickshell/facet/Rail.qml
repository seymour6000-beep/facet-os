import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Floating glass rail on the left: launcher, pinned apps (with running dots),
// and overview.
PanelWindow {
    id: rail

    anchors {
        top: true
        bottom: true
        left: true
    }
    implicitWidth: btn + 16 + Theme.gap
    exclusiveZone: implicitWidth
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "facet-rail"

    mask: Region { item: panel }

    // Buttons shrink on short screens (small laptops, rotated monitors) so the rail always fits.
    readonly property int btn: Math.max(30, Math.min(44, Math.floor((height - 2 * Theme.gap - 40) / 9.5)))

    Glass {
        id: panel
        x: Theme.gap
        width: rail.btn + 16
        height: column.implicitHeight + 20
        anchors.verticalCenter: parent.verticalCenter

        ColumnLayout {
            id: column
            anchors.centerIn: parent
            spacing: 6

            IconButton {
                implicitWidth: rail.btn
                implicitHeight: rail.btn
                active: Ui.launcherOpen
                onClicked: Ui.toggleLauncher()
                FacetLogo {
                    anchors.centerIn: parent
                    width: Math.round(rail.btn * 0.6)
                    height: Math.round(rail.btn * 0.6)
                }
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 26
                implicitHeight: 1
                color: Theme.edge
            }

            Repeater {
                model: Apps.pins
                delegate: IconButton {
                    required property var modelData
                    implicitWidth: rail.btn
                    implicitHeight: rail.btn
                    icons: modelData.icons
                    iconSize: Math.round(rail.btn * 0.64)
                    letter: modelData.name.charAt(0)
                    dot: Apps.running[modelData.id] === true
                    onClicked: Apps.open(modelData.id)
                }
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 26
                implicitHeight: 1
                color: Theme.edge
            }

            IconButton {
                implicitWidth: rail.btn
                implicitHeight: rail.btn
                icons: ["view-grid-symbolic", "view-app-grid-symbolic", "window-duplicate"]
                iconSize: Math.round(rail.btn * 0.45)
                tint: Theme.text
                onClicked: Ui.run(["facet-open", "overview"])
            }
        }
    }
}
