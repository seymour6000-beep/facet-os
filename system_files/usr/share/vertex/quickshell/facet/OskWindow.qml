import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// 6.3: the on-screen keyboard at the bottom of the screen. It comes up by itself when a text
// field is waiting (tablet mode, or always: Settings > Touch & tablet), and by hand from the
// taskbar. vertex-osk (build_files/vertex-osk) tells it about text fields and types.
Scope {
    id: root
    property bool field: false               // a text field has the cursor
    property bool put: false                 // you closed it: stays closed until the next field
    readonly property bool open: Ui.oskWanted || (Theme.touchKeys && field && !put)
    onFieldChanged: put = false
    onOpenChanged: Ui.oskHeight = open ? win.implicitHeight : 0
    function hide() { Ui.oskWanted = false; put = true; }
    function write(l) { if (helper.running) helper.write(l + "\n"); }

    Process {
        id: helper
        running: Theme.touch || Ui.oskWanted
        command: ["/usr/libexec/vertex-osk"]
        stdinEnabled: true
        onExited: { root.field = false; if (running) return; if (Theme.touch || Ui.oskWanted) back.restart(); }
        stdout: SplitParser {
            onRead: l => {
                if (l.startsWith("on ")) {
                    var kind = parseInt(l.slice(3));
                    keys.page = kind === 2 || kind === 3 || kind === 4 || kind === 9 ? "123" : "abc";      // digits, numbers, phone numbers, PINs
                    root.field = true;
                } else if (l === "off" || l === "alone") root.field = false;
            }
        }
    }
    Timer { id: back; interval: 5000; onTriggered: helper.running = Qt.binding(() => Theme.touch || Ui.oskWanted) }

    PanelWindow {
        id: win
        visible: root.open
        readonly property int tall: win.screen ? win.screen.height : 800
        readonly property int wide: win.screen ? win.screen.width : 1280
        anchors {
            bottom: true
            left: true
            right: true
        }
        implicitHeight: Math.round(Math.max(220, Math.min(380, win.tall * (win.tall > win.wide ? 0.3 : 0.42))))
        onImplicitHeightChanged: if (root.open) Ui.oskHeight = implicitHeight
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: implicitHeight        // apps move up; the taskbar steps aside meanwhile
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "vertex-keyboard"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Rectangle {
            anchors.fill: parent
            color: Theme.solid
            HaloLine { y: 0; width: parent.width }
            Osk {
                id: keys
                anchors.fill: parent
                anchors.margins: 6
                onTyped: t => root.write("t " + t)
                onPressed: (mods, code) => root.write(mods ? "c " + mods + " " + code : "k " + code)
                onClosed: root.hide()
            }
        }
    }
    IpcHandler {
        target: "keyboard"
        function toggle(): void { if (root.open) root.hide(); else Ui.oskWanted = true; }
        function open(): bool { return root.open; }
        function field(): bool { return root.field; }
        // smoke test only
        function type(text: string): void { if (Quickshell.env("FACET_SMOKE") === "1") root.write("t " + text); }
    }
}
