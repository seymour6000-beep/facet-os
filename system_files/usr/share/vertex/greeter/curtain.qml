//@ pragma UseQApplication

// The first thing on the screen after you sign in (see Curtain.qml): it's small, so it's up
// long before the desktop is, and it slides away when the desktop says it's ready
// (facet/shell-ready, written by shell-ready). It never takes the keyboard or a click, and it
// goes by itself after a while even if nothing ever says so.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root
    property bool ready: false
    property bool settled: false             // up long enough not to be a flash
    readonly property bool go: ready && settled
    property bool waited: false              // (no theme file: you never picked one)
    readonly property bool dressed: waited || Theme.themeFile.loaded      // never a flash of another theme's metal
    Timer { interval: 200; running: true; onTriggered: root.waited = true }
    onDressedChanged: Quickshell.execDetached(["logger", "-t", "alloy-signin", "sheet"])

    FileView {
        id: note
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/facet/shell-ready"
        printErrors: false
        onLoaded: root.ready = true
    }
    Timer { interval: 100; repeat: true; running: !root.ready; onTriggered: note.reload() }
    Timer { interval: 500; running: true; onTriggered: root.settled = true }
    Timer { interval: 12000; running: true; onTriggered: root.ready = true }
    Timer { interval: Theme.reduceMotion ? 350 : 900; running: root.go; onTriggered: Qt.quit() }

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
                WlrLayershell.namespace: "vertex-curtain"
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
                mask: Region {}
                color: "transparent"
                Curtain {
                    id: sheet
                    anchors.fill: parent
                    visible: root.dressed && lift < 1
                    name: Quickshell.env("ALLOY_NAME") || ""
                    opacity: Theme.reduceMotion && root.go ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: 250 } }
                    NumberAnimation on lift {
                        running: root.go && !Theme.reduceMotion
                        from: 0; to: 1
                        duration: 760
                        easing.type: Easing.InOutCubic
                    }
                }
            }
        }
    }
}
