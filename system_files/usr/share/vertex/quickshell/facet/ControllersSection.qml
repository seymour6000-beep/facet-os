import QtQuick
import QtQuick.Layouts
import Quickshell.Io

// 5.2: Settings > Controllers. Every controller, wheel and joystick that's connected,
// lighting up as you press and move things, so you can see that it works. Until 5.1
// this was KDE's page. controllers.py only runs while the page is open.
ColumnLayout {
    id: sec
    spacing: 14
    property bool shown: false
    property var pads: []
    property bool looked: false
    onShownChanged: if (!shown) { pads = []; looked = false; }

    Process {
        id: watcher
        running: sec.shown
        command: ["/usr/libexec/facet/controllers.py"]
        stdinEnabled: true
        stdout: SplitParser { onRead: line => { try { sec.pads = JSON.parse(line); sec.looked = true; } catch (e) {} } }
    }

    SectionNote {
        text: sec.pads.length === 0 ? (sec.looked ? "No controllers connected. Plug one in, or add it under Bluetooth, and it shows up here." : "Looking for controllers…")
            : "Press buttons and move the sticks: they light up here."
    }
    // (by number, not by device: the drawing must stay put while its state changes 25 times a second)
    Repeater {
        model: sec.pads.length
        delegate: Rectangle {
            id: card
            required property int index
            readonly property var pad: sec.pads[index] || { id: "", name: "", kind: "pad", down: [], axes: ({}), battery: -1, rumble: false }
            Layout.fillWidth: true
            implicitHeight: inner.implicitHeight + 36
            radius: Theme.halo ? 0 : Theme.cornerR(16, 4)
            color: Theme.halo ? "transparent" : Theme.field
            border.width: Theme.halo ? 0 : 1
            border.color: Theme.edge
            Rectangle { visible: Theme.halo; anchors.bottom: parent.bottom; width: parent.width; height: 2; color: Theme.rule }
            ColumnLayout {
                id: inner
                x: 18
                y: 18
                width: parent.width - 36
                spacing: 14
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Icon { facet: "controller"; size: 22; tint: Theme.accentLight }
                    Text { Layout.fillWidth: true; text: card.pad.name; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold; elide: Text.ElideRight }
                    Text { visible: card.pad.battery >= 0; text: card.pad.battery + "% battery"; color: card.pad.battery <= 15 ? Theme.warn : Theme.dim; font.family: Theme.font; font.pixelSize: 15 }
                    FButton { visible: card.pad.rumble; text: "Shake it"; onClicked: watcher.write("rumble " + card.pad.id + "\n") }
                }
                PadView { visible: card.pad.kind === "pad"; Layout.alignment: Qt.AlignHCenter; down: card.pad.down; axes: card.pad.axes }
                // a wheel or joystick: a bar for everything that moves, a light for every button
                ColumnLayout {
                    visible: card.pad.kind !== "pad"
                    Layout.fillWidth: true
                    spacing: 9
                    Repeater {
                        model: Object.keys(card.pad.axes).length
                        delegate: RowLayout {
                            id: ax
                            required property int index
                            readonly property string name: Object.keys(card.pad.axes)[index] || ""
                            readonly property real v: card.pad.axes[name] || 0
                            readonly property bool pedal: ["Accelerator", "Brake", "Clutch"].indexOf(name) >= 0
                            Layout.fillWidth: true
                            spacing: 12
                            Text { Layout.preferredWidth: 130; text: ax.name; color: Theme.dim; font.family: Theme.font; font.pixelSize: 15 }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 8
                                radius: 4
                                color: Theme.over(0.08)
                                Rectangle {
                                    height: parent.height
                                    radius: 4
                                    x: ax.pedal ? 0 : parent.width / 2 + Math.min(0, ax.v) * parent.width / 2
                                    width: ax.pedal ? ax.v * parent.width : Math.max(2, Math.abs(ax.v) * parent.width / 2)
                                    gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Theme.accent } GradientStop { position: 1; color: Theme.accent2 } }
                                }
                            }
                        }
                    }
                    Flow {
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        spacing: 6
                        Repeater {
                            model: 24
                            delegate: Rectangle {
                                required property int index
                                readonly property bool on: card.pad.down.indexOf(String(index + 1)) >= 0
                                width: 30; height: 30; radius: 15
                                color: on ? Theme.accent : Theme.over(0.06)
                                border.width: 1
                                border.color: on ? Theme.accentLight : Theme.edge
                                Text { anchors.centerIn: parent; text: parent.index + 1; color: parent.on ? "#ffffff" : Theme.faint; font.family: Theme.font; font.pixelSize: 12 }
                            }
                        }
                    }
                }
            }
        }
    }
}
