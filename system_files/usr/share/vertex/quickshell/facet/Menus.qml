pragma Singleton

import QtQuick
import Quickshell

// What's in each taskbar right-click menu (1.4.0). Items: { label, facet,
// checked, action } or { sep: true }, and (2.0.3) a first { title } for the
// menu's heading; TaskbarMenu.qml shows them. Keep `facet:`
// last on each line: the icon test reads the names that follow it.
Singleton {
    id: menus

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property var sep: ({ sep: true })

    function facet() {
        return [
            { title: Ui.osName() },
            { label: "Search apps", action: () => Ui.toggleLauncher(), facet: "search" },
            { label: "Scenes (Super+S)", action: () => Scenes.open = true, facet: "shifter" },
            { label: "Files", action: () => Apps.open("files"), facet: "files" },
            { label: "Terminal", action: () => Apps.open("terminal"), facet: "terminal" },
            { label: "Task manager", action: () => Ui.run(["facet-open", "taskmanager"]), facet: "activity" },
            { label: "Record the screen (Super+Alt+R)", action: () => Ui.run(["facet-record", "toggle"]), facet: "video" },
            { label: "Settings", action: () => Ui.openSettings(""), facet: "settings" },
            { label: "Games on the big screen", action: () => Ui.openBig(), facet: "controller" },
            { label: "Report a problem", action: () => Ui.reportProblem(), facet: "bug" },
            sep,
            { label: "Lock", action: () => Ui.run(["facet-power", "lock"]), facet: "lock" },
            { label: "Power options…", action: () => Ui.togglePower(), facet: "power" }
        ];
    }
    // name: the button's label (4.0: also open apps that aren't pinned, "win:<app>")
    function pin(id, name, pinned) {
        var m;
        var at0 = Apps.pinIndex(id);
        var title = at0 >= 0 ? Apps.orderedPins[at0].name : (name || "");
        if (id === "browser") m = [
            { label: "New window", action: () => Apps.open("browser"), facet: "internet" },
            { label: "New private window", action: () => Ui.run(["facet-open", "browser", "--incognito"]), facet: "lock" }
        ];
        else if (id === "files") m = [
            { label: "Home", action: () => Ui.run(["facet-open", "files", menus.home]), facet: "folder" },
            { label: "Downloads", action: () => Ui.run(["facet-open", "files", menus.home + "/Downloads"]), facet: "folder" },
            { label: "Documents", action: () => Ui.run(["facet-open", "files", menus.home + "/Documents"]), facet: "folder" },
            { label: "Pictures", action: () => Ui.run(["facet-open", "files", menus.home + "/Pictures"]), facet: "photo" }
        ];
        else if (id === "steam") m = [
            { label: "Library", action: () => Ui.run(["facet-open", "steam", "steam://open/games"]), facet: "controller" },
            { label: "Store", action: () => Ui.run(["facet-open", "steam", "steam://store"]), facet: "store" },
            { label: "Downloads", action: () => Ui.run(["facet-open", "steam", "steam://open/downloads"]), facet: "update" },
            { label: "Games on the big screen", action: () => Ui.openBig(), facet: "controller" }
        ];
        else if (id === "terminal") m = [
            { label: "New window", action: () => Apps.open("terminal"), facet: "terminal" }
        ];
        else if (id === "store") m = [
            { label: "Open Software", action: () => Apps.open("store"), facet: "store" },
            { label: "Update my apps", action: () => Ui.openUpdates(), facet: "update" }
        ];
        else if (id === "settings") m = [
            { label: "Display", action: () => Ui.openSettings("display"), facet: "display" },
            { label: "Sound", action: () => Ui.openSettings("sound"), facet: "sound" },
            { label: "Internet", action: () => Ui.openSettings("internet"), facet: "internet" },
            { label: "Background", action: () => Ui.openSettings("appearance"), facet: "background" },
            { label: "Updates", action: () => Ui.openSettings("updates"), facet: "update" }
        ];
        else if (id.indexOf("win:") === 0) {
            // 4.0: an open app you haven't pinned
            var e = Windows.entryFor(id.substring(4));
            m = [];
            if (e) {
                m.push({ label: "New window", action: () => Apps.launch(e), facet: "apps" });
                m.push({ label: "Pin to taskbar", action: () => Apps.togglePin(e), facet: "plus" });
            }
        }
        else m = [ { label: "Open", action: () => Apps.open(id), facet: "apps" } ];
        if (id.indexOf("app:") === 0)
            m.push({ label: "Unpin from taskbar", action: () => Apps.togglePin({ id: id.substring(4) }), facet: "close" });
        // 1.7.0: rearrange (or just drag the icon along the taskbar)
        var at = Apps.pinIndex(id);
        m = m.concat([sep]);
        if (at > 0) m.push({ label: "Move left", action: () => Apps.movePin(id, at - 1), facet: "back" });
        if (at >= 0 && at < Apps.orderedPins.length - 1) m.push({ label: "Move right", action: () => Apps.movePin(id, at + 1), facet: "next" });
        // 1.7.1: close the app's window, or all of its windows
        var open = Windows.forPin(id).length;
        if (open > 0) {
            m.push(sep);
            // 4.0: move the window to another desktop (Niri)
            if (Windows.niri && Windows.desktopCount > 0) {
                var wins = Windows.windowsFor(id);
                var front = wins[wins.length - 1];
                for (var k = 0; k < wins.length; k++) if (wins[k].active) front = wins[k];
                for (var d = 0; d < Windows.desktops.length; d++) {
                    var dn = Windows.desktops[d];
                    if (dn.active) continue;
                    m.push({ label: "Move to desktop " + dn.n, action: ((n) => () => Windows.moveToDesktop(front.id, n))(dn.n), facet: "next" });
                }
                if (Windows.desktopCount < 9)
                    m.push({ label: "Move to a new desktop", action: ((n) => () => Windows.moveToDesktop(front.id, n))(Windows.desktopCount + 1), facet: "plus" });
            }
            m.push({ label: "Close window", action: () => Windows.close(id), facet: "close" });
            if (open > 1)
                m.push({ label: "Close all windows (" + open + ")", action: () => Windows.closeAll(id), facet: "close" });
            else
                m.push({ label: "Close all windows", action: () => Windows.closeAll(id), facet: "close" });
        }
        return title ? [{ title: title }].concat(m) : m;
    }
    function bar() {
        return [
            { title: "Taskbar" },
            { label: "Task manager", action: () => Ui.run(["facet-open", "taskmanager"]), facet: "activity" },
            { label: "Show desktop", action: () => Windows.showDesktop(), facet: "display" },
            { label: "Overview", action: () => Ui.run(["facet-open", "overview"]), facet: "overview" },
            sep,
            { label: "Show weather", checked: Weather.enabled, action: () => Weather.setEnabled(!Weather.enabled), facet: "weather-partly" },
            { label: "Auto-hide taskbar", checked: Ui.taskbarAutoHide, action: () => Ui.setTaskbarAutoHide(!Ui.taskbarAutoHide), facet: "fullscreen" },
            { label: "Taskbar settings…", action: () => Ui.openSettings("taskbar"), facet: "settings" }
        ];
    }
    function status() {
        return [
            { title: "Sound & internet" },
            { label: Audio.muted ? "Unmute" : "Mute", action: () => Audio.toggleMute(), facet: Audio.muted ? "vol-2" : "vol-muted" },
            { label: "Sound settings", action: () => Ui.openSettings("sound"), facet: "sound" },
            { label: "Internet settings", action: () => Ui.openSettings("internet"), facet: "internet" },
            sep,
            { label: "Open control deck", action: () => Ui.openDeck("main"), facet: "more" }
        ];
    }
    function clock() {
        return [
            { title: Qt.formatDate(new Date(), "dddd, MMMM d") },
            { label: "Open calendar", action: () => Ui.toggleCalendar(), facet: "calendar" },
            { label: "Date & time settings", action: () => Ui.openSettings("time"), facet: "settings" },
            { label: "Open control deck", action: () => Ui.openDeck("main"), facet: "more" }
        ];
    }
    function weather() {
        return [
            { title: Weather.has && Weather.data.place ? Weather.data.place : "Weather" },
            { label: "Open forecast", action: () => Ui.toggleWeather(), facet: "weather-partly" },
            { label: "Refresh now", action: () => Weather.refresh(true), facet: "restart" },
            { label: "Weather settings…", action: () => Ui.openSettings("weather"), facet: "settings" },
            sep,
            { label: "Hide weather", action: () => Weather.setEnabled(false), facet: "fullscreen-exit" }
        ];
    }
    function power() {
        return [
            { title: "Power" },
            { label: "Lock", action: () => Ui.run(["facet-power", "lock"]), facet: "lock" },
            { label: "Sleep", action: () => Ui.run(["facet-power", "sleep"]), facet: "sleep" },
            sep,
            { label: "Sign out…", action: () => Ui.powerAction("logout"), facet: "logout" },
            { label: "Restart…", action: () => Ui.powerAction("restart"), facet: "restart" },
            { label: "Shut down…", action: () => Ui.powerAction("shutdown"), facet: "power" },
            { label: "Restart into Windows…", action: () => Ui.powerAction("windows"), facet: "windows" }
        ];
    }

    // 2.0.3: the update icon on the taskbar
    function update() {
        var m = [{ title: Updates.ready ? "Update ready" : Updates.canDownload ? "Optional update" : "Update" }];
        if (Updates.ready)
            m.push({ label: "Restart to finish…", action: () => Ui.powerAction("restart"), facet: "restart" });
        else if (Updates.canDownload && !Updates.busy)
            m.push({ label: "Download and install", action: () => Updates.act("download"), facet: "update" }, { label: "Skip this version", action: () => Updates.skip(), facet: "close" });
        m.push({ label: "What's new", action: () => { Ui.openUpdates(); Updates.showWhatsNew(); }, facet: "list-bullet" });
        m.push({ label: "Open Updates", action: () => Ui.openUpdates(), facet: "update" });
        if (Updates.ready || Updates.canDownload)
            m.push(sep, { label: "Remind me later", action: () => Updates.later(), facet: "close" });
        return m;
    }

    // 2.1.1: right-click on the desktop background
    function desktop() {
        return [
            { title: "Desktop" },
            { label: "Scenes (Super+S)", action: () => Scenes.open = true, facet: "shifter" },
            { label: "Live desktop…", action: () => Ui.openSettings("live"), facet: "desktops" },
            { label: "Change background…", action: () => Ui.openSettings("appearance"), facet: "background" },
            { label: "Display settings…", action: () => Ui.openSettings("display"), facet: "display" },
            sep,
            { label: "Open Files", action: () => Apps.open("files"), facet: "files" },
            { label: "Open Desktop folder", action: () => Ui.run(["facet-open", "files", menus.home + "/Desktop"]), facet: "folder" },
            { label: "Terminal", action: () => Apps.open("terminal"), facet: "terminal" },
            sep,
            { label: "Overview", action: () => Ui.run(["facet-open", "overview"]), facet: "overview" },
            { label: "Task manager", action: () => Ui.run(["facet-open", "taskmanager"]), facet: "activity" },
            { label: "Settings", action: () => Ui.openSettings(""), facet: "settings" },
            sep,
            { label: "Lock", action: () => Ui.run(["facet-power", "lock"]), facet: "lock" },
            { label: "Power options…", action: () => Ui.togglePower(), facet: "power" }
        ];
    }

    // For the automatic test: qs -p /usr/share/vertex/quickshell/facet/shell.qml ipc call taskbarmenu kind <kind>
    function byKind(s) {
        if (s === "facet") return facet();
        if (s === "status") return status();
        if (s === "clock") return clock();
        if (s === "power") return power();
        if (s === "weather") return weather();
        if (s === "update") return update();
        if (s === "desktop") return desktop();
        if (s.indexOf("pin-") === 0) return pin(s.substring(4));
        return bar();
    }
}
