pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Open windows for the taskbar (1.7.1): previews when you hover an open app and
// Close / Close all on right-click. KWin's facetwindows script (or on Niri the
// bridge, niri-windows.py) keeps the list in $XDG_RUNTIME_DIR/facet/windows.json;
// the actions go through facet-windows, which only passes fixed actions and
// window ids on.
// 4.0: clicking an open app on the taskbar brings its window back, focuses it, or
// (if it's already in front) minimises it; apps you haven't pinned show up after
// your pins while they're open; titles for the hover previews; Show desktop and
// virtual desktops (desktops.json, Niri only).
Singleton {
    id: wins

    property var list: []
    readonly property string file: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/facet/windows.json"

    FileView {
        id: fv
        path: wins.file
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                var d = JSON.parse(text());
                wins.list = Array.isArray(d) ? d : [];
            } catch (e) {}
        }
        onLoadFailed: wins.list = []
    }

    // 4.0: virtual desktops [{n, active, count}] (Niri's bridge writes them)
    property var desktops: []
    readonly property int desktopCount: desktops.length
    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/facet/desktops.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                var d = JSON.parse(text());
                wins.desktops = Array.isArray(d) ? d : [];
            } catch (e) {}
        }
        onLoadFailed: wins.desktops = []
    }
    readonly property bool niri: Quickshell.env("VERTEX_COMPOSITOR") === "niri"

    // Which windows belong to a pinned app (KWin's app name or window class).
    readonly property var names: ({
        browser: ["com.google.chrome", "google-chrome", "chromium", "chromium-browser", "org.chromium.chromium"],
        steam: ["steam", "com.valvesoftware.steam"],
        files: ["vertex-files", "org.kde.dolphin", "dolphin", "org.gnome.nautilus"],
        terminal: ["org.gnome.ptyxis", "ptyxis", "org.kde.konsole", "konsole"],
        store: ["vertex-store", "io.github.kolunmi.bazaar", "bazaar", "org.kde.discover", "plasma-discover"],
        settings: ["systemsettings", "org.kde.systemsettings"]
    })
    function strip(s) {
        s = String(s || "").toLowerCase();
        return s.endsWith(".desktop") ? s.substring(0, s.length - 8) : s;
    }
    function wantFor(pinId) {
        return pinId.indexOf("app:") === 0 ? appNames(strip(pinId.substring(4)))
             : pinId.indexOf("win:") === 0 ? [strip(pinId.substring(4))]
             : (names[pinId] || []);
    }
    // An app's windows don't always go by its launcher's name: Discord's say "discord", its
    // launcher is com.discordapp.Discord. (Its own StartupWMClass says so.)
    function appNames(id) {
        var out = [id];
        for (var i = 0; i < Apps.list.length; i++) {
            if (strip(Apps.list[i].id) !== id) continue;
            var wm = strip(Apps.list[i].wm);
            if (wm !== "" && wm !== id) out.push(wm);
            break;
        }
        return out;
    }
    function matches(w, want) {
        return want.indexOf(strip(w.app)) >= 0 || want.indexOf(strip(w.cls)) >= 0;
    }
    // On the taskbar: windows on the desktop you're on, plus minimised ones
    // (a window on another desktop shows there, not here). KDE: all of them.
    function shown(w) { return w.here !== false || w.min === true; }
    // Windows (objects) for a pin, top-most last.
    function windowsFor(pinId) {
        var want = wantFor(pinId);
        var out = [];
        for (var i = 0; i < list.length; i++)
            if (shown(list[i]) && matches(list[i], want)) out.push(list[i]);
        return out;
    }
    // Window ids for a pin, top-most last.
    function forPin(pinId) { return windowsFor(pinId).map(w => w.id); }
    function has(pinId) { return forPin(pinId).length > 0; }
    function hasActive(pinId) {
        var ws = windowsFor(pinId);
        for (var i = 0; i < ws.length; i++) if (ws[i].active && !ws[i].min) return true;
        return false;
    }

    // 4.0: open apps that aren't pinned, one button per app: [{ id: "win:<app>", app, name, icons }]
    // Kept as it is until an app opens or closes: a new list makes new buttons, and
    // a window's title can change many times a second (a click could fall in between).
    property var extras: []
    property string extrasKey: ""
    onExtrasNowChanged: keepExtras()
    Component.onCompleted: keepExtras()
    function keepExtras() {
        var k = JSON.stringify(extrasNow || []);
        if (k !== extrasKey) { extrasKey = k; extras = extrasNow || []; }
    }
    readonly property var extrasNow: {
        var pins = Apps.pins;
        var taken = [];
        var out = [];
        var seen = {};
        for (var p = 0; p < pins.length; p++) taken = taken.concat(wantFor(pins[p].id));
        for (var i = 0; i < list.length; i++) {
            var w = list[i];
            var key = strip(w.app || w.cls);
            if (key === "" || seen[key] || !shown(w) || matches(w, taken)) continue;
            if (key.indexOf("steam_app_") === 0) continue;      // games show in the game bar, not here
            seen[key] = true;
            var e = entryFor(key);
            var tail = key.split(".").pop();
            out.push({ id: "win:" + key, app: key, name: e ? String(e.name) : key === "vertex-picker" ? "Choose a file" : tail.charAt(0).toUpperCase() + tail.substring(1),
                       icons: [e ? String(e.icon) : key === "vertex-picker" ? "folder" : "", key, "application-x-executable"] });
        }
        return out;
    }
    // The app's start-menu entry for a window's app id (exact, then loose).
    function entryFor(appId) {
        var l = Apps.list;
        var a = strip(appId);
        for (var i = 0; i < l.length; i++) if (strip(l[i].id) === a) return l[i];
        for (var k = 0; k < l.length; k++) if (l[k].wm && strip(l[k].wm) === a) return l[k];
        var tail = a.split(".").pop();
        for (var j = 0; j < l.length; j++) {
            var id = strip(l[j].id);
            if (id.split(".").pop() === tail || String(l[j].icon).toLowerCase() === a) return l[j];
        }
        return null;
    }

    // 4.0: a click on an open app. One window: restore / focus / minimise it.
    // Several: the newest-used one in front goes down, otherwise the top one comes up.
    function activate(pinId) {
        var ws = windowsFor(pinId);
        if (ws.length === 0) return false;
        var pick = ws[ws.length - 1];
        for (var i = 0; i < ws.length; i++) if (ws[i].active && !ws[i].min) pick = ws[i];
        run("activate", [pick.id], 0, 0);
        return true;
    }
    function activateWindow(id) { run("activate", [id], 0, 0); }
    function closeWindow(id) { run("close", [id], 0, 0); }
    function showDesktop() {
        if (niri) Quickshell.execDetached(["facet-windows", "showdesktop", "-"]);
        else Quickshell.execDetached(["facet-open", "show-desktop"]);
    }
    function goDesktop(n) { Quickshell.execDetached(["facet-windows", "desk", "-", String(n), "0"]); }
    function moveToDesktop(id, n) { run("movedesk", [id], n, 0); }

    function run(action, ids, x, y) {
        Quickshell.execDetached(["facet-windows", action, ids.join(","), String(Math.round(x || 0)), String(Math.round(y || 0))]);
    }
    function peek(pinId, x, y) {
        var ids = forPin(pinId);
        if (ids.length > 0)
            run("peek", ids.slice(-6), x, y);
    }
    function unpeek() { run("unpeek", [], 0, 0); }
    function close(pinId) {        // the app's window in front (or its top-most one)
        var ws = windowsFor(pinId);
        if (ws.length === 0) return;
        var pick = ws[ws.length - 1];
        for (var i = 0; i < ws.length; i++) if (ws[i].active && !ws[i].min) pick = ws[i];
        run("close", [pick.id], 0, 0);
    }
    function closeAll(pinId) {
        var ids = forPin(pinId);
        if (ids.length > 0)
            run("closeall", ids, 0, 0);
    }
}
