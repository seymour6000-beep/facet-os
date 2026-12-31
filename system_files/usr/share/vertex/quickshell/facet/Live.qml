pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// 3.0: the Live desktop: plates down one side of the desktop, with the weather, your last
// game, music, how hot the PC is, your phone and your scene. What's on it, in which order and
// on which side is kept in ~/.local/state/facet/live-desktop.json. LiveRail.qml draws it.
Singleton {
    id: live
    readonly property var all: [
        { id: "weather", name: "Weather", detail: "Now, and what's coming", facet: "weather-partly" },
        { id: "game", name: "Your last game", detail: "Carry on with one click", facet: "controller" },
        { id: "music", name: "Music", detail: "What's playing on the PC. Only there when something plays", facet: "music" },
        { id: "pc", name: "This PC", detail: "How warm and how busy the graphics card and processor are", facet: "chip" },
        { id: "phone", name: "Phone", detail: "Its battery and newest notification. Only there when your phone is near", facet: "phone" },
        { id: "home", name: "Home", detail: "Which rooms are lit, and if the doors are locked. Only there once Harbour is linked", facet: "home" },
        { id: "car", name: "Your car", detail: "Fuel, range and if it's locked. Only there once Harbour can read it", facet: "wheel" },
        { id: "scene", name: "Scene", detail: "The gear you're in. Click it for the shifter", facet: "shifter" }
    ]
    readonly property var usual: ["scene", "weather", "game", "music", "pc", "home", "car", "phone"]
    property bool on: true
    property string side: "right"
    property var plates: usual
    property var offered: []        // plates that came by themselves once: taken off, they stay off
    function offer(id) {
        if (offered.indexOf(id) >= 0) return;
        offered = offered.concat([id]);
        if (has(id)) save(); else show(id, true);
    }
    function has(id) { return plates.indexOf(id) >= 0; }
    function known(id) { return all.some(a => a.id === id); }
    function show(id, yes) {
        var l = plates.filter(p => p !== id);
        if (yes) l.push(id);
        plates = l;
        save();
    }
    function move(id, to) {
        var l = plates.filter(p => p !== id);
        l.splice(Math.max(0, Math.min(l.length, to)), 0, id);
        if (l.join() === plates.join()) return;
        plates = l;
        save();
    }
    function set(key, value) { live[key] = value; save(); }
    function save() { file.setText(JSON.stringify({ on: on, side: side, plates: plates, offered: offered }) + "\n"); }
    FileView {
        id: file
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/facet/live-desktop.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                var d = JSON.parse(text());
                live.on = d.on !== false;
                live.side = d.side === "left" ? "left" : "right";
                if (Array.isArray(d.offered)) live.offered = d.offered.filter(p => live.known(p));
                if (Array.isArray(d.plates)) live.plates = d.plates.filter((p, i) => live.known(p) && d.plates.indexOf(p) === i);
            } catch (e) {}
        }
    }
}
