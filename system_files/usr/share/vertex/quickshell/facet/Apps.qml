pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "lib/logic.js" as Logic

// Pinned rail apps, which of them are running, and the full app list.
Singleton {
    id: apps

    // On the live USB, "Install Facet OS" comes first.
    readonly property bool live: Quickshell.env("FACET_LIVE") === "1"
    readonly property var installPin: [
        { id: "install", name: "Install Alloy OS", icons: ["facet", "anaconda", "org.fedoraproject.AnacondaInstaller", "system-software-install"] }
    ]
    readonly property var pins: (live ? installPin : []).concat(orderedPins)

    // 1.7.0: your own order for the pinned apps (drag them on the taskbar).
    // Saved by facet-settings in ~/.local/state/facet/pins; unknown names are ignored
    // and apps you haven't placed keep their usual spot at the end.
    // Any app can be pinned too: right-click it in the start menu ("app:<desktop id>").
    property var pinOrder: []
    function userPin(id) {
        var did = id.substring(4);
        for (var i = 0; i < list.length; i++)
            if (list[i].id === did || list[i].id === did + ".desktop")
                return { id: id, name: list[i].name, icons: [list[i].icon, "application-x-executable"], entry: list[i].entry };
        return null;
    }
    readonly property var orderedPins: {
        var out = [], used = {};
        for (var i = 0; i < pinOrder.length; i++) {
            var id = pinOrder[i];
            if (used[id]) continue;
            if (id.indexOf("app:") === 0) {
                var up = userPin(id);
                if (up) { out.push(up); used[id] = true; }
                continue;
            }
            for (var j = 0; j < basePins.length; j++)
                if (basePins[j].id === id) { out.push(basePins[j]); used[id] = true; }
        }
        for (var k = 0; k < basePins.length; k++) if (!used[basePins[k].id]) out.push(basePins[k]);
        return out;
    }
    function savePins(ids) {
        pinOrder = ids;                                   // shows right away
        Quickshell.execDetached(["facet-settings", "set", "pins", ids.map(pinWrite).join(",")]);
    }
    // A launcher's name can have spaces, commas and more in it (Steam's shortcuts are called after
    // the game); the saved list is separated by commas and takes plain characters only.
    function pinWrite(id) { return encodeURIComponent(id).replace(/%3A/g, ":").replace(/[^A-Za-z0-9%:._-]/g, c => "%" + c.charCodeAt(0).toString(16).toUpperCase()); }
    function pinRead(s) { try { return decodeURIComponent(s); } catch (e) { return s; } }
    function isPinned(item) { return item && pinIndex("app:" + item.id) >= 0; }
    function togglePin(item) {
        if (!item) return;
        var ids = orderedPins.map(p => p.id);
        var key = "app:" + item.id;
        var at = ids.indexOf(key);
        if (at >= 0) ids.splice(at, 1); else ids.push(key);
        savePins(ids);
    }
    FileView {
        id: pinFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/facet/pins"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: apps.pinOrder = text().trim().split(",").filter(x => x !== "").map(apps.pinRead)
    }
    function movePin(id, to) {
        var ids = orderedPins.map(p => p.id);
        var from = ids.indexOf(id);
        if (from < 0) return;
        to = Math.max(0, Math.min(ids.length - 1, to));
        if (to === from) return;
        ids.splice(from, 1);
        ids.splice(to, 0, id);
        savePins(ids);
    }
    function pinIndex(id) { return orderedPins.map(p => p.id).indexOf(id); }

    // icons: tried left to right until one exists in the icon theme.
    readonly property var basePins: [
        { id: "browser",  name: "Google Chrome", icons: ["com.google.Chrome", "google-chrome", "web-browser"] },
        { id: "steam",    name: "Steam",         icons: ["steam", "com.valvesoftware.Steam", "applications-games"] },
        { id: "files",    name: "Files",         icons: ["system-file-manager", "org.kde.dolphin", "folder"] },
        { id: "terminal", name: "Terminal",      icons: ["org.gnome.Ptyxis", "utilities-terminal", "org.kde.konsole"] },
        { id: "store",    name: "Store",         icons: ["software-store", "io.github.kolunmi.Bazaar", "plasmadiscover", "system-software-install"] },
        { id: "settings", name: "Settings",      icons: ["preferences-system", "systemsettings"] }
    ]

    property var running: ({})
    // Quick feedback (1.2.3): pins you just clicked → when. A pin glows until its
    // app is running and at least 1.5 s have passed (the window usually takes that
    // long after the process starts), and never longer than 8 s.
    property var launching: ({})
    property real launchStarted: 0

    // "Needs Windows" (1.4.0): Steam ids of games whose anti-cheat blocks Linux.
    property var windowsOnly: ({})
    FileView {
        path: "/usr/share/facet/anticheat.json"
        onLoaded: {
            var ids = {};
            try {
                var list = JSON.parse(text()).games || [];
                for (var i = 0; i < list.length; i++) if (list[i].steam) ids[list[i].steam] = true;
            } catch (e) {}
            apps.windowsOnly = ids;
        }
    }
    function needsWindows(item) {
        if (!item || !item.exec) return false;
        var m = item.exec.match(/rungameid\/(\d+)/);
        return m !== null && apps.windowsOnly[m[1]] === true;
    }

    // Desktop entries as plain objects for the launcher search.
    readonly property var list: {
        var out = [];
        var vals = DesktopEntries.applications.values;
        for (var i = 0; i < vals.length; i++) {
            var e = vals[i];
            if (!e || e.noDisplay) continue;
            // 4.5: only for getting back from KDE's own desktop; there Plasma's menu has it
            if (e.id === "facet-shell") continue;
            out.push({
                id: e.id || e.name,
                name: e.name,
                generic: e.genericName || "",
                comment: e.comment || "",
                keywords: e.keywords || [],
                cats: e.categories || [],
                icon: e.icon || "",
                exec: e.execString || "",
                wm: e.startupClass || "",             // what its windows call themselves, if not the same
                entry: e
            });
        }
        return Logic.rank(out, "");
    }

    function open(pinId) {
        if (pinId.indexOf("app:") === 0) {          // an app you pinned yourself
            var up = userPin(pinId);
            if (up && up.entry) up.entry.execute();
            return;
        }
        Quickshell.execDetached(["facet-open", pinId]);
        // Only apps the running-check can see (Settings opens inside Facet at once).
        if (["browser", "steam", "files", "terminal", "store"].indexOf(pinId) >= 0) {
            var l = Object.assign({}, launching);
            l[pinId] = Date.now();
            launching = l;
        }
        launchStarted = Date.now();
        fastPoll.restart();
    }
    function launch(item) {
        if (item && item.entry) item.entry.execute();
        launchStarted = Date.now();
        fastPoll.restart();
    }
    function settle() {   // drop pins whose app is up (see above), or after 8 s
        var l = {}, any = false, now = Date.now();
        for (var k in launching) {
            var age = now - launching[k];
            var up = running[k] === true && age > 1500;
            if (!up && age < 8000) { l[k] = launching[k]; any = true; }
        }
        launching = l;
        return any;
    }
    onRunningChanged: settle()
    // 4.5: Power is a button on the taskbar already: found by typing, not in the full list
    // 6.0.1: KDE apps that Alloy has its own version of stay out of Start (still installed,
    // and still there on the KDE desktop). Ones you pinned keep working: pins use `list`.
    readonly property var replaced: Quickshell.env("VERTEX_COMPOSITOR") !== "niri" ? [] : ["systemsettings", "org.kde.systemsettings", "kdesystemsettings",
        "org.kde.dolphin", "org.kde.discover", "org.kde.plasma-systemmonitor", "org.kde.kinfocenter", "org.kde.spectacle", "org.kde.kwalletmanager",
        "org.kde.plasma-welcome", "org.kde.plasma.emojier", "org.kde.kdeconnect.app", "org.kde.kdeconnect-settings", "org.kde.kdeconnect.sms", "org.kde.kmenuedit"]
    readonly property var shownList: list.filter(a => replaced.indexOf(String(a.id).replace(/\.desktop$/, "").toLowerCase()) < 0)

    // 1.4: Start shows the apps you'd open; the technical ones, and ones Alloy has its own of,
    // are behind "Tools" there (typing finds them as before). By name, as they come with the
    // system; right-click one in Start to move it, which is remembered in start-tools.json.
    readonly property var toolNames: ["alloy welcome", "ark", "bazaar", "bazzite portal", "bold brew", "btrfs assistant", "cardwire", "discourse", "disks", "documentation",
        "filelight", "firewall", "help center", "input remapper", "journald browser", "kate", "kde connect indicator", "kdebugsettings", "kfind", "krdc", "krfb", "kwrite",
        "nvidia x server settings", "system updater", "waydroid", "web apps"]
    readonly property var toolStarts: ["force restart", "rom properties", "nvidia settings"]
    property var toolPrefs: ({})
    function isTool(item) {
        if (!item) return false;
        if (toolPrefs[item.id] !== undefined) return toolPrefs[item.id] === true;
        var n = String(item.name || "").toLowerCase();
        return toolNames.indexOf(n) >= 0 || toolStarts.some(t => n.indexOf(t) === 0);
    }
    function setTool(item, on) {
        var p = Object.assign({}, toolPrefs);
        p[item.id] = on;
        toolPrefs = p;
        toolFile.setText(JSON.stringify(p) + "\n");
    }
    FileView {
        id: toolFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/facet/start-tools.json"
        printErrors: false
        onLoaded: { try { var p = JSON.parse(text()); if (p && typeof p === "object" && !Array.isArray(p)) apps.toolPrefs = p; } catch (e) {} }
    }
    function search(query) { return Logic.rank(query.trim() === "" ? shownList.filter(a => a.id !== "facet-power") : shownList, query); }

    Process {
        id: poll
        command: ["facet-open", "--running"]
        stdout: StdioCollector {
            onStreamFinished: apps.running = Logic.parse(this.text, apps.running)
        }
    }
    // 3.6: when a window opens or closes, and once a minute for what has none (Steam, closed to
    // the corner). It was every 4 seconds, day and night.
    Connections { target: Windows; function onListChanged() { lookSoon.restart(); } }
    Timer { id: lookSoon; interval: 400; onTriggered: if (!poll.running) poll.running = true }
    Timer {
        interval: 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!poll.running) poll.running = true
    }
    // While something is starting, check every 0.3 s (not every minute) so the
    // taskbar shows it's open the moment it is.
    Timer {
        id: fastPoll
        interval: 300
        repeat: true
        onTriggered: {
            if (!poll.running) poll.running = true;
            var busy = apps.settle();
            if (!busy && Date.now() - apps.launchStarted > 1500) stop();
        }
    }
}
