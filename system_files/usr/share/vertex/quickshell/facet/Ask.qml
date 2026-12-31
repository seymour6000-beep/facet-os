pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "lib/ask.js" as Understand

// 3.3: Ask Alloy, inside Start. lib/ask.js understands what you typed; this knows how things
// are right now, and does what you asked. All of it on this PC. StartSheet.qml shows it.
Singleton {
    id: ask
    property var steps: []                  // what the text in Start means ([]: nothing to do, just search)
    property var done: []                   // … after Enter: [{ title, undo }]
    property string text: ""
    readonly property bool any: steps.length > 0 || done.length > 0
    readonly property bool acts: steps.some(s => s.act !== null)
    readonly property bool closes: steps.some(s => s.act && ["app", "game", "window", "power", "settings", "gear"].indexOf(s.act.do) >= 0)

    property var pc: null
    property var games: []
    Process {      // how warm the PC is, while Start is open
        running: Ui.launcherOpen
        command: ["/usr/libexec/facet/tasks.py", "heat"]
        stdout: SplitParser { onRead: line => { try { ask.pc = JSON.parse(String(line)); } catch (e) {} } }
    }
    Connections {
        target: Ui
        function onLauncherOpenChanged() {
            ask.type("");
            if (Ui.launcherOpen) Core.ask({ do: "games" }, r => { if (r.ok) ask.games = r.installed; });
        }
    }
    function world() {
        var d = new Date();
        var w = Weather.has ? Weather.data : null;
        var week = Truck.book ? Truck.book.week[Truck.game ? Truck.game.game : "ats"] : null;
        var ph = Phone.list.filter(p => p.reachable && p.battery >= 0)[0];
        return {
            home: { linked: Home.ok, rooms: Home.rooms, others: Home.others, scenes: Home.scenes, cars: Home.cars },
            gears: Scenes.list, gear: Scenes.on, volume: Audio.volume, muted: Audio.muted, pc: ask.pc,
            weather: w ? { icon: w.current.icon, temp: w.current.temp, word: w.current.word, high: w.high, low: w.low, warning: Weather.storm ? Weather.storm.title : "" } : null,
            truck: week && week.trips > 0 ? { far: week.far, pay: week.pay, trips: week.trips, miles: !Truck.game || Truck.game.game === "ats", money: !Truck.game || Truck.game.game === "ats" ? "$" : "€" } : null,
            company: Company.it, version: Ui.version, phone: ph || null, player: true,
            time: Qt.formatDateTime(d, Theme.timeFormat), date: Qt.locale("en_US").toString(d, "dddd, MMMM d"),
            apps: Apps.list, games: ask.games
        };
    }
    function type(t) {
        text = t;
        done = [];
        var s = null;
        // one word that's the start of an app's name is that app
        var q = t.trim().toLowerCase();
        if (q !== "" && !(q.indexOf(" ") < 0 && Apps.list.some(a => String(a.name).toLowerCase().indexOf(q) === 0))) { try { s = Understand.ask(t, world()); } catch (e) { console.warn("ask: " + e); } }
        steps = s || [];
    }

    // ── doing it ──
    function go() {
        var l = steps.filter(s => s.act !== null), out = [];
        if (l.length === 0) return false;
        l.forEach(s => { ask.act(s.act); out.push({ icon: s.icon, title: s.title, undo: ask.undoOf(s.act) }); });
        if (closes) { Ui.launcherOpen = false; return true; }
        steps = [];
        done = out;
        return true;
    }
    function act(a) {
        if (a.do === "lights") Home.light(a.ids, a.set);
        else if (a.do === "other") Home.other(Home.others.filter(o => o.id === a.id)[0], a.set);
        else if (a.do === "home-scene") Home.scene(a.name, false);
        else if (a.do === "gear") { if (a.id === "off") Scenes.neutral(); else Scenes.go(a.id); }
        else if (a.do === "volume") Audio.setVolume(a.v);
        else if (a.do === "mute") { if (Audio.muted !== a.on) Audio.toggleMute(); }
        else if (a.do === "dnd") Quickshell.execDetached(["facet-dnd", a.on ? "on" : "off"]);
        else if (a.do === "night") Quickshell.execDetached(["facet-settings", "set", "nightmode", a.mode]);
        else if (a.do === "dash") Truck.setDash(a.on);
        else if (a.do === "app") { var i = Apps.list.filter(x => x.id === a.id)[0]; if (i) Apps.launch(i); }
        else if (a.do === "game") Ui.run(["facet-open", "steam", "steam://rungameid/" + a.id]);
        else if (a.do === "window") later.go(() => Doctor.open = true);
        else if (a.do === "settings") later.go(() => Ui.openSettings(a.page));
        else if (a.do === "power") later.go(() => { if (a.id === "lock" || a.id === "sleep") Ui.run(["facet-power", a.id]); else Ui.powerAction(a.id); });
        else if (a.do === "music") Quickshell.execDetached(["playerctl", a.next ? "next" : a.on ? "play" : "pause"]);       // (as the media keys do)
    }
    Timer { id: later; property var f: null; interval: 60; function go(x) { f = x; restart(); } onTriggered: { var x = f; f = null; if (x) x(); } }      // once Start has closed
    function undoOf(a) {
        if (a.do === "lights" && a.was) return () => a.was.forEach(l => Home.light([l.id], l.on ? { on: true, bri: l.bri } : { on: false }));
        // (a door isn't opened again by an undo)
        if (a.do === "other" && a.was && a.set.locked === undefined) return () => Home.other(Home.others.filter(o => o.id === a.id)[0], a.was);
        if (a.do === "volume" && a.was !== undefined) return () => Audio.setVolume(a.was);
        if (a.do === "mute") return () => { if (Audio.muted === a.on) Audio.toggleMute(); };
        if (a.do === "dnd") return () => Quickshell.execDetached(["facet-dnd", a.on ? "off" : "on"]);
        return null;
    }
    function undo(i) { var d = done[i]; if (!d || !d.undo) return; d.undo(); done = done.filter((x, k) => k !== i); }
    IpcHandler {
        target: "ask"
        function open(): void { Ui.launcherOpen = true; }
        function close(): void { Ui.launcherOpen = false; }
        function said(): string { return ask.done.length > 0 ? "done: " + ask.done.map(d => d.title).join(" + ") : ask.steps.map(s => s.title).join(" + "); }
    }
}
