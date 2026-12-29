import QtQuick
import QtQuick.Layouts

// 6.0: Settings > Rules: "when this, do that". Alloy Core runs them. Only the choices
// here exist: a rule can never start a program or run a command.
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    property var installed: []
    property bool adding: false
    property string when: "game"
    property string game: "any"
    property bool pickGame: false
    property bool pickEq: false
    property var todo: ({})
    property string said: ""
    onShownChanged: if (shown) { reset(); load(); Eq.look(); Gear.look(); }
    readonly property var whens: [{ id: "game", name: "A game starts" }, { id: "time", name: "At a time" }, { id: "drive", name: "A USB stick goes in" }, { id: "signin", name: "You sign in" }]
    readonly property var nights: ({ off: "Off", sunset: "Sunset to sunrise", on: "On" })

    Connections { target: Core; function onOnChanged() { if (sec.shown && Core.on) sec.load(); } }

    function load() { Core.ask({ do: "games" }, r => { if (r.ok) sec.installed = r.installed.sort((x, v) => x.name.localeCompare(v.name)); }); }
    function reset() { adding = false; when = "game"; game = "any"; pickGame = false; pickEq = false; todo = ({}); said = ""; clock.text = ""; note.text = ""; }
    function gameName(id) { if (id === "any") return "any game"; var g = installed.filter(x => x.id === id)[0]; return g ? g.name : "a game that isn't installed"; }
    function put(key, value) { var t = Object.assign({}, todo); if (value === null) delete t[key]; else t[key] = value; todo = t; }
    function next(key, list) { put(key, list[(list.indexOf(todo[key] === undefined ? null : todo[key]) + 1) % list.length]); }
    function whenText(w) { return w.type === "game" ? "When " + gameName(w.value) + " starts" : w.type === "time" ? "Every day at " + Qt.formatTime(new Date(2000, 0, 1, Number(w.value.slice(0, 2)), Number(w.value.slice(3))), Theme.timeFormat) : w.type === "drive" ? "When a USB stick goes in" : "When you sign in"; }
    function doText(d, back) {
        var t = [];
        if (d.dnd !== undefined) t.push("Do not disturb " + (d.dnd ? "on" : "off"));
        if (d.volume !== undefined) t.push("volume " + d.volume + "%");
        if (d.eq !== undefined) t.push("equalizer: " + (d.eq === "off" ? "off" : Eq.nameOf(d.eq)));
        if (d.lights !== undefined) t.push("mouse and keyboard lights: " + Gear.pickName(d.lights).toLowerCase());
        if (d.night !== undefined) t.push("night light: " + nights[d.night].toLowerCase());
        if (d.theme !== undefined) t.push((Theme.themes[d.theme] ? Theme.themes[d.theme].label : d.theme) + " theme");
        if (d.message !== undefined) t.push("show “" + d.message + "”");
        var s = t.join(", ");
        return s.charAt(0).toUpperCase() + s.slice(1) + (back && Object.keys(d).some(k => k !== "message") ? ". Goes back when you close it" : "");
    }
    // "9:30 pm", "21:30" or "9pm" -> "21:30"; "" if it isn't a time
    function clockOf(s) {
        var re = /^\s*(\d{1,2})(?::(\d{2}))?\s*([ap])?\.?m?\.?\s*$/i;
        var m = re.exec(s);
        if (!m) return "";
        var h = Number(m[1]), n = Number(m[2] || 0);
        if (m[3]) { if (h < 1 || h > 12) return ""; h = h % 12 + (m[3].toLowerCase() === "p" ? 12 : 0); }
        else if (m[2] === undefined) return "";
        return h > 23 || n > 59 ? "" : (h < 10 ? "0" : "") + h + ":" + (n < 10 ? "0" : "") + n;
    }
    function save() {
        var v = when === "game" ? game : when === "time" ? clockOf(clock.text) : "";
        if (when === "time" && v === "") { said = "Type a time like 9:30 pm."; return; }
        var d = Object.assign({}, todo);
        if (note.text.trim() !== "") d.message = note.text.trim();
        if (Object.keys(d).length === 0) { said = "Pick at least one thing to do."; return; }
        Core.ask({ do: "rule", rule: { id: "r" + Date.now(), on: true, when: { type: when, value: v }, do: d } }, r => { if (r.ok) sec.reset(); else sec.said = r.error; });
    }

    SectionNote { visible: !Core.on; text: "Rules need Alloy Core, which isn't running. Turn it on in This PC, Alloy Core." }
    SectionNote { visible: Core.on && Core.rules.length === 0 && !sec.adding; text: "No rules yet. For example: when a game starts, turn Do not disturb on and set the volume to 60%." }

    Repeater {
        model: Core.on ? Core.rules : []
        delegate: Rectangle {
            id: row
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: words.implicitHeight + 24
            radius: Theme.halo ? 10 : Theme.cornerR(16, 4)
            color: Theme.halo ? Theme.card : Theme.field
            border.width: 1
            border.color: Theme.edge
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 16
                spacing: 14
                ColumnLayout {
                    id: words
                    Layout.fillWidth: true
                    spacing: 3
                    Text { Layout.fillWidth: true; text: sec.whenText(row.modelData.when); textFormat: Text.PlainText; color: row.modelData.on ? Theme.text : Theme.dim; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold; wrapMode: Text.WordWrap }
                    Text { Layout.fillWidth: true; text: sec.doText(row.modelData.do, row.modelData.when.type === "game"); textFormat: Text.PlainText; color: Theme.dim; font.family: Theme.font; font.pixelSize: 15; wrapMode: Text.WordWrap }
                }
                FButton { text: "Remove"; onClicked: Core.ask({ do: "rule-remove", rule: row.modelData.id }) }
                FSwitch { checked: row.modelData.on; onToggled: on => Core.ask({ do: "rule", rule: Object.assign({}, row.modelData, { on: on }) }) }
            }
        }
    }

    SettingRow {
        visible: Core.on && !sec.adding
        title: "Add a rule"
        action: "Add"
        onActivated: { sec.reset(); sec.adding = true; }
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: Core.on && sec.adding
        spacing: 10
        SectionHeading { text: "When" }
        PickList { Layout.fillWidth: true; model: sec.whens; current: sec.when; onPicked: id => { sec.when = id; sec.said = ""; } }
        SettingRow { visible: sec.when === "game"; title: "Which game"; action: sec.pickGame ? "Close" : sec.game === "any" ? "Any game" : sec.gameName(sec.game); onActivated: sec.pickGame = !sec.pickGame }
        PickList { visible: sec.when === "game" && sec.pickGame; Layout.fillWidth: true; model: [{ id: "any", name: "Any game" }].concat(sec.installed.map(g => ({ id: g.id, name: g.name }))); current: sec.game; onPicked: id => { sec.game = id; sec.pickGame = false; } }
        FField { id: clock; visible: sec.when === "time"; Layout.fillWidth: true; placeholder: "9:30 pm"; icon: "clock"; onAccepted: sec.save() }
        SectionHeading { text: "Do" }
        SettingRow { title: "Do not disturb"; action: sec.todo.dnd === undefined ? "Leave it" : sec.todo.dnd ? "On" : "Off"; onActivated: sec.next("dnd", [null, true, false]) }
        SettingRow { title: "Volume"; action: sec.todo.volume === undefined ? "Leave it" : sec.todo.volume + "%"; onActivated: sec.next("volume", [null, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100]) }
        SettingRow { title: "Equalizer"; action: sec.pickEq ? "Close" : sec.todo.eq === undefined ? "Leave it" : Eq.nameOf(sec.todo.eq); onActivated: sec.pickEq = !sec.pickEq }
        PickList { visible: sec.pickEq; Layout.fillWidth: true; model: [{ id: "", name: "Leave it" }, { id: "off", name: "Off" }].concat(Eq.choices); current: sec.todo.eq || ""; onPicked: id => { sec.pickEq = false; sec.put("eq", id === "" ? null : id); } }
        SettingRow { visible: Gear.on; title: "Mouse and keyboard lights"; action: sec.todo.lights === undefined ? "Leave them" : Gear.pickName(sec.todo.lights); onActivated: sec.next("lights", [null, "mine"].concat(Gear.picks.map(p => p.id))) }
        SettingRow { title: "Night light"; action: sec.todo.night === undefined ? "Leave it" : sec.nights[sec.todo.night]; onActivated: sec.next("night", [null, "on", "sunset", "off"]) }
        SettingRow { title: "Theme"; action: sec.todo.theme === undefined ? "Leave it" : Theme.themes[sec.todo.theme].label; onActivated: sec.next("theme", [null].concat(Theme.themeOrder)) }
        FField { id: note; Layout.fillWidth: true; placeholder: "Show a message (optional)"; icon: "bell"; onAccepted: sec.save() }
        Text { Layout.fillWidth: true; visible: sec.said !== ""; text: sec.said; textFormat: Text.PlainText; color: Theme.bad; font.family: Theme.font; font.pixelSize: 15; wrapMode: Text.WordWrap }
        RowLayout {
            spacing: 10
            FButton { text: "Save rule"; primary: true; onClicked: sec.save() }
            FButton { text: "Cancel"; onClicked: sec.reset() }
        }
        SectionNote { visible: sec.when === "game"; text: "Everything goes back when you close the game. If you gave the game its own volume in Each game, that one is used." }
    }
}
