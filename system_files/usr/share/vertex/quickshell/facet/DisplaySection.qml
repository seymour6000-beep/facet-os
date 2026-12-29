import QtQuick
import QtQuick.Layouts
import Quickshell

// Control-deck card: each monitor's resolution, refresh rate and size (scale).
ColumnLayout {
    id: sec
    spacing: 8

    Component.onCompleted: Display.refresh()

    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        Icon {
            facet: "display"
            names: ["video-display-symbolic", "video-display"]
            size: 20
            tint: Theme.text
        }
        Text {
            Layout.fillWidth: true
            text: Display.outputs.length > 1 ? "Displays" : "Display"
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 16
            font.weight: Font.DemiBold
        }
        FButton {
            text: "Auto"
            enabled2: !Display.busy
            onClicked: Display.auto()
        }
    }

    Repeater {
        model: Display.outputs
        delegate: ColumnLayout {
            id: mon
            required property var modelData
            Layout.fillWidth: true
            spacing: 6

            Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: mon.modelData.name + (mon.modelData.current
                      ? "  ·  " + mon.modelData.current.w + "×" + mon.modelData.current.h
                        + "  ·  " + Math.round(mon.modelData.current.hz) + " Hz" : "")
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 14
            }

            // HDR (only on screens that report it)
            RowLayout {
                Layout.fillWidth: true
                visible: mon.modelData.hdrCapable === true
                spacing: 10
                Text {
                    Layout.fillWidth: true
                    text: "HDR"
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 15
                }
                FSwitch {
                    checked: mon.modelData.hdr === true
                    enabled2: !Display.busy
                    onToggled: checked => Display.setHdr(mon.modelData.name, checked)
                }
            }

            // Size (scale)
            Flow {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: [1.0, 1.25, 1.5, 1.75, 2.0]
                    delegate: Rectangle {
                        id: chip
                        required property var modelData
                        readonly property bool on: Math.abs(mon.modelData.scale - modelData) < 0.01
                        readonly property bool rec: Math.abs(mon.modelData.recommendedScale - modelData) < 0.01
                        width: chipText.implicitWidth + 18
                        height: 28
                        radius: Theme.cornerR(9, 3)
                        color: on ? Theme.accent : (chipMouse.containsMouse ? Theme.over(0.12) : Theme.field)
                        border.width: rec && !on ? 1 : 0
                        border.color: Theme.accent
                        Text {
                            id: chipText
                            anchors.centerIn: parent
                            text: Math.round(chip.modelData * 100) + "%" + (chip.rec ? " ★" : "")
                            color: Theme.light && !chip.on ? Theme.text : "white"
                            font.family: Theme.font
                            font.pixelSize: 14
                        }
                        MouseArea {
                            id: chipMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            enabled: !Display.busy
                            onClicked: Display.setScale(mon.modelData.name, chip.modelData)
                        }
                    }
                }
            }

            // Refresh rates at the current resolution
            Flow {
                Layout.fillWidth: true
                spacing: 6
                visible: !!mon.modelData.rates && mon.modelData.rates.length > 1
                Repeater {
                    model: mon.modelData.rates ? mon.modelData.rates.slice(0, 12) : []
                    delegate: Rectangle {
                        id: rate
                        required property var modelData
                        readonly property bool on: !!mon.modelData.current && Math.abs(mon.modelData.current.hz - modelData) < 0.05
                        width: rateText.implicitWidth + 18
                        height: 28
                        radius: Theme.cornerR(9, 3)
                        color: on ? Theme.accent2 : (rateMouse.containsMouse ? Theme.over(0.12) : Theme.field)
                        Text {
                            id: rateText
                            anchors.centerIn: parent
                            text: Math.round(rate.modelData) + " Hz"
                            color: Theme.light && !rate.on ? Theme.text : "white"
                            font.family: Theme.font
                            font.pixelSize: 14
                        }
                        MouseArea {
                            id: rateMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            enabled: !Display.busy && !rate.on
                            onClicked: Display.setMode(mon.modelData.name, mon.modelData.ratesModes[String(rate.modelData)])
                        }
                    }
                }
            }
        }
    }

    Text {
        Layout.fillWidth: true
        wrapMode: Text.WordWrap
        text: Display.message !== "" ? Display.message : "★ = sharpest size for this screen. Faster refresh rates ask you to confirm."
        color: Theme.faint
        font.family: Theme.font
        font.pixelSize: 12
    }

    Text {
        visible: !Ui.settingsOpen || Quickshell.env("VERTEX_COMPOSITOR") !== "niri"     // (it's this page)
        text: "Display settings…"
        color: Theme.accent
        font.family: Theme.font
        font.pixelSize: 14
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: { Ui.run(["facet-open", "display-settings"]); Ui.deckOpen = false; }
        }
    }
}
