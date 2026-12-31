import QtQuick
import QtQuick.Layouts

// 6.0: Settings > Each game: a game's own volume, sound device and mouse speed, and
// copies of its saves. Alloy Core puts everything back when you close the game.
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    property var installed: []
    property var sounds: []
    property var copies: []
    property var game: null                  // { id, name }
    property string find: ""
    property string ask: ""
    property string said: ""
    property bool bad: false
    property bool busy: false
    property bool picking: false             // choosing a sound device
    property bool pickingEq: false           // choosing an equalizer preset
    onShownChanged: if (shown) { game = null; field.text = ""; load(); Eq.look(); Gear.look(); }
    readonly property var mine: game && Core.games[game.id] ? Core.games[game.id] : ({})
    readonly property var matches: { var f = find.trim().toLowerCase(); return installed.filter(g => f === "" || g.name.toLowerCase().indexOf(f) >= 0); }

    Connections { target: Core; function onOnChanged() { if (sec.shown && Core.on) sec.load(); } }

    function load() {
        Core.ask({ do: "games" }, r => { if (r.ok) sec.installed = r.installed.sort((x, v) => x.name.localeCompare(v.name)); });
        Core.ask({ do: "sounds" }, r => { if (r.ok) sec.sounds = r.sounds; });
    }
    function pick(id) {
        var g = installed.filter(x => x.id === id)[0];
        if (!g) return;
        game = g; ask = ""; said = ""; picking = false; pickingEq = false; copies = [];
        loadCopies();
    }
    function loadCopies() {
        var id = game.id;
        Core.ask({ do: "saves", game: id }, r => { if (r.ok && sec.game && sec.game.id === id) sec.copies = r.copies; });
    }
    function put(key, value) {
        var m = Object.assign({}, mine);
        if (value === null) delete m[key]; else m[key] = value;
        Core.ask({ do: "game", game: game.id, settings: m }, r => { if (!r.ok) { sec.bad = true; sec.said = r.error; } });
    }
    function next(key, list) {
        var i = list.indexOf(mine[key] === undefined ? null : mine[key]);
        put(key, list[(i + 1) % list.length]);
    }
    function soundName(id) { var s = sounds.filter(x => x.id === id)[0]; return s ? s.name : "Not plugged in"; }
    function size(b) { return b >= 1e6 ? (b / 1e6).toFixed(b >= 1e7 ? 0 : 1) + " MB" : Math.max(1, Math.round(b / 1000)) + " KB"; }
    function when(t) { var d = new Date(t * 1000); return Qt.formatDate(d, "MMMM d") + " at " + Qt.formatTime(d, Theme.timeFormat); }

    SectionNote { visible: !Core.on; text: "This needs Alloy Core, which isn't running. Turn it on in This PC, Alloy Core." }

    ColumnLayout {
        Layout.fillWidth: true
        visible: Core.on && sec.game === null
        spacing: 10
        SettingRow {
            title: "Copy game saves"
            detail: "Copies a Steam game's saves to this PC every half hour while you play and when you close it. The newest are all kept, then one a day, then one a week."
            switchable: true
            checked: Core.on && Core.st.saves === true
            onToggled: on => Core.ask({ do: "set", key: "saves", value: on })
        }
        SettingRow { title: "Go back to an earlier save"; detail: "The Time machine shows every copy of every game."; action: "Open it"; onActivated: Rewind.open = true }
        SectionHeading { text: "Pick a game" }
        FField { id: field; visible: sec.installed.length > 8; Layout.fillWidth: true; placeholder: "Find a game"; icon: "search"; clearOnEsc: true; onTextChanged: sec.find = text }
        PickList {
            Layout.fillWidth: true
            model: sec.matches.slice(0, 40).map(g => ({ id: g.id, name: g.name, detail: [Core.games[g.id] ? "Has its own settings" : "", g.copies > 0 ? g.copies + (g.copies === 1 ? " save copy" : " save copies") : ""].filter(x => x !== "").join(" · ") }))
            onPicked: id => sec.pick(id)
        }
        SectionNote { visible: sec.matches.length === 0; text: sec.installed.length === 0 ? "No Steam games are installed." : "No game by that name." }
        SectionNote { visible: sec.matches.length > 40; text: (sec.matches.length - 40) + " more. Type a name to find one." }
    }

    ColumnLayout {
        Layout.fillWidth: true
        visible: Core.on && sec.game !== null
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            FButton { text: "All games"; onClicked: { sec.game = null; sec.load(); } }
            Text { Layout.fillWidth: true; text: sec.game ? sec.game.name : ""; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 20; font.weight: Font.DemiBold; elide: Text.ElideRight }
        }
        SectionNote { text: "These switch on when the game starts, and everything goes back when you close it. If it's open now, they start the next time." }
        SettingRow {
            title: "Volume"
            action: sec.mine.volume === undefined ? "As it is" : sec.mine.volume + "%"
            onActivated: sec.next("volume", [null, 20, 30, 40, 50, 60, 70, 80, 90, 100])
        }
        SettingRow {
            title: "Sound device"
            action: sec.picking ? "Close" : sec.mine.sound === undefined ? "As it is" : sec.soundName(sec.mine.sound)
            onActivated: sec.picking = !sec.picking
        }
        PickList {
            visible: sec.picking
            Layout.fillWidth: true
            model: [{ id: "", name: "As it is" }].concat(sec.sounds)
            current: sec.mine.sound || ""
            onPicked: id => { sec.picking = false; sec.put("sound", id === "" ? null : id); }
        }
        SettingRow {
            title: "Equalizer"
            action: sec.pickingEq ? "Close" : sec.mine.eq === undefined ? "As it is" : Eq.nameOf(sec.mine.eq)
            onActivated: sec.pickingEq = !sec.pickingEq
        }
        PickList {
            visible: sec.pickingEq
            Layout.fillWidth: true
            model: [{ id: "", name: "As it is" }, { id: "off", name: "Off" }].concat(Eq.choices)
            current: sec.mine.eq || ""
            onPicked: id => { sec.pickingEq = false; sec.put("eq", id === "" ? null : id); }
        }
        SettingRow {
            title: "Mouse speed"
            detail: "0 is the mouse's own speed."
            action: sec.mine.mouse === undefined ? "As it is" : (sec.mine.mouse > 0 ? "+" : "") + sec.mine.mouse
            onActivated: sec.next("mouse", [null, -60, -40, -20, 0, 20, 40, 60])
        }
        SettingRow {
            visible: Gear.on || sec.mine.lights !== undefined
            title: "Mouse and keyboard lights"
            action: sec.mine.lights === undefined ? "As they are" : Gear.pickName(sec.mine.lights)
            onActivated: sec.next("lights", [null].concat(Gear.picks.map(p => p.id)))
        }
        SettingRow {
            visible: Gear.on || sec.mine.dpi !== undefined
            title: "Mouse DPI"
            action: sec.mine.dpi === undefined ? "As it is" : String(sec.mine.dpi)
            onActivated: sec.next("dpi", [null].concat(Gear.dpis))
        }

        SectionHeading { text: "Saves" }
        SettingRow {
            title: sec.copies.length === 0 ? "No copies yet" : sec.copies.length === 1 ? "1 copy kept" : sec.copies.length + " copies kept"
            detail: "Alloy makes one when you close the game, if anything changed."
            action: sec.busy ? "Working…" : "Copy now"
            onActivated: {
                if (sec.busy) return;
                sec.busy = true; sec.said = "";
                Core.ask({ do: "saves-copy", game: sec.game.id }, r => {
                    sec.busy = false; sec.bad = !r.ok;
                    sec.said = !r.ok ? r.error : r.new ? "Copied." : r.found ? "Nothing has changed since the last copy." : "Alloy can't find where this game keeps its saves.";
                    if (sec.game) sec.loadCopies();
                });
            }
        }
        Repeater {
            model: sec.copies
            delegate: SettingRow {
                required property var modelData
                readonly property bool sure: sec.ask === modelData.copy
                title: sec.when(modelData.made)
                detail: sure ? "The saves you have now are copied first. If Steam Cloud asks, choose the ones on this PC." : [modelData.why, modelData.files + (modelData.files === 1 ? " file" : " files"), sec.size(modelData.bytes)].join(" · ")
                action: sure ? "Yes, go back" : "Go back"
                onActivated: {
                    if (sec.busy) return;
                    if (!sure) { sec.ask = modelData.copy; return; }
                    sec.ask = ""; sec.busy = true; sec.said = "";
                    Core.ask({ do: "saves-back", game: sec.game.id, copy: modelData.copy }, r => {
                        sec.busy = false; sec.bad = !r.ok;
                        sec.said = r.ok ? "Those saves are back. Start the game to see them." : r.error;
                        if (sec.game) sec.loadCopies();
                    });
                }
            }
        }
        Text { Layout.fillWidth: true; visible: sec.said !== ""; text: sec.said; textFormat: Text.PlainText; color: sec.bad ? Theme.bad : Theme.accentLight; font.family: Theme.font; font.pixelSize: 15; wrapMode: Text.WordWrap }
    }
}
