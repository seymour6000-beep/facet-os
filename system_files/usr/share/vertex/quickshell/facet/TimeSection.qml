import QtQuick
import QtQuick.Layouts

// 3.5.0: Settings > Date & time. 24-hour clock, setting the time from the
// internet, and the time zone.
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    onShownChanged: if (shown) q.load(["time"])
    readonly property var st: q.result || ({ zone: "", auto: true, clock24: false })
    property bool picking: false

    SysQuery { id: q }
    SysQuery { id: search }

    SettingRow {
        title: "24-hour clock"
        detail: "Shows 15:30 instead of 3:30 PM on the taskbar, calendar and lock screen."
        switchable: true
        checked: Theme.clock24
        onToggled: on => q.act(["time", "clock24", on ? "on" : "off"])
    }
    SettingRow {
        title: "Set the time automatically"
        detail: "Keeps the clock right using the internet."
        switchable: true
        checked: sec.st.auto
        onToggled: on => q.act(["time", "auto", on ? "on" : "off"])
    }
    SettingRow {
        title: "Time zone"
        detail: sec.st.zone ? sec.st.zone.replace(/_/g, " ").replace("/", " · ") : "Not set"
        action: sec.picking ? "Done" : "Change"
        onActivated: { sec.picking = !sec.picking; if (sec.picking) search.load(["time", "zones", "america"]); }
    }
    FField {
        id: field
        visible: sec.picking
        Layout.fillWidth: true
        placeholder: "Search for a city, like Halifax or Toronto"
        onTextChanged: searchDelay.restart()
        onAccepted: search.load(["time", "zones", field.text])
    }
    Timer { id: searchDelay; interval: 300; onTriggered: search.load(["time", "zones", field.text || "america"]) }
    PickList {
        visible: sec.picking
        Layout.fillWidth: true
        model: (search.result || []).slice(0, 8).map(function (z) { return { id: z.id, name: z.name, detail: z.region }; })
        current: sec.st.zone
        onPicked: id => { sec.picking = false; q.act(["time", "zone", id]); }
    }
    SectionNote { text: "Changing the time zone may ask for your password. Aphelion's clock picks it up after you sign out and back in." }
}
