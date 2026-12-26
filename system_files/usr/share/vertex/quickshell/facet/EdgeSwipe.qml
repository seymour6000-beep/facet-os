import QtQuick
import Quickshell
import Quickshell.Wayland

// 6.3: in tablet mode, swipe in from the left edge for all your windows and from the right
// edge for the control deck. (Swiping up on the taskbar opens Start: Taskbar.qml.)
Scope {
    id: root
    required property var screen
    component Edge: PanelWindow {
        id: edge
        property bool fromRight: false
        signal swiped()
        screen: root.screen
        visible: Theme.touchSwipe
        anchors {
            top: true
            bottom: true
            left: !edge.fromRight
            right: edge.fromRight
        }
        implicitWidth: 14
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "vertex-edge"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        MultiPointTouchArea {
            anchors.fill: parent
            mouseEnabled: false
            maximumTouchPoints: 1
            property bool done: false
            onPressed: done = false
            onUpdated: points => {
                var p = points[0], dx = edge.fromRight ? p.startX - p.x : p.x - p.startX;
                if (!done && dx > 50 && Math.abs(p.y - p.startY) < dx) { done = true; edge.swiped(); }
            }
        }
    }
    Edge { onSwiped: Quickshell.execDetached(["niri", "msg", "action", "toggle-overview"]) }
    Edge { fromRight: true; onSwiped: if (!Ui.deckOpen) Ui.toggleDeck() }
}
