import QtQuick
import QtQuick.Layouts

// 6.2: what a mouse button or a key should do.
ColumnLayout {
    id: gp
    property bool mouse: false
    property bool catching: false
    signal picked(var act)                   // null: its normal job
    spacing: 8
    onVisibleChanged: catching = false
    readonly property var list: [{ name: "Normal", act: null }, { name: "Press keys…", keys: true }]
        .concat(mouse ? [{ name: "Next DPI step", act: { do: "dpi" } }, { name: "Slow down while held", act: { do: "aim" } }] : [])
        .concat([164, 163, 165, 113, 115, 114].map((k, i) => ({ name: ["Play or pause", "Next song", "Previous song", "Mute", "Volume up", "Volume down"][i], act: { do: "keys", keys: [k] } })))
        .concat([274, 276, 275].map((k, i) => ({ name: ["Wheel click", "Forward", "Back"][i], act: { do: "click", click: k } })))
        .concat(Gear.st ? Gear.st.macros.map(m => ({ name: "Macro: " + m.name, act: { do: "macro", macro: m.id } })) : [])
        .concat([{ name: "Nothing", act: { do: "none" } }])
    KeyCatch { visible: gp.catching; prompt: "Press a key, or a few together like Ctrl and C"; onCaught: codes => { gp.catching = false; gp.picked({ do: "keys", keys: codes }); } onCanceled: gp.catching = false }
    Flow {
        Layout.fillWidth: true
        visible: !gp.catching
        spacing: 8
        Repeater {
            model: gp.list
            delegate: GearChip { required property var modelData; text: modelData.name; onClicked: { if (modelData.keys === true) gp.catching = true; else gp.picked(modelData.act); } }
        }
    }
}
