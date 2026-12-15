import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Phone link (1.4.0): your phone, as a phone on the desktop. One per paired
// phone; drag it by its frame. Shows battery, quick actions and its latest
// notifications. Opened from the phone's chip on the taskbar.
PanelWindow {
    id: win

    required property var modelData
    readonly property var ph: modelData
    property int offsetX: 40
    property int offsetY: 60

    visible: Phone.isShown(ph.id)
    anchors {
        top: true
        right: true
    }
    margins.top: offsetY
    margins.right: offsetX
    implicitWidth: 372
    implicitHeight: 772
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "facet-phone"

    SystemClock {
        id: sysclock
        precision: SystemClock.Minutes
    }

    // the phone body
    Rectangle {
        id: body
        anchors.fill: parent
        anchors.margins: 6
        radius: 52
        color: "#05070d"
        border.width: 8
        border.color: "#1c2233"
        scale: Phone.isShown(win.ph.id) ? 1 : 0.94
        Behavior on scale { NumberAnimation { duration: Theme.motionNormal; easing.type: Easing.OutBack } }

        // drag the phone around by its frame
        MouseArea {
            anchors.fill: parent
            property real px: 0
            property real py: 0
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            onPressed: mouse => { px = mouse.x; py = mouse.y; }
            onPositionChanged: mouse => {
                if (!pressed) return;
                win.offsetX = Math.max(0, win.offsetX - (mouse.x - px));
                win.offsetY = Math.max(0, win.offsetY + (mouse.y - py));
            }
        }

        // the screen
        Rectangle {
            id: screen
            anchors.fill: parent
            anchors.margins: 12
            radius: 42
            clip: true
            gradient: Gradient {
                GradientStop { position: 0; color: "#141c38" }
                GradientStop { position: 1; color: "#0a0d17" }
            }

            // camera notch
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 12
                width: 92
                height: 26
                radius: 13
                color: "#000000"
            }

            // status bar
            Item {
                x: 26
                y: 16
                width: parent.width - 52
                height: 20
                Text {
                    text: Qt.formatDateTime(sysclock.date, "h:mm")
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                }
                Text {
                    anchors.right: parent.right
                    text: win.ph.battery >= 0 ? (win.ph.charging ? "⚡ " : "") + win.ph.battery + "%" : ""
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 13
                }
            }

            ColumnLayout {
                x: 20
                y: 58
                width: parent.width - 40
                height: parent.height - 78
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            text: win.ph.name
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 24
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        Text {
                            text: win.ph.reachable ? "Connected to this PC" : "Not nearby"
                            color: win.ph.reachable ? Theme.good : Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                    }
                    IconButton {
                        facet: "close"
                        onClicked: Phone.toggle(win.ph.id)
                    }
                }

                // quick actions
                GridLayout {
                    Layout.fillWidth: true
                    columns: 3
                    columnSpacing: 8
                    rowSpacing: 8
                    Repeater {
                        model: [
                            { label: "Send file", args: ["send-pick"], facet: "files" },
                            { label: "Ring", args: ["ring"], facet: "sound" },
                            { label: "Clipboard", args: ["clipboard"], facet: "screenshot" },
                            { label: "Texts", args: ["texts"], facet: "more" },
                            { label: "Phone files", args: ["browse"], facet: "folder" },
                            { label: "Photos", args: ["browse"], facet: "photo" }
                        ]
                        Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: 74
                            radius: 18
                            opacity: win.ph.reachable ? 1 : 0.4
                            color: tileMouse.pressed ? Theme.pressed : (tileMouse.containsMouse ? Theme.hover : Qt.rgba(1, 1, 1, 0.06))
                            border.width: 1
                            border.color: Theme.edge
                            Column {
                                anchors.centerIn: parent
                                spacing: 6
                                Icon { facet: modelData.facet; size: 22; anchors.horizontalCenter: parent.horizontalCenter }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: modelData.label
                                    color: Theme.text
                                    font.family: Theme.font
                                    font.pixelSize: 11
                                }
                            }
                            MouseArea {
                                id: tileMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: win.ph.reachable
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Phone.act([modelData.args[0], win.ph.id])
                            }
                        }
                    }
                }

                Text {
                    text: "Notifications"
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 12
                    topPadding: 6
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 8
                    model: win.ph.notifications || []
                    delegate: Rectangle {
                        required property var modelData
                        width: ListView.view ? ListView.view.width : 0
                        height: noteCol.implicitHeight + 22
                        radius: 16
                        color: Qt.rgba(1, 1, 1, 0.06)
                        border.width: 1
                        border.color: Theme.edge
                        Column {
                            id: noteCol
                            x: 12
                            y: 11
                            width: parent.width - 24
                            spacing: 3
                            Text {
                                text: modelData.app
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 11
                            }
                            Text {
                                width: parent.width
                                text: modelData.text
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 13
                                wrapMode: Text.Wrap
                                maximumLineCount: 3
                                elide: Text.ElideRight
                            }
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: parent.count === 0
                        width: parent.width - 20
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        text: String(win.ph.name).toLowerCase().indexOf("iphone") >= 0
                              ? "iPhones don't share notifications with PCs."
                              : "No notifications"
                        color: Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 12
                    }
                }

                // home indicator
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    width: 120
                    height: 5
                    radius: 3
                    color: Qt.rgba(1, 1, 1, 0.5)
                }
            }
        }
    }
}
