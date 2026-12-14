pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Which Facet panels are open, plus the command-line remote control:
//   qs -c facet ipc call launcher toggle
//   qs -c facet ipc call deck toggle
Singleton {
    id: ui

    property bool launcherOpen: false
    property bool deckOpen: false
    property bool splashDone: Quickshell.env("FACET_SPLASH") === "0"
    property bool welcomeOpen: Quickshell.env("FACET_WELCOME") === "1"
    property bool setupOpen: Quickshell.env("FACET_SETUP") === "1"
    property string version: ""

    // Facet OS version (written into the image at build time).
    FileView {
        path: "/usr/share/facet/version"
        onLoaded: ui.version = text().trim()
    }

    function toggleLauncher() {
        deckOpen = false;
        launcherOpen = !launcherOpen;
    }
    function toggleDeck() {
        launcherOpen = false;
        deckOpen = !deckOpen;
    }
    function closeAll() {
        launcherOpen = false;
        deckOpen = false;
    }
    function run(cmd) {
        Quickshell.execDetached(cmd);
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void { ui.toggleLauncher(); }
        function open(): void { ui.deckOpen = false; ui.launcherOpen = true; }
        function close(): void { ui.launcherOpen = false; }
    }

    IpcHandler {
        target: "setup"
        function open(): void { ui.closeAll(); ui.setupOpen = true; }
        function close(): void { ui.setupOpen = false; }
    }

    IpcHandler {
        target: "welcome"
        function open(): void { ui.closeAll(); ui.welcomeOpen = true; }
        function close(): void { ui.welcomeOpen = false; }
    }

    IpcHandler {
        target: "deck"
        function toggle(): void { ui.toggleDeck(); }
        function open(): void { ui.launcherOpen = false; ui.deckOpen = true; }
        function close(): void { ui.deckOpen = false; }
    }
}
