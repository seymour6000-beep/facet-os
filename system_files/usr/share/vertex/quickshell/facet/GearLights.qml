import QtQuick
import QtQuick.Layouts

// 6.2: the lights of the Corsair mouse, the keyboard, or both together.
ColumnLayout {
    id: gl
    property string who: "both"              // "mouse", "keyboard" or "both"
    readonly property var l: Gear.st ? Gear.st.lights[who === "keyboard" ? "keyboard" : "mouse"] : ({ on: true, color: "accent", effect: "still", speed: 5, brightness: 80 })
    readonly property var effects: Gear.effects.filter(e => !e.keyboard || who !== "mouse")
    readonly property var effect: effects.filter(e => e.id === l.effect)[0] || ({ colour: true })
    readonly property var colours: ["#ff0000", "#ff5a00", "#ffb400", "#fff000", "#70ff00", "#00ff3c", "#00ffb0", "#00c8ff", "#0040ff", "#5a00ff", "#b400ff", "#ff00a0", "#ffffff"]
    readonly property bool other: l.color !== "accent" && colours.indexOf(l.color) < 0
    spacing: 10
    function put(q) { Gear.send(who === "both" ? { lights: q } : { who: who, lights: q }); }

    SettingRow { title: gl.who === "both" ? "Lights" : gl.who === "mouse" ? "Mouse lights" : "Keyboard lights"; switchable: true; checked: gl.l.on; onToggled: on => gl.put({ on: on }) }

    Rectangle {
        Layout.fillWidth: true
        visible: gl.l.on
        implicitHeight: box.implicitHeight + 32
        radius: Theme.halo ? 0 : Theme.cornerR(16, 4)
        color: Theme.halo ? "transparent" : Theme.field
        border.width: Theme.halo ? 0 : 1
        border.color: Theme.edge
        Rectangle { visible: Theme.halo; anchors.bottom: parent.bottom; width: parent.width; height: 2; color: Theme.rule }
        ColumnLayout {
            id: box
            x: 18
            y: 16
            width: parent.width - 36
            spacing: 12
            Text { text: "Effect"; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
            Flow {
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: gl.effects
                    delegate: GearChip { required property var modelData; text: modelData.name; on: gl.l.effect === modelData.id; onClicked: gl.put({ effect: modelData.id }) }
                }
            }
            Text { visible: gl.effect.colour; text: "Colour"; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
            Flow {
                Layout.fillWidth: true
                visible: gl.effect.colour
                spacing: 8
                GearChip { text: "Match my accent"; dot: Theme.accent; on: gl.l.color === "accent"; onClicked: gl.put({ color: "accent" }) }
                Repeater {
                    model: gl.colours
                    delegate: Rectangle {
                        id: sw
                        required property string modelData
                        readonly property bool on: gl.l.color === modelData
                        width: 36
                        height: 36
                        radius: Theme.cornerR(10, 2)
                        color: modelData
                        border.width: on ? 3 : 1
                        border.color: on ? Theme.text : Theme.edge
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: gl.put({ color: sw.modelData }) }
                    }
                }
                FField {
                    width: 120
                    placeholder: gl.other ? gl.l.color : "#ff8800"
                    onAccepted: { var t = text.trim().toLowerCase(); if (t.charAt(0) !== "#") t = "#" + t; if (/^#[0-9a-f]{6}$/.test(t)) { gl.put({ color: t }); text = ""; } }
                }
            }
        }
    }
    SliderRow {
        visible: gl.l.on
        title: "Brightness"
        value: (gl.l.brightness - 5) / 95
        reading: Math.round((5 + live * 95) / 5) * 5 + "%"
        onPicked: v => gl.put({ brightness: Math.round((5 + v * 95) / 5) * 5 })
    }
    SliderRow {
        visible: gl.l.on && gl.l.effect !== "still"
        title: "Speed"
        value: (gl.l.speed - 1) / 9
        reading: String(Math.round(1 + live * 9))
        onPicked: v => gl.put({ speed: Math.round(1 + v * 9) })
    }
}
