import QtQuick
import QtQuick.Layouts

// 4.2: Settings > Startup apps: what opens by itself when you sign in.
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    property bool adding: false
    property string find: ""
    onShownChanged: { adding = false; if (shown) q.load(["startup"]); }
    readonly property var st: q.result || ({ apps: [], more: [] })
    readonly property var matches: {
        var f = find.trim().toLowerCase();
        return st.more.filter(a => f === "" || a.name.toLowerCase().indexOf(f) >= 0);
    }

    SysQuery { id: q; visible: false }

    SectionNote { visible: q.result !== null && sec.st.apps.length === 0; text: "Nothing opens by itself yet. Add an app below." }
    Repeater {
        model: sec.st.apps
        delegate: Rectangle {
            id: row
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: 60
            radius: Theme.halo ? 0 : Theme.cornerR(16, 4)
            color: Theme.halo ? "transparent" : Theme.field
            border.width: Theme.halo ? 0 : 1
            border.color: Theme.edge
            Rectangle { visible: Theme.halo; anchors.bottom: parent.bottom; width: parent.width; height: 2; color: Theme.rule }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 14
                Icon { names: [row.modelData.icon, row.modelData.id.replace(/\.desktop$/, ""), "application-x-executable"]; size: 30; opacity: row.modelData.on ? 1 : 0.5 }
                Text {
                    Layout.fillWidth: true
                    text: row.modelData.name
                    textFormat: Text.PlainText
                    color: row.modelData.on ? Theme.text : Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                FSwitch {
                    checked: row.modelData.on
                    onToggled: on => q.act(["startup", row.modelData.id, on ? "on" : "off"])
                }
            }
        }
    }

    SettingRow {
        title: "Add an app"
        detail: "Steam and Discord start quietly in the tray."
        action: sec.adding ? "Done" : "Choose"
        onActivated: { sec.adding = !sec.adding; field.text = ""; if (sec.adding) field.focusInput(); }
    }
    FField {
        id: field
        visible: sec.adding
        Layout.fillWidth: true
        placeholder: "Find an app"
        icon: "search"
        clearOnEsc: true
        onTextChanged: sec.find = text
        onAccepted: if (sec.matches.length === 1) list.picked(sec.matches[0].id)
    }
    PickList {
        id: list
        visible: sec.adding
        Layout.fillWidth: true
        model: sec.matches.slice(0, 10).map(a => ({ id: a.id, name: a.name }))
        onPicked: id => { sec.adding = false; q.act(["startup", id, "on"]); }
    }
    SectionNote { visible: sec.adding && sec.matches.length === 0; text: "No app by that name." }
    SectionNote { visible: sec.adding && sec.matches.length > 10; text: (sec.matches.length - 10) + " more. Type a name to find one." }
    SectionNote { text: "Works from the next time you sign in. Chrome isn't here: Alloy never opens it by itself." }
}
