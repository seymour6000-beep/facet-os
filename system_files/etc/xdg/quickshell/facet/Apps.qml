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
        { id: "install", name: "Install Facet OS", icons: ["facet", "anaconda", "org.fedoraproject.AnacondaInstaller", "system-software-install"] }
    ]
    readonly property var pins: (live ? installPin : []).concat(basePins)

    // icons: tried left to right until one exists in the icon theme.
    readonly property var basePins: [
        { id: "browser",  name: "Google Chrome", icons: ["com.google.Chrome", "google-chrome", "web-browser"] },
        { id: "steam",    name: "Steam",         icons: ["steam", "com.valvesoftware.Steam", "applications-games"] },
        { id: "files",    name: "Files",         icons: ["system-file-manager", "org.kde.dolphin", "folder"] },
        { id: "terminal", name: "Terminal",      icons: ["org.gnome.Ptyxis", "utilities-terminal", "org.kde.konsole"] },
        { id: "store",    name: "Software",      icons: ["io.github.kolunmi.Bazaar", "plasmadiscover", "system-software-install"] },
        { id: "settings", name: "Settings",      icons: ["preferences-system", "systemsettings"] }
    ]

    property var running: ({})

    // Desktop entries as plain objects for the launcher search.
    readonly property var list: {
        var out = [];
        var vals = DesktopEntries.applications.values;
        for (var i = 0; i < vals.length; i++) {
            var e = vals[i];
            if (!e || e.noDisplay) continue;
            out.push({
                id: e.id || e.name,
                name: e.name,
                generic: e.genericName || "",
                comment: e.comment || "",
                keywords: e.keywords || [],
                icon: e.icon || "",
                entry: e
            });
        }
        return Logic.rank(out, "");
    }

    function open(pinId) {
        Quickshell.execDetached(["facet-open", pinId]);
        pollSoon.restart();
    }
    function launch(item) {
        if (item && item.entry) item.entry.execute();
        pollSoon.restart();
    }
    function search(query) { return Logic.rank(list, query); }

    Process {
        id: poll
        command: ["facet-open", "--running"]
        stdout: StdioCollector {
            onStreamFinished: apps.running = Logic.parse(this.text, apps.running)
        }
    }
    Timer {
        interval: 4000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!poll.running) poll.running = true
    }
    Timer {
        id: pollSoon
        interval: 1500
        onTriggered: if (!poll.running) poll.running = true
    }
}
