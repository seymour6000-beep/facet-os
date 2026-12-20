import QtQuick
import QtQuick.Layouts

// 3.5.0: Settings > Printers. Your printers, which one is the default, a test
// page, and adding a new one.
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    onShownChanged: if (shown) q.load(["printers"])
    readonly property var st: q.result || ({ available: true, printers: [] })
    property string tested: ""

    SysQuery { id: q }

    SectionNote {
        visible: sec.st.printers.length === 0
        text: "No printers yet. Most Wi-Fi and USB printers are found by themselves once they're on; click Add a printer if yours isn't."
    }
    Repeater {
        model: sec.st.printers
        delegate: RowLayout {
            id: pr
            required property var modelData
            Layout.fillWidth: true
            spacing: 8
            SettingRow {
                Layout.fillWidth: true
                title: pr.modelData.name.replace(/_/g, " ")
                detail: (pr.modelData.default ? "Default · " : "") + (pr.modelData.state === "ready" ? "Ready" : pr.modelData.state === "printing" ? "Printing" : "Turned off or paused")
                    + (sec.tested === pr.modelData.name ? " · test page sent" : "")
                action: pr.modelData.default ? "" : "Make default"
                onActivated: q.act(["printers", "default", pr.modelData.name])
            }
            FButton {
                text: "Test page"
                onClicked: { sec.tested = pr.modelData.name; q.act(["printers", "test", pr.modelData.name]); }
            }
            FButton {
                text: "Remove"
                danger: true
                onClicked: q.act(["printers", "remove", pr.modelData.name])
            }
        }
    }
    FButton {
        text: "Add a printer"
        onClicked: { Ui.settingsOpen = false; Ui.run(["facet-system", "printers", "add"]); }
    }
}
