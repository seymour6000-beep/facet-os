//@ pragma UseQApplication

// Vertex OS 3.0: the sign-in screen (the Vertex 2 design, now possible because
// KDE's sign-in program is gone). Runs under greetd inside a small Niri of its
// own (niri.kdl next to this file), as the greeter account, with no access to
// anyone's files.
//
// Layout (from the approved design, docs/v2/screens/01-signin.jpg): big clock
// and date with Amherst's weather at the top, the Prism card with your initial,
// name and password in the middle, the Vertex mark and version bottom-left, and
// network, power and "Restart into Windows" bottom-right.
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Greetd

ShellRoot {
    id: shell

    // ------------------------------------------------------------ accounts
    property var users: []           // [{ user, name }]
    property int userIndex: 0
    readonly property var current: users.length > 0 ? users[Math.min(userIndex, users.length - 1)] : ({ user: "", name: "" })
    property string desktop: "vertex"   // "vertex" (Niri) or "kde"
    property string version: ""
    property string message: ""
    property bool busy: false
    property bool failed: false
    property var weather: null

    readonly property string stateDir: "/var/lib/vertex-greeter"

    FileView {
        path: "/etc/passwd"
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
    FileView {
        path: "/usr/share/facet/version"
        onLoaded: {
            var v = text().trim().split(".");
            shell.version = v.length >= 2 ? v[0] + "." + v[1] : text().trim();
        }
    }

    // Amherst's weather, from the same facet-weather as the taskbar (its own
    // small cache in /var/lib/vertex-greeter, so it works before anyone signs in).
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

    // ------------------------------------------------------------ greetd
    function signIn(password) {
        if (busy || current.user === "") return;
        busy = true;
        failed = false;
        message = "";
        pending = password;
        Greetd.createSession(current.user);
    }
    property string pending: ""

    Connections {
        target: Greetd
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
            saveUser.running = true;
            Greetd.launch(["/usr/libexec/facet/start-session", shell.desktop], [], false);
        }
        function onLaunched() {
            // greetd starts your desktop once this sign-in screen has closed.
            Quickshell.execDetached(["niri", "msg", "action", "quit", "--skip-confirmation"]);
        }
    }
    Process {
        id: saveUser
        command: ["sh", "-c", "printf '%s\\n' \"$1\" > /var/lib/vertex-greeter/last-user", "sh", shell.current.user]
    }
    Process { id: windowsProc; command: ["pkexec", "/usr/libexec/facet/restart-windows"] }
    Process { id: powerProc; command: ["systemctl", "poweroff"] }
    Process { id: restartProc; command: ["systemctl", "reboot"] }

    // ------------------------------------------------------------ the screen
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
                // only the main (first) screen takes the keyboard
                WlrLayershell.keyboardFocus: modelData === Quickshell.screens[0] ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
                color: Theme.ink

                readonly property real s: Math.max(0.5, height / 1440)
                readonly property bool main: modelData === Quickshell.screens[0]

                Image {
                    anchors.fill: parent
                    source: "file:///usr/share/wallpapers/VertexRidgeline/contents/images/"
                        + (win.width / Math.max(1, win.height) > 2.1 ? "3440x1440"
                           : (win.height > 1800 ? "3840x2160" : (win.height > 1200 ? "2560x1440" : "1920x1080"))) + ".jpg"
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(win.width, win.height)
                    asynchronous: true
                    smooth: true
                    opacity: status === Image.Ready ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Theme.motionSlow; easing.type: Easing.OutCubic } }
                }

                // clock
                Text {
                    id: clock
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 225 * win.s
                    text: Qt.formatTime(now.date, "h:mm")
                    color: "#f4f6ff"
                    font.family: Theme.font
                    font.weight: Font.Light
                    font.pixelSize: 222 * win.s
                    SystemClock { id: now; precision: SystemClock.Minutes }
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: clock.y + clock.height + 6 * win.s
                    spacing: 10 * win.s
                    Text {
                        text: Qt.formatDate(now.date, "dddd, MMMM d")
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 31 * win.s
                    }
                    Text {
                        visible: shell.weather !== null
                        text: "·"
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 31 * win.s
                    }
                    Text {
                        visible: shell.weather !== null
                        text: shell.weather ? (shell.weather.current.temp + "° " + shell.weather.place) : ""
                        color: "#e6ebff"
                        font.family: Theme.font
                        font.pixelSize: 31 * win.s
                    }
                }

                // the sign-in card
                Prism {
                    id: card
                    visible: win.main
                    width: 600 * win.s
                    height: 320 * win.s
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 763 * win.s
                    strong: true
                    cut: 22 * win.s

                    Column {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 40 * win.s
                        spacing: 0

                        // your initial, in a small cut-corner tile
                        Item {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 96 * win.s
                            height: 96 * win.s
                            Canvas {
                                anchors.fill: parent
                                onPaint: {
                                    var c = getContext("2d"), w = width, h = height, k = 18 * win.s;
                                    c.reset();
                                    var g = c.createLinearGradient(0, 0, w, h);
                                    g.addColorStop(0, "#2a3a8f");
                                    g.addColorStop(1, "#2d1b6b");
                                    c.fillStyle = g;
                                    c.beginPath();
                                    c.moveTo(k, 0); c.lineTo(w, 0); c.lineTo(w, h - k);
                                    c.lineTo(w - k, h); c.lineTo(0, h); c.lineTo(0, k); c.closePath();
                                    c.fill();
                                }
                            }
                            Text {
                                anchors.centerIn: parent
                                text: (shell.current.name || "?").charAt(0).toUpperCase()
                                color: "#f4f6ff"
                                font.family: Theme.font
                                font.weight: Font.DemiBold
                                font.pixelSize: 40 * win.s
                            }
                            MouseArea {    // more than one account: click to switch
                                anchors.fill: parent
                                enabled: shell.users.length > 1 && !shell.busy
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: { shell.userIndex = (shell.userIndex + 1) % shell.users.length; pw.text = ""; shell.message = ""; }
                            }
                        }
                        Item { width: 1; height: 18 * win.s }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: shell.current.name
                            color: "#f4f6ff"
                            font.family: Theme.font
                            font.weight: Font.DemiBold
                            font.pixelSize: 30 * win.s
                        }
                        Item { width: 1; height: 26 * win.s }

                        // password box with the arrow button
                        Rectangle {
                            id: box
                            width: 500 * win.s
                            height: 60 * win.s
                            color: Qt.rgba(1, 1, 1, 0.06)
                            border.width: pw.activeFocus ? 1 : 0
                            border.color: shell.failed ? Theme.bad : Theme.edgeLit

                            TextInput {
                                id: pw
                                anchors.left: parent.left
                                anchors.right: go.left
                                anchors.leftMargin: 22 * win.s
                                anchors.rightMargin: 12 * win.s
                                anchors.verticalCenter: parent.verticalCenter
                                echoMode: TextInput.Password
                                passwordCharacter: "•"
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 22 * win.s
                                font.letterSpacing: 6 * win.s
                                focus: win.main
                                enabled: !shell.busy
                                selectByMouse: false
                                onAccepted: { shell.signIn(text); text = ""; }
                                onTextChanged: if (text !== "") shell.failed = false
                                Component.onCompleted: if (win.main) forceActiveFocus()
                            }
                            Text {
                                anchors.left: pw.left
                                anchors.verticalCenter: parent.verticalCenter
                                visible: pw.text === "" && !shell.busy
                                text: "Password"
                                color: Theme.faint
                                font.family: Theme.font
                                font.pixelSize: 20 * win.s
                            }
                            Rectangle {
                                id: go
                                anchors.right: parent.right
                                anchors.rightMargin: 10 * win.s
                                anchors.verticalCenter: parent.verticalCenter
                                width: 44 * win.s
                                height: 44 * win.s
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0; color: Theme.accent }
                                    GradientStop { position: 1; color: Theme.accent2 }
                                }
                                opacity: shell.busy ? 0.5 : 1
                                Icon {
                                    anchors.centerIn: parent
                                    facet: "chevron-right"
                                    size: 20 * win.s
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: { shell.signIn(pw.text); pw.text = ""; }
                                }
                            }
                        }
                        Item { width: 1; height: 12 * win.s }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: shell.busy ? "Signing in…" : shell.message
                            color: shell.failed ? "#fca5a5" : Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 17 * win.s
                        }
                    }
                }

                // bottom-left: the Vertex mark and version (click the version to
                // pick the desktop: Vertex, or Vertex on KDE as a safety net)
                Row {
                    visible: win.main
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 62 * win.s
                    anchors.bottomMargin: 50 * win.s
                    spacing: 14 * win.s
                    FacetLogo {
                        width: 38 * win.s
                        height: 38 * win.s
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Vertex"
                        color: "#f4f6ff"
                        font.family: Theme.font
                        font.weight: Font.DemiBold
                        font.pixelSize: 24 * win.s
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: shell.version + (shell.desktop === "kde" ? "  ·  on KDE" : "")
                        color: shell.desktop === "kde" ? Theme.warn : Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 19 * win.s
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -10
                            onClicked: shell.desktop = shell.desktop === "kde" ? "vertex" : "kde"
                        }
                    }
                }

                // bottom-right: network, power, Restart into Windows
                Row {
                    visible: win.main
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.rightMargin: 60 * win.s
                    anchors.bottomMargin: 50 * win.s
                    spacing: 30 * win.s

                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        facet: "wired"
                        size: 22 * win.s
                        tint: Theme.dim
                    }
                    Item {
                        width: 24 * win.s
                        height: 24 * win.s
                        anchors.verticalCenter: parent.verticalCenter
                        Icon { anchors.centerIn: parent; facet: "power"; size: 22 * win.s; tint: Theme.dim }
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -10
                            cursorShape: Qt.PointingHandCursor
                            onClicked: powerMenu.visible = !powerMenu.visible
                        }
                        // Shut down / Restart
                        Prism {
                            id: powerMenu
                            visible: false
                            strong: true
                            cut: 10 * win.s
                            width: 220 * win.s
                            height: 112 * win.s
                            anchors.bottom: parent.top
                            anchors.bottomMargin: 18 * win.s
                            anchors.right: parent.right
                            Column {
                                anchors.fill: parent
                                anchors.margins: 8 * win.s
                                Repeater {
                                    model: [["Shut down", "power"], ["Restart", "restart"]]
                                    delegate: Rectangle {
                                        required property var modelData
                                        width: parent.width
                                        height: 48 * win.s
                                        color: ma.containsMouse ? Theme.hover : "transparent"
                                        Row {
                                            anchors.verticalCenter: parent.verticalCenter
                                            x: 14 * win.s
                                            spacing: 12 * win.s
                                            Icon { facet: modelData[1]; size: 18 * win.s; anchors.verticalCenter: parent.verticalCenter }
                                            Text { text: modelData[0]; color: Theme.text; font.family: Theme.font; font.pixelSize: 18 * win.s; anchors.verticalCenter: parent.verticalCenter }
                                        }
                                        MouseArea {
                                            id: ma
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            onClicked: (modelData[1] === "power" ? powerProc : restartProc).running = true
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Item {
                        anchors.verticalCenter: parent.verticalCenter
                        width: wrow.width
                        height: wrow.height
                      Row {
                        id: wrow
                        spacing: 10 * win.s
                        Icon { facet: "windows"; size: 20 * win.s; tint: Theme.dim; anchors.verticalCenter: parent.verticalCenter }
                        Text {
                            text: "Restart into Windows"
                            color: wma.containsMouse ? Theme.text : Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 19 * win.s
                            anchors.verticalCenter: parent.verticalCenter
                        }
                      }
                        MouseArea {
                            id: wma
                            anchors.fill: parent
                            anchors.margins: -8
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: windowsProc.running = true
                        }
                    }
                }
            }
        }
    }
}
