pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray
import "lib/logic.js" as Logic

// Which Facet panels are open, plus the command-line remote control:
//   qs -p /usr/share/vertex/quickshell/facet/shell.qml ipc call launcher toggle
//   qs -p /usr/share/vertex/quickshell/facet/shell.qml ipc call deck toggle
//   qs -p /usr/share/vertex/quickshell/facet/shell.qml ipc call power open
//   qs -p /usr/share/vertex/quickshell/facet/shell.qml ipc call updates open
Singleton {
    id: ui

    signal launcherTools()
    property string launcherSearch: ""     // 3.6.0: text to put in Start's search box when it opens
    property bool launcherOpen: false
    property string launcherShown: ""        // what the search box on screen says (the test asks)
    property string launcherTyped: ""        // 6.3: what's in Start's search box (the test asks)
    property int oskHeight: 0        // 6.3: how much of the bottom the on-screen keyboard covers
    property bool oskWanted: false   // opened by hand, from the taskbar or the control deck
    property bool deckOpen: false
    property bool powerOpen: false
    property bool passwordByKde: false       // 5.1: KDE asks for your password instead (until you sign out)
    property bool updatesOpen: false
    // Auto-hide taskbar (1.1.2, off unless you turn it on).
    property bool taskbarAutoHide: Quickshell.env("FACET_AUTOHIDE") === "1"
    property bool taskbarPeek: false
    property bool settingsUsed: false        // opened at least once since you signed in
    onSettingsOpenChanged: if (settingsOpen) settingsUsed = true
    property bool settingsOpen: false
    property string settingsPage: "display"
    // Power menu opened by "Restart now" on the update pop-up starts the restart countdown.
    property string powerPreset: ""
    // Bug reports: the review window and the small "Report it?" card.
    property bool reportShown: false
    property string reportPath: ""
    property string reportAskPath: ""
    property string reportAskTitle: ""
    // 4.1: the quick card, its small picture of the screen, and Your reports
    property bool reportQuick: false
    property string reportPicture: ""
    property bool reportsOpen: false
    property bool driveOpen: false      // Night Drive, over the whole screen
    property bool driveMine: false      // … opened by hand (you drive), not because the PC was idle
    property bool bigOpen: false        // 4.1: Big screen (your games, for a controller)
     
    // 4.3: the taskbar's pieces for the snow on top: { screen name: [{x, y, w}] }
    // 5.0: where Halo's line of light peaks on each screen, so the snow lies over it
    function reportProblem() { closeAll(); settingsOpen = false; run(["facet-report", "quick"]); }
    function openReports() { closeAll(); settingsOpen = false; reportQuick = false; reportsOpen = true; }
    function openBig() { closeAll(); settingsOpen = false; gamebarOpen = false; bigOpen = true; }
    // 1.7.1: "Restarting to install Alloy OS x.y.z" card with a countdown
    property string restartAskVersion: ""
    // "Needs Windows" card (1.4.0)
    property string anticheatKey: ""
    property string anticheatName: ""
    // Control deck page: "main", "internet", "display", "security" or "more".
    property string deckView: "main"
    // 4.5: your name as the sign-in screen shows it (the account's full name), or the
    // account name with a capital. The lock screen, Start and the control deck use it.
    property string accountName: {
        var n = Quickshell.env("USER") || "";
        return n.charAt(0).toUpperCase() + n.slice(1);
    }
    function refreshName() { if (!nameProc.running) nameProc.running = true; }
    Process {
        id: nameProc
        running: true
        command: ["getent", "passwd", Quickshell.env("USER") || ""]
        stdout: StdioCollector {
            onStreamFinished: {
                var f = this.text.trim().split(":");
                var g = f.length >= 5 ? f[4].split(",")[0].trim() : "";
                if (g !== "") ui.accountName = g;
            }
        }
    }
    // 3.5: your profile picture (a file:// address; "" is the plate with your initial)
    readonly property string faceFile: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/alloy/face.jpg"
    property string face: ""
    function refreshFace() { faceView.reload(); }
    FileView {
        id: faceView
        path: ui.faceFile
        printErrors: false
        onLoaded: { ui.face = ""; ui.face = "file://" + ui.faceFile; }
        onLoadFailed: ui.face = ""
    }
    // Settings > Account steps aside for the file window, and comes back with your photo
    property string facePicked: ""
    property bool faceWasOff: false
    signal faceUse()
    function pickFace() {
        if (facePick.running) return;
        settingsOpen = false;
        facePick.running = true;
    }
    Process {
        id: facePick
        command: ["/usr/libexec/facet/pick.py", "--title", "Your picture", "--getopenfilename", Quickshell.env("HOME") + "/Pictures", "*.jpg *.jpeg *.png *.webp *.heic *.heif *.avif *.bmp *.gif|Pictures"]
        stdout: StdioCollector {
            onStreamFinished: { ui.facePicked = this.text.trim(); ui.openSettings("account"); }
        }
    }
    property bool welcomeOpen: Quickshell.env("FACET_WELCOME") === "1"
    property string version: ""
    // "Sunholm", and with the version after it. Everything on screen asks here.
    function osName(v) { return Logic.osName(v === undefined ? version : v); }
    function osLabel(v) { return Logic.osLabel(v === undefined ? version : v); }
    // Taskbar right-click menu (1.4.0)
    property bool menuOpen: false
    property var menuItems: []
    property real menuX: 0
    property real menuY: -1            // 2.1.1: >= 0 opens the menu at the pointer (desktop)
    property var menuScreen: null      // the screen whose taskbar was right-clicked
    property var menuTray: null        // 2.0.3: a tray app's own menu, drawn in the Alloy style
    property string menuTitle: ""      // 2.0.3: small heading at the top of the menu
    // Weather and calendar flyouts on the taskbar (1.6.0)
    property bool weatherOpen: false
    property bool calendarOpen: false
    property real weatherRight: 0       // right edge of the taskbar item, to line the flyout up
    property real calendarRight: 0
    property bool snapping: false           // 2.4: a window is about to land somewhere (SnapLayer.qml)
    property real calendarMid: -1        // 2.4: the middle of the clock's block (-1: not on one)
    property var flyoutScreen: null
    // 3.3.0: notification history (Alloy on Niri). Newest first, at most 50;
    // shown above the calendar when you click the clock. A dot on the clock
    // means there are some you haven't seen yet.
    property var notifyHistory: []
    property int notifyUnseen: 0
    function addHistory(entry) {
        var l = notifyHistory.slice();
        l.unshift(entry);
        if (l.length > 50) l.length = 50;
        notifyHistory = l;
        if (!calendarOpen) notifyUnseen += 1;
    }
    function removeHistory(stamp) {
        notifyHistory = notifyHistory.filter(function (n) { return n.stamp !== stamp; });
    }
    function clearHistory() { notifyHistory = []; notifyUnseen = 0; }
    onCalendarOpenChanged: if (calendarOpen) notifyUnseen = 0
    // Game mode bar (2.0.0): Super+G over a game
    property bool gamebarOpen: false
    property bool notifyOpen: false         // 5.4: a pop-up is lifted out of the taskbar's line
    // 5.0: a panel is lifted out of the taskbar's line of light (LiftCard.qml)
    readonly property bool liftOpen: launcherOpen || deckOpen || powerOpen || weatherOpen || calendarOpen || (menuOpen && menuY < 0)
        || clipboardOpen || emojiOpen || reportQuick
    // 5.5: Settings rises out of the line too. One panel at a time: opening Start, the deck,
    // a menu… puts it away (it keeps its page). The emoji picker and the clipboard don't:
    // they type into it.
    readonly property bool settingsLift: settingsOpen
    // (a count, so one opening while another is still up is noticed too)
    readonly property int takesOver: [launcherOpen, deckOpen, powerOpen, weatherOpen, calendarOpen, menuOpen && menuY < 0, reportQuick].filter(x => x).length
    onTakesOverChanged: if (takesOver > 0) settingsOpen = false
    property bool menuTiles: false          // the open menu is tiles, and the line stays where it is (TaskbarMenu.qml)
    property bool clipboardOpen: false      // (these two open themselves: ClipboardPanel.qml, EmojiPanel.qml)
    property bool emojiOpen: false

    // Facet OS version (written into the image at build time).
    FileView {
        path: "/usr/share/facet/version"
        onLoaded: ui.version = text().trim()
    }

    function toggleLauncher() {
        var open = !launcherOpen;
        closeAll();
        launcherOpen = open;
    }
    function toggleDeck() {
        var open = !deckOpen;
        closeAll();
        deckView = "main";
        deckOpen = open;
    }
    function openDeck(view) {
        closeAll();
        deckView = view || "main";
        deckOpen = true;
    }
    function togglePower() {
        var open = !powerOpen;
        closeAll();
        powerOpen = open;
    }
    function restartForUpdate() {
        closeAll();
        updatesOpen = false;
        powerPreset = "restart";
        powerOpen = true;
    }
    function openSettings(page) {
        closeAll();
        if (page) settingsPage = page;
        settingsOpen = true;
    }
    function openUpdates() {
        launcherOpen = false;
        deckOpen = false;
        powerOpen = false;
        updatesOpen = true;
    }
    function closeAll() {
        launcherOpen = false;
        deckOpen = false;
        powerOpen = false;
        menuOpen = false;
        weatherOpen = false;
        calendarOpen = false;
    }
    function toggleWeather() {
        var open = !weatherOpen;
        closeAll();
        weatherOpen = open;
        if (open) Weather.refresh(false);
    }
    function toggleCalendar() {
        var open = !calendarOpen;
        closeAll();
        calendarOpen = open;
    }
    // Right-click menu: items as in TaskbarMenu.qml, x = where to centre it.
    function openMenu(items, x, scr, y) {
        closeAll();
        menuTray = null;
        menuY = (y === undefined || y === null) ? -1 : y;
        var t = "";
        if (items.length > 0 && items[0].title !== undefined) { t = items[0].title; items = items.slice(1); }
        menuTitle = t;
        menuItems = items;
        menuX = x;
        if (scr) menuScreen = scr;
        menuOpen = true;
    }
    // 2.0.3: a tray icon's menu (Steam, Discord...) in the same Alloy style.
    function openTrayMenu(handle, title, x, scr) {
        closeAll();
        menuItems = [];
        menuTray = handle;
        menuY = -1;
        menuTitle = title || "";
        menuX = x;
        if (scr) menuScreen = scr;
        menuOpen = true;
    }
    function powerAction(id) {   // opens the power menu on that action (with its countdown)
        closeAll();
        powerPreset = id;
        powerOpen = true;
    }
    function setTaskbarAutoHide(on) {
        taskbarAutoHide = on;
        Quickshell.execDetached(["facet-taskbar", "autohide", on ? "on" : "off"]);
    }
    function run(cmd) {
        Quickshell.execDetached(cmd);
    }
    IpcHandler {
        target: "look"
        function open(): void { ui.closeAll(); }
        function close(): void { }
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void { ui.toggleLauncher(); }
        function open(): void { ui.closeAll(); ui.launcherOpen = true; }
        function close(): void { ui.launcherOpen = false; }
        // 3.6.0: open Start with this already typed in the search box
        function search(text: string): void { ui.closeAll(); ui.launcherOpen = true; ui.launcherSearch = text; }
        function tools(): void { ui.closeAll(); ui.launcherOpen = true; ui.launcherTools(); }      // 1.4: open Start on Tools
        function typed(): string { return ui.launcherTyped; }
        function shown(): string { return ui.launcherShown; }
    }


    // 2.0.0: game mode bar (Super+G runs "ipc call gamebar toggle")
    IpcHandler {
        target: "gamebar"
        function toggle(): void { var want = !ui.gamebarOpen; ui.closeAll(); ui.gamebarOpen = want; }
        function open(): void { ui.closeAll(); ui.gamebarOpen = true; }
        function close(): void { ui.gamebarOpen = false; }
    }

    // 4.1: Big screen (Super+Shift+G)
    IpcHandler {
        target: "bigscreen"
        function toggle(): void { if (ui.bigOpen) ui.bigOpen = false; else ui.openBig(); }
        function open(): void { ui.openBig(); }
        function close(): void { ui.bigOpen = false; }
    }

    // smoke test only: PeekHammer.qml
    property int peekHammer: 0
    IpcHandler {
        target: "peeks"
        function hammer(): void { if (Quickshell.env("FACET_SMOKE") === "1") ui.peekHammer += 1; }
        function open(): void { }       // (smoke-shell.sh opens and closes every target)
        function close(): void { }
    }

    IpcHandler {
        target: "welcome"
        function open(): void { ui.closeAll(); ui.welcomeOpen = true; }
        function close(): void { ui.welcomeOpen = false; }
    }

    IpcHandler {
        target: "drive"
        function open(): void { ui.closeAll(); ui.settingsOpen = false; ui.driveMine = true; ui.driveOpen = true; }
        // nobody has touched the PC for a while: not over a game or Big screen
        function idle(): void {
            if (ui.driveOpen || ui.bigOpen || (Core.on && Core.st && Core.st.gaming === true)) return;
            ui.driveMine = false;
            ui.driveOpen = true;
        }
        function close(): void { ui.driveOpen = false; }
        function shown(): bool { return ui.driveOpen; }
    }

    IpcHandler {
        target: "deck"
        function toggle(): void { ui.toggleDeck(); }
        function open(): void { ui.openDeck("main"); }
        function close(): void { ui.deckOpen = false; }
    }

    IpcHandler {
        target: "power"
        function toggle(): void { ui.togglePower(); }
        function open(): void { ui.closeAll(); ui.powerOpen = true; }
        function close(): void { ui.powerOpen = false; }
    }

    IpcHandler {
        target: "report"
        function review(p: string): void { ui.reportAskPath = ""; ui.reportPath = p; ui.reportShown = true; }
        function ask(p: string, title: string): void { ui.reportAskTitle = title; ui.reportAskPath = p; }
        function open(): void { ui.reportShown = true; }
        function close(): void { ui.reportShown = false; ui.reportAskPath = ""; ui.reportQuick = false; ui.reportsOpen = false; }
        function quick(picture: string): void { ui.reportPicture = picture; ui.reportQuick = true; }
        function list(): void { ui.openReports(); }
    }
    IpcHandler {
        target: "anticheat"
        function ask(key: string, name: string): void { ui.anticheatName = name; ui.anticheatKey = key; }
        function open(): void { ui.anticheatName = "Test game"; ui.anticheatKey = "name:Test game"; }
        function close(): void { ui.anticheatKey = ""; }
    }
    IpcHandler {
        target: "phone"
        // a made-up phone, for the build's own pictures and checks (tests/fake_kdeconnect.py plays its part)
        function open(): void { Phone.held = true; Phone.list = [{ id: "smoke", name: "Pixel 8", type: "phone", reachable: true, battery: 72, charging: false, notifications: [] }, { id: "smoke2", name: "iPhone", type: "phone", reachable: true, battery: 40, charging: false, notifications: [] }]; if (!Phone.isShown("smoke")) Phone.toggle("smoke"); }
        function close(): void { Phone.shown = ({}); Phone.held = false; Phone.refresh(); }
        function toggle(): void { Phone.refresh(); }
    }

    IpcHandler {
        target: "taskbar"
        function open(): void { ui.taskbarPeek = true; }
        function close(): void { ui.taskbarPeek = false; }
        function autohide(on: string): void { ui.setTaskbarAutoHide(on === "on" || on === "true" || on === "1"); }
    }

    IpcHandler {
        target: "taskbarmenu"
        function open(): void { ui.openMenu(Menus.bar(), 600); }
        function kind(name: string): void { ui.openMenu(Menus.byKind(name), 600); }
        function desktop(): void { ui.openMenu(Menus.desktop(), 900, null, 300); }
        function tray(): void { if (SystemTray.items.values.length > 0) ui.openTrayMenu(SystemTray.items.values[0].menu, "Test", 1400); }
        function close(): void { ui.menuOpen = false; }
    }

    IpcHandler {
        target: "calendar"
        function open(): void { ui.closeAll(); ui.calendarOpen = true; }
        function close(): void { ui.calendarOpen = false; }
    }

    IpcHandler {
        target: "settings"
        function open(): void { ui.openSettings(""); }
        function page(name: string): void { ui.openSettings(name); }
        function close(): void { ui.settingsOpen = false; }
        // 3.5: fit this photo, as after "Choose a photo"; then "Use this"; and which one is in use
        function picture(path: string): void { ui.facePicked = path; ui.openSettings("account"); }
        function usepicture(): void { ui.faceUse(); }
        function pictureshown(): string { return ui.face; }
    }

    IpcHandler {
        target: "updates"
        function open(): void { ui.openUpdates(); }
        function close(): void { ui.updatesOpen = false; }
        // 3.7: the card's own buttons
        function press(what: string): void {
            if (what === "download" || what === "check" || what === "other") Updates.act(what);
            else if (what === "stop") Updates.stop();
            else if (what === "skip") Updates.skip();
        }
        // 1.7.1: an update that asks for a restart (from /usr/libexec/facet/auto-restart)
        function restartask(version: string): void { if (/^[0-9]+\.[0-9]+\.[0-9]+$/.test(version)) ui.restartAskVersion = version; }
        function restartcancel(): void { ui.restartAskVersion = ""; }
    }
}
