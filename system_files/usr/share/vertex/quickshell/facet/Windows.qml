pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Open windows for the taskbar (1.7.1): previews when you hover an open app and
// Close / Close all on right-click. KWin's facetwindows script keeps the list in
// $XDG_RUNTIME_DIR/facet/windows.json (ids and app names only); the actions go
// through facet-windows, which only passes fixed actions and window ids on.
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

    // Which windows belong to a pinned app (KWin's app name or window class).
    readonly property var names: ({
        browser: ["com.google.chrome", "google-chrome", "chromium", "chromium-browser", "org.chromium.chromium"],
        steam: ["steam", "com.valvesoftware.steam"],
        files: ["org.kde.dolphin", "dolphin", "org.gnome.nautilus"],
        terminal: ["org.gnome.ptyxis", "ptyxis", "org.kde.konsole", "konsole"],
        store: ["io.github.kolunmi.bazaar", "bazaar", "org.kde.discover", "plasma-discover"],
        settings: ["systemsettings", "org.kde.systemsettings"]
    })
    function strip(s) {
        s = String(s || "").toLowerCase();
        return s.endsWith(".desktop") ? s.substring(0, s.length - 8) : s;
    }
    // Window ids for a pin, top-most last.
    function forPin(pinId) {
        var want = pinId.indexOf("app:") === 0 ? [strip(pinId.substring(4))] : (names[pinId] || []);
        var out = [];
        for (var i = 0; i < list.length; i++) {
            var w = list[i];
            if (want.indexOf(strip(w.app)) >= 0 || want.indexOf(strip(w.cls)) >= 0)
                out.push(w.id);
        }
        return out;
    }
    function has(pinId) { return forPin(pinId).length > 0; }

    function run(action, ids, x, y) {
        Quickshell.execDetached(["facet-windows", action, ids.join(","), String(Math.round(x || 0)), String(Math.round(y || 0))]);
    }
    function peek(pinId, x, y) {
        var ids = forPin(pinId);
        if (ids.length > 0)
            run("peek", ids.slice(-6), x, y);
    }
    function unpeek() { run("unpeek", [], 0, 0); }
    function close(pinId) {        // the app's top-most window
        var ids = forPin(pinId);
        if (ids.length > 0)
            run("close", [ids[ids.length - 1]], 0, 0);
    }
    function closeAll(pinId) {
        var ids = forPin(pinId);
        if (ids.length > 0)
            run("closeall", ids, 0, 0);
    }
}
