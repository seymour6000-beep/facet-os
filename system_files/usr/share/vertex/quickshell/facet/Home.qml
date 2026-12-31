pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// 3.3: your home, through Harbour. home.py keeps the line to it: it says what's on, and we say
// what to change. HomeDeck.qml is the window; the Live desktop has a plate, and a gear of the
// shifter can set one of Harbour's scenes.
Singleton {
    id: home
    property bool open: false
    property bool known: false              // home.py has said something
    property bool linked: false
    property bool ok: false                 // Harbour answers
    property string error: ""
    property string user: ""
    property var told: ({ rooms: [], others: [], scenes: [], cars: [] })
    property var mine: ({})                 // id: { set, until }: what you just did, until Harbour says so too
    readonly property var rooms: told.rooms.map(r => { var l = r.lights.map(x => home.with_(x)); var up = l.filter(x => x.on); return { name: r.name, lights: l, on: up.length > 0, lit: up.length, there: l.some(x => x.online), level: up.length ? Math.round(up.reduce((t, x) => t + x.bri, 0) / up.length) : 0 }; })
    readonly property var others: told.others.map(x => home.with_(x))
    readonly property var scenes: told.scenes
    readonly property var cars: told.cars || []     // your car, if Harbour can read it. Alloy only looks: it can't lock or start it
    property string at: ""                  // open on this: a car's id
    onCarsChanged: if (cars.length > 0) Live.offer("car")
    function car(id) { for (var i = 0; i < cars.length; i++) if (cars[i].id === id) return cars[i]; return null; }
    function look(id) { open = false; at = id; open = true; }
    function levelOf(c) { return c.fuel !== null ? c.fuel : c.charge; }
    function many(n) { return String(Math.round(n)).replace(/\B(?=(\d{3})+(?!\d))/g, ","); }
    function rangeOf(c) { return c.range === null ? "" : many(c.range) + " " + c.rangeUnit; }
    function lowTires(c) { return c.tires.filter(t => t.low); }
    // what needs you, the worst first ("" when it's all fine)
    function carNeeds(c) {
        var low = lowTires(c), l = levelOf(c);
        if (low.length > 0) return low.length === 1 ? low[0].name + " tire is low" : low.length + " tires are low";
        if (l !== null && l <= 15) return c.fuel !== null ? "Low on gas" : "Low on charge";
        if (c.running !== true && c.locked === false) return "Unlocked";
        if (c.running !== true && c.doorsOpen === true) return "A door is open";
        if (c.oil !== null && c.oil <= 10) return "Oil change soon";
        return "";
    }
    function saysCar(c) {
        var n = carNeeds(c), r = rangeOf(c);
        return (n !== "" ? n : c.running === true ? "Running" : c.locked === true ? "Locked" : "Parked") + (r !== "" ? ", " + r : "");
    }
    readonly property var lights: { var l = []; rooms.forEach(r => r.lights.forEach(x => l.push(x))); return l; }
    function with_(x) { var m = mine[x.id]; return m ? Object.assign({}, x, m.set) : x; }

    // ── changing something ──
    function tell(q) { if (proc.running) proc.write(JSON.stringify(q) + "\n"); }
    function mark(ids, set) {
        var m = Object.assign({}, mine), now = Date.now();
        ids.forEach(i => m[i] = { set: Object.assign({}, m[i] ? m[i].set : {}, set), until: now + 2500 });
        mine = m;
        tidy.restart();
    }
    Timer { id: tidy; interval: 2600; onTriggered: { var m = {}, now = Date.now(), left = false; for (var k in home.mine) if (home.mine[k].until > now) { m[k] = home.mine[k]; left = true; } home.mine = m; if (left) restart(); } }
    function light(ids, set) {
        ids = lights.filter(l => ids.indexOf(l.id) >= 0 && l.online).map(l => l.id);
        if (ids.length === 0) return;
        error = "";
        var s = Object.assign({}, set);
        if (s.bri !== undefined && s.on === undefined) s.on = true;
        mark(ids, s);
        tell({ do: "light", ids: ids, set: s });
    }
    function room(name) { for (var i = 0; i < rooms.length; i++) if (rooms[i].name === name) return rooms[i]; return null; }
    function level(r, v) { if (v < 1) light(r.lights.map(l => l.id), { on: false }); else light((r.on ? r.lights.filter(l => l.on) : r.lights).map(l => l.id), { on: true, bri: Math.max(1, Math.min(100, Math.round(v))) }); }
    function toggle(r) { light(r.lights.map(l => l.id), { on: !r.on }); }
    function other(o, set) { if (!o || !o.online) return; error = ""; mark([o.id], set); tell({ do: "other", id: o.id, set: set }); }
    function heat(o, by) { if (o.target === null) return; other(o, { target: Math.max(o.min || 7, Math.min(o.max || 35, Math.round((o.target + by * (o.step || 0.5)) * 10) / 10)) }); }
    function scene(name, keep) { error = ""; mine = ({}); tell({ do: "scene", name: name, keep: keep === true }); }
    function back() { mine = ({}); tell({ do: "back" }); }

    // ── in words ──
    function says(r) { return !r.there ? "Not answering" : !r.on ? "Off" : r.lights.length === 1 ? "On" : r.lit === r.lights.length ? "All " + r.lit + " on" : r.lit + " of " + r.lights.length + " on"; }
    function saysOther(o) {
        if (!o.online) return "Not answering";
        if (o.kind === "plug") return o.on ? "On" : "Off";
        if (o.kind === "lock") return o.locked ? "Locked" : "Unlocked";
        if (o.kind === "heat") return o.mode === "off" ? "Off" : o.target !== null ? "Set to " + o.target + "°" : "";
        var way = ["door", "window", "opening", "garage_door"].indexOf(o.cls) >= 0 ? ["Closed", "Open"] : ["motion", "occupancy", "presence"].indexOf(o.cls) >= 0 ? ["Nobody there", "Somebody there"] : ["smoke", "gas", "carbon_monoxide", "moisture", "problem", "safety"].indexOf(o.cls) >= 0 ? ["Fine", "Look at this"] : ["Quiet", "On"];
        return way[o.active ? 1 : 0];
    }
    readonly property string summary: {
        if (!ok) return error !== "" ? error : "Looking for Harbour";
        var lit = rooms.filter(r => r.on).length;
        var open_ = others.filter(o => o.online && o.kind === "lock" && !o.locked);
        var t = lit === 0 ? "Every light is off" : lit === 1 ? rooms.filter(r => r.on)[0].name + " is lit" : lit + " rooms are lit";
        if (open_.length > 0) t += ", " + open_[0].name.toLowerCase() + " is unlocked";
        else if (others.some(o => o.kind === "lock")) t += ", everything is locked";
        return t;
    }

    Process {
        id: proc
        running: true
        stdinEnabled: true
        command: ["/usr/libexec/facet/home.py", "live"]
        stdout: SplitParser {
            onRead: line => {
                var d = null;
                try { d = JSON.parse(String(line)); } catch (e) { return; }
                if (d.t === "said") { home.error = d.error; return; }
                home.known = true;
                home.ok = d.ok === true;
                home.linked = d.ok === true || d.linked === true;
                home.error = d.error || "";
                if (d.ok) { home.user = d.user; home.told = d; }
            }
        }
        onExited: if (home.linked) again.restart()
    }
    Timer { id: again; interval: 8000; onTriggered: proc.running = true }

    // ── linking it, with a code you type into Harbour ──
    property string code: ""
    property bool linking: false
    property bool askWhere: false           // it wasn't found: type its address
    function link(address) {
        if (linker.running) return;
        error = ""; code = ""; linking = true;
        linker.command = ["/usr/libexec/facet/home.py", "link"].concat(address ? [address] : []);
        linker.running = true;
    }
    function stopLinking() { linker.running = false; linking = false; code = ""; }
    Process {
        id: linker
        stdout: SplitParser {
            onRead: line => {
                var d = null;
                try { d = JSON.parse(String(line)); } catch (e) { return; }
                if (d.code) home.code = d.code;
                if (d.error) { home.error = d.error; home.code = ""; if (d.ask) home.askWhere = true; }
                if (d.linked) { home.linked = true; home.askWhere = false; proc.running = false; soon.restart(); if (!Live.has("home")) Live.show("home", true); }
            }
        }
        onExited: { home.linking = false; home.code = ""; }
    }
    Timer { id: soon; interval: 200; onTriggered: proc.running = true }
    function unlink() { linked = false; ok = false; proc.running = false; told = { rooms: [], others: [], scenes: [], cars: [] }; Quickshell.execDetached(["/usr/libexec/facet/home.py", "unlink"]); }

    onOpenChanged: if (!open) at = ""; else { Ui.closeAll(); Ui.settingsOpen = false; Scenes.open = false; error = ""; tell({ do: "load" }); }
    IpcHandler {
        target: "home"
        function toggle(): void { home.open = !home.open; }
        function open(): void { home.open = true; }
        function close(): void { home.open = false; }
        function summary(): string { return home.summary; }
        function link(address: string): void { home.link(address); }
        function code(): string { return home.code; }
        function car(): string { return home.cars.length > 0 ? home.cars[0].name + ": " + home.saysCar(home.cars[0]) : ""; }
        function lookcar(): void { if (home.cars.length > 0) home.look(home.cars[0].id); }
    }
}
