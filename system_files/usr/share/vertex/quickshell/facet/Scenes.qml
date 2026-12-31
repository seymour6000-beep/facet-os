pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// 3.0: scenes. One shift of the lever sets the whole PC up: sound, lights, Do not disturb,
// the background and the apps you want. Alloy Core keeps them, puts them on and, in neutral,
// puts everything back how it was (build_files/alloy-core/src/actions.rs). Opening apps is
// done here, and only when you shift: never by a rule or at sign-in.
Singleton {
    id: scenes
    property bool open: false               // the shifter is up (Shifter.qml)
    property string error: ""
    property string editing: ""             // the scene Settings opens on ("new": an empty one)
    property string shifted: ""             // the gear you just went to ("off": neutral)
    readonly property bool ready: Core.on
    readonly property var list: Core.st && Core.st.scenes ? Core.st.scenes : []
    readonly property string on: Core.st && Core.st.scene ? Core.st.scene : ""
    readonly property var current: byId(on)
    readonly property int room: 6
    function byId(id) { for (var i = 0; i < list.length; i++) if (list[i].id === id) return list[i]; return null; }

    function go(id) {
        var s = byId(id);
        if (!s) return;
        error = "";
        var again = on === id;
        if (!looked) look();            // (which games are here, before anything is opened)
        Core.ask({ do: "scene", scene: id }, r => {
            if (!r.ok) { scenes.error = r.error || "That didn't work."; return; }
            scenes.shifted = id;
            if (!again) starter.go(s);
            if (!again) { if (s.home) Home.scene(s.home, true); else Home.back(); }
        });
    }
    function neutral() {
        error = "";
        Core.ask({ do: "scene-off" }, r => { if (r.ok) { scenes.shifted = "off"; Home.back(); } else scenes.error = r.error || "That didn't work."; });
    }
    // up and down the gears, with neutral at the bottom
    function shift(by) {
        if (list.length === 0) return;
        var at = list.map(s => s.id).indexOf(on) + by;
        if (at < -1 || at >= list.length) return;
        if (at === -1) neutral(); else go(list[at].id);
    }

    // the scene's apps, a moment after the lever lands, so the desktop changes first
    Timer {
        id: starter
        property var scene: null
        interval: 1500
        function go(s) { scene = s; restart(); }
        onTriggered: {
            if (!scene || scenes.on !== scene.id) return;
            // more than one game: you say which (the shifter asks), so none starts by itself
            var many = scenes.gamesOf(scene).length > 1;
            scene.open.forEach(a => { if (!many || a.indexOf("steam:") !== 0) scenes.start(a); });
            if (scene.big) Ui.openBig();
        }
    }
    function gamesOf(s) { return s ? s.open.filter(a => a.indexOf("steam:") === 0 && (!looked || games[a.slice(6)])) : []; }
    function start(a) {
        if (a.indexOf("steam:") === 0) { if (looked && !games[a.slice(6)]) return; Ui.run(["facet-open", "steam", "steam://rungameid/" + a.slice(6)]); return; }
        var item = Apps.list.filter(x => x.id === a)[0];
        if (!item) return;
        // open already: bring it to the front instead of starting a second one
        var up = Windows.list.filter(w => { var e = Windows.entryFor(w.app || w.cls || ""); return e && e.id === a; })[0];
        if (up) Windows.activateWindow(up.id); else Apps.launch(item);
    }
    function appName(a) {
        if (a.indexOf("steam:") === 0) return games[a.slice(6)] || "a game that isn't installed";
        var item = Apps.list.filter(x => x.id === a)[0];
        return item ? item.name : a;
    }
    property bool looked: false
    property var games: ({})                // Steam id -> name
    function look() { Core.ask({ do: "games" }, r => { if (r.ok) { var g = {}; r.installed.forEach(x => g[x.id] = x.name); scenes.games = g; scenes.looked = true; } }); Eq.look(); }

    // what a scene does, in words: [[icon, words], ...]
    function does(s) {
        if (!s) return [];
        var d = s.do || {};
        var t = [];
        var many = gamesOf(s);
        if (many.length > 1) t.push(["play", many.map(appName).join(" or ")]);
        s.open.forEach(a => { if (many.length > 1 && a.indexOf("steam:") === 0) return; if (a.indexOf("steam:") !== 0 || !looked || games[a.slice(6)]) t.push(["play", "Opens " + appName(a)]); });
        if (s.big) t.push(["fullscreen", "Your games on the big screen"]);
        if (d.wallpaper !== undefined) t.push(["background", d.wallpaper === "own" ? "Your own background" : d.wallpaper === "on" ? "The moving background" : wallName(d.wallpaper) + " background"]);
        if (d.dnd !== undefined) t.push([d.dnd ? "bell-off" : "bell", d.dnd ? "Notifications stay quiet" : "Notifications come through"]);
        if (d.eq !== undefined) t.push(["sound", d.eq === "off" ? "Equalizer off" : "Equalizer on " + Eq.nameOf(d.eq)]);
        if (d.volume !== undefined) t.push(["sound", "Volume at " + d.volume + "%"]);
        if (d.sound !== undefined) t.push(["sound", "Sound from the one you picked"]);
        if (d.lights !== undefined) t.push(["keyboard", "Mouse and keyboard lights: " + Gear.pickName(d.lights).toLowerCase()]);
        if (s.home && Home.linked) t.push(["home", s.home + " at home"]);
        if (d.night !== undefined) t.push(["night", "Night light " + ({ off: "off", sunset: "after sunset", on: "on" })[d.night]]);
        if (d.theme !== undefined) t.push(["palette", (Theme.themes[d.theme] ? Theme.themes[d.theme].label : d.theme) + " theme"]);
        return t;
    }
    function wallName(id) { for (var i = 0; i < Theme.wallpapers.length; i++) if (Theme.wallpapers[i].id === id) return Theme.wallpapers[i].label; return id; }

    onOpenChanged: if (open) { Ui.closeAll(); Ui.settingsOpen = false; error = ""; look(); }
    IpcHandler {
        target: "scenes"
        function toggle(): void { scenes.open = !scenes.open; }
        function open(): void { scenes.open = true; }
        function close(): void { scenes.open = false; }
        function go(id: string): void { scenes.go(id); }
        function neutral(): void { scenes.neutral(); }
        function up(): void { scenes.shift(1); }
        function down(): void { scenes.shift(-1); }
        function now(): string { return scenes.on; }
    }
}
