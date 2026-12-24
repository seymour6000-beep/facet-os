import QtQuick
import QtQuick.Layouts

// 3.5.0: Settings > Accessibility. Bigger text in apps and a bigger pointer.
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    onShownChanged: if (shown) q.load(["access"])
    readonly property var st: q.result || ({ text: "normal", cursor: 24 })
    readonly property var textNames: ({ normal: "Normal", large: "Large", larger: "Larger" })
    readonly property var cursorNames: ({ "24": "Normal", "32": "Large", "48": "Larger", "64": "Largest" })

    SysQuery { id: q }

    SettingRow {
        title: "Text size"
        detail: "Bigger text in Files and other apps. Open apps pick it up the next time they start."
        action: sec.textNames[sec.st.text] || "Normal"
        onActivated: q.act(["access", "text", ({ normal: "large", large: "larger", larger: "normal" })[sec.st.text] || "large"])
    }
    SettingRow {
        title: "Pointer size"
        detail: "Makes the mouse pointer easier to see."
        action: sec.cursorNames[String(sec.st.cursor)] || "Normal"
        onActivated: q.act(["access", "cursor", ({ "24": "32", "32": "48", "48": "64", "64": "24" })[String(sec.st.cursor)] || "32"])
    }
    SettingRow {
        title: "Make everything bigger"
        detail: "Display > Size makes the taskbar, menus and every app bigger together."
        action: "Open Display"
        onActivated: Ui.settingsPage = "display"
    }
    SettingRow {
        title: "Reduce motion"
        detail: "Less animation, in Theme & colours."
        action: "Open Theme & colours"
        onActivated: Ui.settingsPage = "look"
    }
}
