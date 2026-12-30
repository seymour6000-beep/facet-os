import QtQuick
import QtQuick.Layouts

// 3.0: Settings > Live desktop: the plates down the side of the desktop (Live.qml).
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    SettingRow { title: "Live desktop"; detail: "Plates on the desktop with what's going on. They stop while a window fills the screen."; switchable: true; checked: Live.on; onToggled: on => Live.set("on", on) }
    SettingRow { visible: Live.on; title: "Where"; choices: [["left", "Left"], ["right", "Right"]]; current: Live.side; onPicked: v => Live.set("side", v) }
    SectionHeading { visible: Live.on; text: "Plates" }
    Repeater {
        model: Live.on ? Live.plates.map(p => Live.all.filter(a => a.id === p)[0]).concat(Live.all.filter(a => !Live.has(a.id))) : []
        SettingRow { required property var modelData; title: modelData.name; detail: modelData.detail; switchable: true; checked: Live.has(modelData.id); onToggled: on => Live.show(modelData.id, on) }
    }
    SectionNote { visible: Live.on; text: "Drag a plate up or down on the desktop to move it, or right-click it." }
}
