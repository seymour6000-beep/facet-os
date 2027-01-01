import QtQuick
import QtQuick.Layouts
import Quickshell

// 3.5.0: Settings > Notifications. Turn notifications off for one app. Apps
// show up here after they've sent at least one.
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    onShownChanged: if (shown) q.load(["notify"])
    readonly property var apps: q.result ? q.result.apps : []

    SysQuery { id: q }

    SectionNote {
        visible: sec.apps.length === 0
        text: "Apps show up here after they send a notification."
    }
    Repeater {
        model: sec.apps
        delegate: SettingRow {
            required property var modelData
            Layout.fillWidth: true
            title: modelData.name
            detail: modelData.on ? "Shows notifications" : "Off: no pop-ups, and not kept in the list"
            switchable: true
            checked: modelData.on
            onToggled: on => q.act(["notify", modelData.name, on ? "on" : "off"])
        }
    }
    SectionNote {
        text: Quickshell.env("VERTEX_COMPOSITOR") === "niri"
            ? "Do not disturb (in the control deck) quiets every app at once."
            : "These work on Aphelion's new desktop. On KDE, use KDE's notification settings."
    }
}
