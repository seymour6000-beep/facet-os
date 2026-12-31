import QtQuick
import QtQuick.Layouts

// 3.0: Settings > Scenes: the gears of the shifter, and what each one does. Alloy Core keeps
// them. Changing the scene that's on takes effect when you save it.
ColumnLayout {
    id: sec
    spacing: 10
    property bool shown: false
    property var edit: null                 // the scene being changed (a copy), or null
    property bool fresh: false              // … a new one
    property string said: ""
    property bool pickEq: false
    property bool pickApp: false
    property bool sure: false
    onShownChanged: if (shown) { edit = null; said = ""; Scenes.look(); Gear.look(); start.restart(); }
    // "Change it" in the shifter comes here with the scene to open
    Timer { id: start; interval: 1; onTriggered: { if (Scenes.editing === "new") sec.make(); else if (Scenes.editing !== "") sec.change(Scenes.byId(Scenes.editing)); Scenes.editing = ""; } }
    Connections { target: Scenes; function onEditingChanged() { if (sec.shown && Scenes.editing !== "") start.restart(); } }

    readonly property var nights: ({ off: "Off", sunset: "Sunset to sunrise", on: "On" })
    readonly property var icons: ["truck", "wheel", "controller", "music", "video", "night", "files", "terminal", "photo", "mail", "chat", "internet", "store", "drive", "clock", "home", "code"]
    function change(s) { if (!s) return; edit = JSON.parse(JSON.stringify(s)); fresh = false; named.text = s.name; clean(); }
    function make() {
        if (Scenes.list.length >= Scenes.room) { said = "Six gears is all that fit. Remove one first."; edit = null; return; }
        edit = { id: "s" + Date.now(), name: "", picture: "blades", icon: "apps", do: { dnd: true, wallpaper: "blades" }, open: [], big: false };
        fresh = true;
        named.text = "";
        clean();
    }
    function clean() { said = ""; pickEq = false; pickApp = false; sure = false; find.text = ""; }
    function put(key, value) { var e = Object.assign({}, edit); e[key] = value; edit = e; sure = false; }
    function todo(key, value) { var d = Object.assign({}, edit.do); if (value === null) delete d[key]; else d[key] = value; put("do", d); }
    function next(key, list) { todo(key, list[(list.indexOf(edit.do[key] === undefined ? null : edit.do[key]) + 1) % list.length]); }
    function save() {
        var e = Object.assign({}, edit);
        e.name = named.text.trim();
        if (e.name === "") { said = "Give it a name."; return; }
        Core.ask({ do: "scene-save", scene: e }, r => { if (r.ok) sec.edit = null; else sec.said = r.error; });
    }
    // apps and games by name, for "open these"
    readonly property var found: {
        if (!edit || !pickApp) return [];
        var q = find.text.trim().toLowerCase();
        var l = [];
        for (var g in Scenes.games) if (q === "" || Scenes.games[g].toLowerCase().indexOf(q) >= 0) l.push({ id: "steam:" + g, name: Scenes.games[g], detail: "Steam game" });
        l.sort((x, v) => x.name.localeCompare(v.name));
        var apps = (q === "" ? Apps.shownList : Apps.search(q)).filter(a => /^[A-Za-z0-9][A-Za-z0-9 ._+()-]*$/.test(a.id) && !Apps.isTool(a)).map(a => ({ id: a.id, name: a.name }));
        return l.slice(0, 6).concat(apps).filter(a => sec.edit.open.indexOf(a.id) < 0).slice(0, 10);
    }

    SectionNote { visible: !Core.on; text: "Scenes need Alloy Core, which isn't running. Turn it on in This PC, Alloy Core." }

    // ── the gears ──
    SettingRow {
        visible: Core.on && !sec.edit
        title: Scenes.current ? "You're in " + Scenes.current.name : "You're in neutral"
        detail: "Super+S opens the shifter. In neutral, everything is back the way it was before."
        action: "Open the shifter"
        onActivated: Scenes.open = true
    }
    Repeater {
        model: Core.on && !sec.edit ? Scenes.list : []
        SettingRow {
            required property var modelData
            required property int index
            title: (index + 1) + ".  " + modelData.name
            detail: Scenes.does(modelData).map(d => d[1]).join(", ")
            action: "Change"
            onActivated: sec.change(modelData)
        }
    }
    SettingRow { visible: Core.on && !sec.edit && Scenes.list.length < Scenes.room; title: "Add a scene"; detail: "There's room for " + Scenes.room; action: "Add"; onActivated: sec.make() }

    // ── one of them ──
    ColumnLayout {
        Layout.fillWidth: true
        visible: Core.on && sec.edit !== null
        spacing: 10
        SectionHeading { text: "Name" }
        FField { id: named; Layout.fillWidth: true; placeholder: "Homework"; closesPanels: false; onAccepted: sec.save() }
        SectionHeading { text: "Icon on the knob" }
        Flow {
            Layout.fillWidth: true
            spacing: 8
            Repeater {
                model: sec.icons
                Item {
                    id: ic
                    required property string modelData
                    readonly property bool on: sec.edit !== null && sec.edit.icon === modelData
                    width: 58; height: 46
                    SlantBox { anchors.fill: parent; slant: 18; round: 7; metal: false; color: ic.on ? Theme.accentOnDark : icArea.containsMouse ? Theme.plateHover : Theme.plateLight; color2: ic.on ? Qt.darker(Theme.accentOnDark, 1.25) : Theme.plateLight2 }
                    Icon { anchors.centerIn: parent; facet: ic.modelData; size: 23; tint: ic.on ? "#ffffff" : Theme.text }
                    MouseArea { id: icArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sec.put("icon", ic.modelData) }
                }
            }
        }
        SectionHeading { text: "Picture" }
        Flow {
            Layout.fillWidth: true
            spacing: 10
            Repeater {
                model: Theme.wallpapers
                Item {
                    id: wp
                    required property var modelData
                    readonly property bool on: sec.edit !== null && sec.edit.picture === modelData.id
                    width: 150; height: 66
                    SlantBox { visible: wp.on || wpArea.containsMouse; anchors.fill: parent; slant: 36; round: 9; metal: false; color: wp.on ? Theme.accentLight : Theme.over(0.25) }
                    SlantPic { anchors.fill: parent; anchors.margins: 4; slant: 32; source: Theme.wallpaperThumb(wp.modelData.id) }
                    Accessible.name: wp.modelData.label
                    MouseArea { id: wpArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { sec.put("picture", wp.modelData.id); if (sec.edit.do.wallpaper !== undefined) sec.todo("wallpaper", wp.modelData.id); } }
                }
            }
        }
        SettingRow { title: "Make it the desktop's background too"; switchable: true; checked: sec.edit !== null && sec.edit.do.wallpaper !== undefined; onToggled: on => sec.todo("wallpaper", on ? sec.edit.picture : null) }

        SectionHeading { text: "Open these" }
        Repeater {
            model: sec.edit ? sec.edit.open : []
            SettingRow { required property string modelData; title: Scenes.appName(modelData); action: "Take off"; onActivated: sec.put("open", sec.edit.open.filter(a => a !== modelData)) }
        }
        SettingRow { visible: sec.edit !== null && sec.edit.open.length < 5; title: "Add an app or a game"; action: sec.pickApp ? "Close" : "Add"; onActivated: { sec.pickApp = !sec.pickApp; find.text = ""; } }
        FField { id: find; visible: sec.pickApp; Layout.fillWidth: true; placeholder: "Search apps and games"; icon: "search"; closesPanels: false }
        PickList { visible: sec.pickApp; Layout.fillWidth: true; model: sec.found; onPicked: id => { sec.pickApp = false; sec.put("open", sec.edit.open.concat([id])); } }
        SettingRow { title: "Your games on the big screen"; switchable: true; checked: sec.edit !== null && sec.edit.big === true; onToggled: on => sec.put("big", on) }

        SectionHeading { text: "Change these" }
        SettingRow { title: "Do not disturb"; action: !sec.edit || sec.edit.do.dnd === undefined ? "Leave it" : sec.edit.do.dnd ? "On" : "Off"; onActivated: sec.next("dnd", [null, true, false]) }
        SettingRow { title: "Volume"; action: !sec.edit || sec.edit.do.volume === undefined ? "Leave it" : sec.edit.do.volume + "%"; onActivated: sec.next("volume", [null, 10, 20, 30, 40, 50, 60, 70, 80, 90, 100]) }
        SettingRow { title: "Equalizer"; action: sec.pickEq ? "Close" : !sec.edit || sec.edit.do.eq === undefined ? "Leave it" : sec.edit.do.eq === "off" ? "Off" : Eq.nameOf(sec.edit.do.eq); onActivated: sec.pickEq = !sec.pickEq }
        PickList { visible: sec.pickEq; Layout.fillWidth: true; model: [{ id: "", name: "Leave it" }, { id: "off", name: "Off" }].concat(Eq.choices); current: sec.edit ? sec.edit.do.eq || "" : ""; onPicked: id => { sec.pickEq = false; sec.todo("eq", id === "" ? null : id); } }
        SettingRow { visible: Gear.on; title: "Mouse and keyboard lights"; action: !sec.edit || sec.edit.do.lights === undefined ? "Leave them" : Gear.pickName(sec.edit.do.lights); onActivated: sec.next("lights", [null].concat(Gear.picks.map(p => p.id))) }
        SettingRow { visible: Home.linked; title: "Lights at home"; detail: "One of Harbour's scenes. In neutral your lights go back to how they were."; action: !sec.edit || !sec.edit.home ? "Leave them" : sec.edit.home; onActivated: { var l = [""].concat(Home.scenes); sec.put("home", l[(l.indexOf(sec.edit.home || "") + 1) % l.length]); } }
        SettingRow { title: "Night light"; action: !sec.edit || sec.edit.do.night === undefined ? "Leave it" : sec.nights[sec.edit.do.night]; onActivated: sec.next("night", [null, "on", "sunset", "off"]) }
        SettingRow { title: "Theme"; action: !sec.edit || sec.edit.do.theme === undefined ? "Leave it" : Theme.themes[sec.edit.do.theme] ? Theme.themes[sec.edit.do.theme].label : sec.edit.do.theme; onActivated: sec.next("theme", [null].concat(Theme.themeOrder)) }
        Text { Layout.fillWidth: true; visible: sec.said !== ""; text: sec.said; textFormat: Text.PlainText; color: Theme.bad; font.family: Theme.font; font.pixelSize: 15; wrapMode: Text.WordWrap }
        RowLayout {
            spacing: 10
            FButton { text: "Save"; primary: true; onClicked: sec.save() }
            FButton { text: "Cancel"; onClicked: sec.edit = null }
            FButton { visible: !sec.fresh; text: sec.sure ? "Yes, remove it" : "Remove this scene"; onClicked: { if (!sec.sure) { sec.sure = true; return; } Core.ask({ do: "scene-remove", scene: sec.edit.id }, r => { if (r.ok) sec.edit = null; else sec.said = r.error; }); } }
        }
    }
    Text { Layout.fillWidth: true; visible: sec.edit === null && sec.said !== ""; text: sec.said; color: Theme.bad; font.family: Theme.font; font.pixelSize: 15; wrapMode: Text.WordWrap }
}
