import QtQuick
import QtQuick.Layouts
import Quickshell

// 3.5.0: Settings > Keyboard. Layout (language), how soon a held key repeats
// and how fast, and whether Num Lock is on when the PC starts.
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    onShownChanged: if (shown) { q.load(["keyboard"]); names.load(["keyboard", "layouts"]); }

    readonly property var st: q.result || ({ layout: "us", delay: 600, rate: 25, numlock: true })
    readonly property var delays: [[250, "Short"], [400, "Medium"], [600, "Long"], [900, "Very long"]]
    readonly property var rates: [[15, "Slow"], [25, "Normal"], [40, "Fast"], [55, "Very fast"]]
    property bool picking: false

    function label(list, v) {
        var best = list[0];
        for (var i = 0; i < list.length; i++)
            if (Math.abs(list[i][0] - v) < Math.abs(best[0] - v)) best = list[i];
        return best;
    }
    function next(list, v) {
        var cur = label(list, v);
        return list[(list.indexOf(cur) + 1) % list.length][0];
    }
    function layoutName(id) {
        var l = names.result || [];
        for (var i = 0; i < l.length; i++) if (l[i].id === id) return l[i].name;
        return id;
    }

    SysQuery { id: q }
    SysQuery { id: names }        // every layout, for its name
    SysQuery { id: search }

    SettingRow {
        title: "Layout"
        detail: sec.layoutName(sec.st.layout)
        action: sec.picking ? "Done" : "Change"
        onActivated: { sec.picking = !sec.picking; if (sec.picking) search.load(["keyboard", "layouts", "english"]); }
    }
    FField {
        id: field
        visible: sec.picking
        Layout.fillWidth: true
        placeholder: "Search for a language, like French or Canadian"
        onTextChanged: searchDelay.restart()
        onAccepted: search.load(["keyboard", "layouts", field.text])
    }
    Timer { id: searchDelay; interval: 300; onTriggered: search.load(["keyboard", "layouts", field.text || "english"]) }
    PickList {
        visible: sec.picking
        Layout.fillWidth: true
        model: (search.result || []).slice(0, 8).map(function (l) { return { id: l.id, name: l.name, detail: l.id }; })
        current: sec.st.layout
        onPicked: id => { sec.picking = false; q.act(["keyboard", "layout", id]); }
    }
    SettingRow {
        title: "Repeat delay"
        detail: "How long you hold a key before it starts repeating."
        action: sec.label(sec.delays, sec.st.delay)[1]
        onActivated: q.act(["keyboard", "repeat", String(sec.next(sec.delays, sec.st.delay)), String(sec.st.rate)])
    }
    SettingRow {
        title: "Repeat speed"
        detail: "How fast a held key repeats."
        action: sec.label(sec.rates, sec.st.rate)[1]
        onActivated: q.act(["keyboard", "repeat", String(sec.st.delay), String(sec.next(sec.rates, sec.st.rate))])
    }
    SettingRow {
        title: "Num Lock on at start"
        detail: "The number pad types numbers as soon as you sign in."
        switchable: true
        checked: sec.st.numlock
        onToggled: on => q.act(["keyboard", "numlock", on ? "on" : "off"])
    }
    // 4.2: so you can find the picker without knowing its key
    SettingRow {
        visible: Quickshell.env("VERTEX_COMPOSITOR") === "niri"
        title: "Emoji (Super+.)"
        detail: "Hold the Windows key and press the period key, anywhere you can type."
    }
    SectionNote {
        text: Quickshell.env("VERTEX_COMPOSITOR") === "niri"
            ? "Changes work straight away."
            : "These work on Aphelion's new desktop. On KDE, use KDE's keyboard settings."
    }
}
