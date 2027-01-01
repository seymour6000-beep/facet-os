//@ pragma UseQApplication

// 1.2: the sign-in screen when your desktop loads while the PC starts. The PC is really
// locked (the same lock as Super+L, held by Niri), and the desktop comes up behind it; the
// right password slides the sheet away. Small and separate from the desktop, so it's there
// first, and nothing that goes wrong in the desktop can open it. libexec/facet/curtain starts
// it, and signs out if it can't lock.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam

ShellRoot {
    id: root
    readonly property string run: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/facet"
    readonly property string person: Quickshell.env("ALLOY_NAME") || ""
    property string version: ""
    // your profile picture, if you have one (the same file as Ui.qml has)
    readonly property string faceFile: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/alloy/face.jpg"
    property string face: ""
    FileView { path: root.faceFile; printErrors: false; onLoaded: root.face = "file://" + root.faceFile }
    property var weather: null
    property bool busy: false
    property bool failed: false
    property string message: ""
    property string pending: ""              // the password: kept until the wallet has it
    property bool up: false                  // the sheet has drawn back from the start-up screen
    property bool open: false                // the right password: the sheet slides out
    property bool ready: false               // the desktop behind is drawn
    property bool lifting: false
    property bool told: false

    FileView {
        path: "/usr/share/facet/version"
        onLoaded: root.version = text().trim().split(".").slice(0, text().trim().indexOf("0.") === 0 ? 3 : 2).join(".")
    }
    Process {
        id: weatherProc
        command: ["facet-weather", "now"]
        stdout: StdioCollector { onStreamFinished: { try { var d = JSON.parse(this.text); if (d && d.ok) root.weather = d; } catch (e) {} } }
    }
    Timer { interval: 15 * 60 * 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: weatherProc.running = true }
    Timer { interval: 350; running: true; onTriggered: root.up = true }

    function submit(password) {
        if (busy || open) return;
        busy = true;
        failed = false;
        message = "";
        pending = password;
        if (!pam.start()) {
            busy = false;
            pending = "";
            failed = true;
            message = "Couldn't check the password. Try again.";
        }
    }
    function pass() {
        open = true;
        after.running = true;
        cover.start();
    }
    PamContext {
        id: pam
        config: "vertex-lock"
        configDirectory: "/usr/share/vertex/pam"
        onResponseRequiredChanged: if (responseRequired) respond(root.pending)
        onCompleted: result => {
            root.busy = false;
            if (result === PamResult.Success) {
                root.pass();
            } else {
                root.pending = "";
                root.failed = true;
                root.message = "That password didn't work. Try again.";
            }
        }
    }
    Process {
        id: after
        command: ["/usr/libexec/facet/early-unlocked"]
        stdinEnabled: true
        onStarted: {
            write(root.pending + "\n");
            root.pending = "";
            stdinEnabled = false;
        }
        onExited: { root.told = true; root.leave(); }
    }

    // the sheet has covered the lock: open it. The same sheet is on the desktop behind
    // (the window below), so nothing seems to happen; that one slides away.
    Timer {
        id: cover
        interval: Theme.reduceMotion ? 1 : 430
        onTriggered: { lock.locked = false; root.lift(); }
    }
    FileView {
        id: note
        path: root.run + "/shell-ready"
        printErrors: false
        onLoaded: { root.ready = true; root.lift(); }
    }
    Timer { interval: 100; repeat: true; running: root.open && !root.ready; onTriggered: note.reload() }
    Timer { interval: 12000; running: root.open; onTriggered: { root.ready = true; root.lift(); } }
    function lift() { if (ready && !lock.locked && open) lifting = true; }
    property bool gone: false
    Timer { interval: Theme.reduceMotion ? 300 : 800; running: root.lifting; onTriggered: { root.gone = true; root.leave(); } }
    function leave() { if (gone && told) Qt.quit(); }

    WlSessionLock {
        id: lock
        locked: true
        onSecureChanged: if (secure) Quickshell.execDetached(["touch", root.run + "/early-locked"])
        WlSessionLockSurface {
            id: surf
            color: Theme.plateBottom
            SignInView {
                id: view
                anchors.fill: parent
                main: surf.screen === Quickshell.screens[0]
                userName: root.person
                face: root.face
                clock24: Theme.clock24
                busy: root.busy || root.open
                failed: root.failed
                message: root.message
                version: root.version
                weather: root.weather
                onSubmit: password => root.submit(password)
                // the ordinary sign-in screen, where KDE can be picked
                onVersionClicked: Quickshell.execDetached(["niri", "msg", "action", "quit", "--skip-confirmation"])
                onShutDown: Quickshell.execDetached(["systemctl", "poweroff"])
                onRestart: Quickshell.execDetached(["systemctl", "reboot"])
                onRestartWindows: Quickshell.execDetached(["facet-reboot-windows"])
            }
            Curtain {
                anchors.fill: parent
                name: root.person
                greeting: root.open
                cover: root.open || !root.up ? 1 : 0
                Behavior on cover { NumberAnimation { duration: Theme.reduceMotion ? 0 : 400; easing.type: Easing.InOutCubic } }
            }
        }
    }

    Variants {
        id: sheets
        model: Quickshell.screens
        delegate: Component {
            PanelWindow {
                id: win
                required property var modelData
                screen: modelData
                anchors { top: true; bottom: true; left: true; right: true }
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "vertex-curtain"
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                mask: Region {}
                color: "transparent"
                Curtain {
                    anchors.fill: parent
                    name: root.person
                    running: root.open
                    opacity: Theme.reduceMotion && root.lifting ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: 250 } }
                    NumberAnimation on lift {
                        running: root.lifting && !Theme.reduceMotion
                        duration: 680
                        easing.type: Easing.InOutCubic
                    }
                }
            }
        }
    }

    // the build's test only (as on the lock screen): no password there
    IpcHandler {
        target: "early"
        function locked(): bool { return lock.locked && lock.secure; }
        function pass(): void { if (Quickshell.env("FACET_SMOKE") === "1") root.pass(); }
    }
}
