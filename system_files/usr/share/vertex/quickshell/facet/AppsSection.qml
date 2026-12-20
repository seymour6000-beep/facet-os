import QtQuick
import QtQuick.Layouts

// 3.5.0: Settings > Default apps. Which app opens web links, email links,
// music, videos, photos, PDFs and text files. Click Change to pick another.
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    onShownChanged: if (shown) q.load(["apps"])
    property string opened: ""

    SysQuery { id: q }

    Repeater {
        model: q.result || []
        delegate: ColumnLayout {
            id: kind
            required property var modelData
            Layout.fillWidth: true
            spacing: 4
            SettingRow {
                Layout.fillWidth: true
                title: kind.modelData.label
                detail: kind.modelData.currentName || (kind.modelData.choices.length ? "Not chosen" : "No app for this yet")
                action: kind.modelData.choices.length < 2 && kind.modelData.currentName ? "" : (sec.opened === kind.modelData.kind ? "Done" : "Change")
                onActivated: sec.opened = sec.opened === kind.modelData.kind ? "" : kind.modelData.kind
            }
            PickList {
                visible: sec.opened === kind.modelData.kind
                Layout.fillWidth: true
                Layout.leftMargin: 16
                model: kind.modelData.choices
                current: kind.modelData.current
                onPicked: id => { sec.opened = ""; q.act(["apps", "set", kind.modelData.kind, id]); }
            }
        }
    }
    SectionNote { text: "Apps you install from the Store show up here once they can open that kind of file." }
}
