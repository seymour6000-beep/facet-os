//@ pragma UseQApplication

// Alloy OS 3.0: the sign-in screen (the Alloy 2 design, now possible because
// KDE's sign-in program is gone). Runs under greetd inside a small Niri of its
// own (niri.kdl next to this file), as the greeter account, with no access to
// anyone's files. The layout itself is SignInView.qml (shared with the lock
// screen; build.sh copies it and the shell's look files here).
//
// VERTEX_GREETER_TEST=1: no greetd (screenshots in the trial build).
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Greetd

ShellRoot {
    id: shell

    property var users: []           // [{ user, name }]
    property int userIndex: 0
    readonly property var current: users.length > 0 ? users[Math.min(userIndex, users.length - 1)] : ({ user: "", name: "" })
    property string desktop: "vertex"   // "vertex" (Niri) or "kde"
    property string version: ""
    property string message: ""
    property bool busy: false
    property bool failed: false
    property var weather: null
    property string pending: ""
    property bool up: false                  // the sheet has drawn back from the start-up screen
    property bool leaving: false             // signed in: it slides out again
    readonly property bool testMode: Quickshell.env("VERTEX_GREETER_TEST") === "1"
    readonly property string stateDir: Quickshell.env("VERTEX_GREETER_STATE") || "/var/lib/vertex-greeter"

    FileView {
        path: Quickshell.env("VERTEX_GREETER_PASSWD") || "/etc/passwd"
        onLoaded: {
            var out = [];
            var lines = text().split("\n");
            for (var i = 0; i < lines.length; i++) {
                var f = lines[i].split(":");
                if (f.length < 7) continue;
                var uid = parseInt(f[2]);
                if (!(uid >= 1000 && uid < 60000)) continue;
                if (/nologin|false$/.test(f[6])) continue;
                var gecos = (f[4] || "").split(",")[0].trim();
                out.push({ user: f[0], name: gecos || f[0] });
            }
            shell.users = out;
            lastUser.reload();
        }
    }
    FileView {
        id: lastUser
        path: shell.stateDir + "/last-user"
        onLoaded: {
            var u = text().trim();
            for (var i = 0; i < shell.users.length; i++)
                if (shell.users[i].user === u) shell.userIndex = i;
        }
    }
    // 3.6.0: the chosen account's accent colour (each account shares it in
    // /var/lib/vertex/accent/<name> when it's picked in Settings)
    FileView {
        path: shell.current ? (Quickshell.env("VERTEX_GREETER_ACCENTS") || "/var/lib/vertex/accent") + "/" + shell.current.user : ""
        onLoaded: {
            var n = text().trim();
            Theme.accentOverride = Theme.accentOrder.indexOf(n) >= 0 ? n : "farsun";
        }
        onLoadFailed: Theme.accentOverride = "farsun"
    }
    // 1.1.1: and its theme, so the metal here is the metal of the desktop that opens
    property string theme: "farsun"
    onThemeChanged: Theme.themeName = theme
    Connections { target: Theme; function onThemeNameChanged() { if (Theme.themeName !== shell.theme) Theme.themeName = shell.theme; } }
    FileView {
        path: shell.current.user !== "" ? (Quickshell.env("VERTEX_GREETER_ACCENTS") || "/var/lib/vertex/accent") + "/" + shell.current.user + ".theme" : ""
        printErrors: false
        onLoaded: { var n = text().trim(); shell.theme = Theme.themeOrder.indexOf(n) >= 0 ? n : "farsun"; }
        onLoadFailed: shell.theme = "farsun"
    }
    // 3.5: and its picture, if it has one (account.py puts it there)
    property string face: ""
    FileView {
        path: shell.current.user !== "" ? (Quickshell.env("VERTEX_GREETER_ACCENTS") || "/var/lib/vertex/accent") + "/" + shell.current.user + ".face.jpg" : ""
        printErrors: false
        onPathChanged: shell.face = ""
        onLoaded: shell.face = "file://" + path
        onLoadFailed: shell.face = ""
    }
    Timer { interval: 350; running: true; onTriggered: shell.up = true }
    FileView {
        path: "/usr/share/facet/version"
        onLoaded: {
            var v = text().trim().split(".");
            shell.version = v.length >= 2 ? (v[0] === "0" ? v.join(".") : v[0] + "." + v[1]) : text().trim();
        }
    }

    // Amherst's weather from the same facet-weather as the taskbar (its own
    // small cache, so it works before anyone signs in).
    Process {
        id: weatherProc
        command: ["facet-weather", "now"]
        environment: ({ HOME: shell.stateDir, XDG_CONFIG_HOME: shell.stateDir + "/config", XDG_CACHE_HOME: shell.stateDir + "/cache" })
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var d = JSON.parse(text);
                    if (d && d.ok) shell.weather = d;
                } catch (e) {}
            }
        }
    }
    Timer {
        interval: 15 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: weatherProc.running = true
    }

    function signIn(password) {
        if (busy || current.user === "" || testMode) return;
        busy = true;
        failed = false;
        message = "";
        pending = password;
        Greetd.createSession(current.user);
    }

    Connections {
        target: shell.testMode ? null : Greetd
        function onAuthMessage(text, error, responseRequired, echoResponse) {
            if (responseRequired) {
                Greetd.respond(shell.pending);
                shell.pending = "";
            } else if (error) {
                shell.message = text;
            }
        }
        function onAuthFailure(text) {
            shell.busy = false;
            shell.failed = true;
            shell.message = "That password didn't work. Try again.";
            Greetd.cancelSession();
        }
        function onError(text) {
            shell.busy = false;
            shell.failed = true;
            shell.message = "Couldn't sign in right now. Try again.";
            Greetd.cancelSession();
        }
        function onReadyToLaunch() {
            shell.leaving = true;
            Quickshell.execDetached(["logger", "-t", "alloy-signin", "password"]);
            saveUser.running = true;
            Greetd.launch(["/usr/libexec/facet/start-session", shell.desktop], [], false);
        }
        function onLaunched() {
            // greetd starts your desktop once this sign-in screen has closed: after the
            // sheet has covered the screen (greetd itself waits up to 5 seconds)
            closing.start();
        }
    }
    Timer {
        id: closing
        interval: 560
        onTriggered: {
            Quickshell.execDetached(["logger", "-t", "alloy-signin", "closing"]);
            Quickshell.execDetached(["niri", "msg", "action", "quit", "--skip-confirmation"]);
        }
    }
    Process {
        id: saveUser
        command: ["sh", "-c", "printf '%s\\n' \"$1\" > \"$2/last-user\"", "sh", shell.current.user, shell.stateDir]
    }

    Variants {
        model: Quickshell.screens
        delegate: Component {
            PanelWindow {
                id: win
                required property var modelData
                screen: modelData
                anchors { top: true; bottom: true; left: true; right: true }
                exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.namespace: "vertex-greeter"
                WlrLayershell.keyboardFocus: modelData === Quickshell.screens[0] ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
                color: Theme.ink

                SignInView {
                    id: view
                    anchors.fill: parent
                    main: win.modelData === Quickshell.screens[0]
                    userName: shell.current.name
                    face: shell.face
                    canSwitchUser: shell.users.length > 1
                    busy: shell.busy
                    failed: shell.failed
                    message: shell.message
                    version: shell.version
                    weather: shell.weather
                    desktopNote: shell.desktop === "kde" ? "on KDE" : ""
                    onSubmit: password => shell.signIn(password)
                    onSwitchUser: { shell.userIndex = (shell.userIndex + 1) % shell.users.length; shell.message = ""; shell.failed = false; }
                    onVersionClicked: shell.desktop = shell.desktop === "kde" ? "vertex" : "kde"
                    onShutDown: Quickshell.execDetached(["systemctl", "poweroff"])
                    onRestart: Quickshell.execDetached(["systemctl", "reboot"])
                    onRestartWindows: Quickshell.execDetached(["pkexec", "/usr/libexec/facet/restart-windows"])
                }
                Curtain {
                    anchors.fill: parent
                    name: shell.leaving ? shell.current.name : ""
                    greeting: shell.leaving
                    cover: shell.leaving || !shell.up ? 1 : 0
                    Behavior on cover { NumberAnimation { duration: 520; easing.type: Easing.InOutCubic } }
                }
            }
        }
    }
}
