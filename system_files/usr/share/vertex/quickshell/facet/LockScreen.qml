import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam

// Vertex 3.0 (Niri): the lock screen. On KDE this was KDE's lock screen with the
// Ridgeline background; on Niri the shell locks the screen itself, with the same
// layout as the sign-in screen (SignInView.qml), minus the desktop switch.
// Locks with Super+L, "Lock" in the power menu, from your phone, and when the
// PC wakes from sleep (niri-lock-watch.py asks through "ipc call lock lock").
Scope {
    id: root

    property bool busy: false
    property bool failed: false
    property string message: ""
    property string pending: ""
    // your name as the sign-in screen shows it (the account's full name, e.g. "Greg")
    property string accountName: {
        var n = Quickshell.env("USER") || "";
        return n.charAt(0).toUpperCase() + n.slice(1);
    }
    readonly property string versionShort: Ui.version.split(".").slice(0, 2).join(".")
    Process {
        running: true
        command: ["getent", "passwd", Quickshell.env("USER") || ""]
        stdout: StdioCollector {
            onStreamFinished: {
                var f = text.trim().split(":");
                var g = f.length >= 5 ? f[4].split(",")[0].trim() : "";
                if (g !== "") root.accountName = g;
            }
        }
    }

    function lock() {
        if (lockObj.locked) return;
        failed = false;
        message = "";
        Ui.bigOpen = false;          // 4.1: a controller must not start games behind the lock
        Theme.onPicture = true;          // 4.3: white writing over the picture on every theme
        lockObj.locked = true;
        remember(true);
    }
    function unlock() {
        lockObj.locked = false;
        Theme.onPicture = Ui.welcomeOpen;
        remember(false);
    }
    // 4.0: Niri keeps the screen locked if the shell stops (a crash), but then nobody
    // draws the password box. A note for as long as it's locked makes the shell that
    // starts next put the lock screen back; auto-restart waits while the note is there.
    readonly property string note: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/facet/locked"
    function remember(on) {
        Quickshell.execDetached(on ? ["sh", "-c", 'mkdir -p -m 700 "${1%/*}" && : > "$1"', "sh", note] : ["rm", "-f", note]);
    }
    Process {
        running: true
        command: ["test", "-e", root.note]
        onExited: code => { if (code === 0) root.lock(); }
    }
    function tryUnlock(password) {
        if (busy) return;
        busy = true;
        failed = false;
        message = "";
        pending = password;
        if (!pam.start()) {          // 4.0: never stay stuck on "Unlocking…"
            busy = false;
            pending = "";
            failed = true;
            message = "Couldn't check the password. Try again.";
        }
    }

    PamContext {
        id: pam
        config: "vertex-lock"
        configDirectory: "/usr/share/vertex/pam"
        onResponseRequiredChanged: {
            if (responseRequired) {
                respond(root.pending);
                root.pending = "";
            }
        }
        onCompleted: result => {
            root.busy = false;
            if (result === PamResult.Success) {
                root.unlock();
            } else {
                root.failed = true;
                root.message = "That password didn't work. Try again.";
            }
        }
    }

    WlSessionLock {
        id: lockObj
        locked: false

        WlSessionLockSurface {
            id: surf
            color: Theme.ink
            SignInView {
                anchors.fill: parent
                main: surf.screen === Quickshell.screens[0]
                userName: root.accountName
                clock24: Theme.clock24
                busy: root.busy
                busyText: "Unlocking…"
                failed: root.failed
                message: root.message
                version: root.versionShort
                weather: Weather.has ? Weather.data : null
                onSubmit: password => root.tryUnlock(password)
                onShutDown: Quickshell.execDetached(["facet-power", "shutdown"])
                onRestart: Quickshell.execDetached(["facet-power", "restart"])
                onRestartWindows: Quickshell.execDetached(["facet-reboot-windows"])
            }
        }
    }

    IpcHandler {
        target: "lock"
        function lock(): void { root.lock(); }
        function open(): void { root.lock(); }
        // smoke test only: the lock screen can't be closed without a password
        function close(): void { if (Quickshell.env("FACET_SMOKE") === "1") root.unlock(); }
        function locked(): bool { return lockObj.locked; }
    }
}
