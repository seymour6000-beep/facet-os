import QtQuick
import QtQuick.Layouts
import Quickshell.Io

// 6.0: Settings > Alloy Core: what the engine is doing, part by part.
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    property string status: "on"             // facet-core status: "on", "off" or "stopped"
    property bool checking: false
    onShownChanged: if (shown) { checking = false; statusProc.running = true; }
    readonly property var trouble: Core.parts.filter(p => p.state === "trouble")
    readonly property var names: ({ sound: "Sound", internet: "Internet", taskbar: "Taskbar", graphics: "Graphics" })
    function dot(s) { return s === "trouble" ? Theme.bad : s === "ok" ? Theme.good : s === "restarting" ? Theme.warn : Theme.faint; }

    Connections {
        target: Core
        function onOnChanged() { if (sec.shown) statusProc.running = true; }
        function onCheckChanged() { sec.checking = false; }
    }
    Process {
        id: statusProc
        command: ["facet-core", "status"]
        stdout: StdioCollector { onStreamFinished: { var s = this.text.trim(); if (s !== "") sec.status = s; } }
    }
    Process { id: switchProc; onExited: statusProc.running = true }

    Text {
        Layout.fillWidth: true
        text: !Core.on ? (sec.status === "off" ? "Alloy Core is off" : switchProc.running ? "Starting…" : "Alloy Core isn't running")
            : sec.trouble.length > 0 ? "Something needs a look" : Core.st.gaming && Core.st.quiet ? "Quiet for your game" : "Everything is running"
        textFormat: Text.PlainText
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: 22
        font.weight: Font.DemiBold
    }
    SectionNote {
        visible: !Core.on
        text: "Alloy still works: the separate helpers it used before 6.0 are doing the job. Rules, settings per game and save backups need Core."
    }

    SettingRow {
        visible: Core.on
        title: "Quiet while gaming"
        detail: "Mail, the forecast and problem checks wait until you stop playing. Storm warnings still come through."
        switchable: true
        checked: Core.on && Core.st.quiet === true
        onToggled: on => Core.ask({ do: "set", key: "quiet", value: on })
    }

    SectionHeading { visible: Core.on; text: "Parts" }
    Repeater {
        model: Core.on ? Core.parts : []
        delegate: Rectangle {
            id: row
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: 56
            radius: Theme.halo ? 0 : Theme.cornerR(16, 4)
            color: Theme.halo ? "transparent" : Theme.field
            border.width: Theme.halo ? 0 : 1
            border.color: Theme.edge
            Rectangle { visible: Theme.halo; anchors.bottom: parent.bottom; width: parent.width; height: 2; color: Theme.rule }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 16
                spacing: 14
                Rectangle { width: 8; height: 8; radius: 4; color: sec.dot(row.modelData.state) }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text { Layout.fillWidth: true; text: row.modelData.name; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
                    Text { Layout.fillWidth: true; text: row.modelData.detail; textFormat: Text.PlainText; color: Theme.dim; font.family: Theme.font; font.pixelSize: 15; elide: Text.ElideRight }
                }
                FButton { visible: row.modelData.restarts === true; text: "Restart"; onClicked: Core.ask({ do: "restart", part: row.modelData.id }) }
            }
        }
    }

    SectionHeading { visible: Core.on; text: "Update check" }
    SettingRow {
        visible: Core.on
        title: !Core.check || !Core.check.items ? "Not checked yet"
            : Core.check.broken && Core.check.broken.length > 0 ? "Stopped working after the update to " + Core.check.version + ": " + Core.check.broken.map(b => sec.names[b] || b).join(", ")
            : "Works: " + (Object.keys(sec.names).filter(k => Core.check.items[k] === true).map(k => sec.names[k]).join(", ") || "nothing yet")
        detail: {
            if (!Core.check || !Core.check.items) return "Alloy looks a minute after you sign in, and after each update.";
            var off = Object.keys(sec.names).filter(k => Core.check.items[k] === false).map(k => sec.names[k]);
            return (off.length > 0 ? "Not working right now: " + off.join(", ") + ". " : "") + "Alloy checks these after each update. If one stops working, it offers to go back.";
        }
        action: sec.checking ? "Checking…" : "Check now"
        onActivated: { if (!sec.checking) { sec.checking = true; Core.ask({ do: "check" }, r => { if (!r.ok) sec.checking = false; }); } }
    }

    SectionHeading { visible: Core.on && Core.log.length > 0; text: "Lately" }
    Repeater {
        model: Core.on ? Core.log.slice(0, 8) : []
        delegate: RowLayout {
            id: entry
            required property var modelData
            readonly property var day: new Date(modelData.t * 1000)
            Layout.fillWidth: true
            spacing: 14
            Text {
                Layout.preferredWidth: 96
                text: (day.toDateString() === new Date().toDateString() ? "" : Qt.formatDate(day, "MMM d") + " ") + Qt.formatTime(day, Theme.timeFormat)
                color: Theme.accentLight
                font.family: Theme.font
                font.pixelSize: 15
            }
            Text { Layout.fillWidth: true; text: entry.modelData.text; textFormat: Text.PlainText; color: Theme.dim; font.family: Theme.font; font.pixelSize: 15; wrapMode: Text.WordWrap }
        }
    }

    SettingRow {
        Layout.topMargin: 8
        title: "Use Alloy Core"
        detail: "Off goes back to the separate helpers from before 6.0. Nothing is lost, and you can switch back any time."
        switchable: true
        checked: sec.status !== "off"
        onToggled: on => { if (!switchProc.running) { sec.status = on ? "stopped" : "off"; switchProc.command = ["facet-core", on ? "on" : "off"]; switchProc.running = true; } }
    }
}
