import QtQuick
import QtQuick.Shapes

// 4.0: one app on the taskbar (a pinned app, or an open app you haven't pinned).
//   Click: not open → open it. One window → bring it back, focus it, or (if
//   it's in front) minimise it. Several windows → the previews, to pick one.
//   Middle-click: a new window. Hover: the previews (open) or the app's name.
// Open apps get the Vertex chevron underneath; the app in front gets a lit
// underline that slides out, and several windows a second, fainter chevron.
IconButton {
    id: tb

    required property var entry          // { id, name, icons }
    property var bar: null               // the Taskbar, for previews, hints and dragging
    property bool pinned: true
    readonly property string pinId: entry.id
    readonly property int windowCount: Windows.forPin(pinId).length
    readonly property bool isOpen: windowCount > 0 || (pinned && Apps.running[pinId] === true)
    readonly property bool inFront: Windows.hasActive(pinId)
    readonly property bool starting: Apps.launching[pinId] !== undefined

    icons: entry.icons
    iconSize: 26
    letter: String(entry.name || "?").charAt(0)
    dot: false
    active: inFront

    onClicked: {
        if (drag.active) return;
        if (bar) bar.peekDone();
        if (windowCount > 1 && bar) { bar.peekAt(tb, true); return; }
        if (windowCount === 1 && Windows.activate(pinId)) return;
        if (pinned) Apps.open(pinId);
    }
    onMiddleClicked: { if (pinned) Apps.open(pinId); else if (entry.entry) Apps.launch(entry); }
    onRightClicked: if (bar) { bar.peekDone(); bar.menuAt(tb, Menus.pin(pinId, entry.name, pinned)); }

    // ── open / in front indicators ──
    Shape {
        visible: tb.isOpen
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 1
        width: 10
        height: 5
        antialiasing: true
        opacity: tb.inFront ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
        ShapePath {
            strokeWidth: 1.6
            strokeColor: Theme.accent
            fillColor: "transparent"
            PathPolyline { path: [Qt.point(1, 1), Qt.point(5, 4.2), Qt.point(9, 1)] }
        }
    }
    // several windows: a second, fainter chevron just above
    Shape {
        visible: tb.windowCount > 1 && !tb.inFront
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4
        width: 10
        height: 5
        antialiasing: true
        opacity: 0.45
        ShapePath {
            strokeWidth: 1.4
            strokeColor: Theme.accent2
            fillColor: "transparent"
            PathPolyline { path: [Qt.point(1, 1), Qt.point(5, 4.2), Qt.point(9, 1)] }
        }
    }
    // in front: a lit blue-to-violet underline that slides out from the middle
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 1
        height: 3
        radius: 1.5
        width: tb.inFront ? (tb.windowCount > 1 ? 22 : 16) : 0
        opacity: tb.inFront ? 1 : 0
        Behavior on width { NumberAnimation { duration: Theme.motionNormal; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Theme.accentLight }
            GradientStop { position: 1.0; color: Theme.accent2 }
        }
    }
    // a soft glow behind the app in front
    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        radius: tb.radius
        z: -1
        opacity: tb.inFront ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.motionNormal } }
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.lit(0.0) }
            GradientStop { position: 1.0; color: Theme.lit(0.12) }
        }
    }

    // ── hover: previews (open) or the name (closed) ──
    HoverHandler {
        id: hover
        onHoveredChanged: {
            if (!tb.bar) return;
            if (hovered) wait.restart();
            else { wait.stop(); tb.bar.peekLeave(); tb.bar.untip(tb); }
        }
    }
    Timer {
        id: wait
        interval: 420
        onTriggered: {
            if (!hover.hovered || drag.active || Ui.menuOpen || !tb.bar) return;
            if (tb.windowCount > 0) tb.bar.peekAt(tb, false);
            else tb.bar.tip(tb, tb.entry.name);
        }
    }

    // ── 1.7.0: drag a pinned app sideways to move it; the others slide aside ──
    readonly property int myIndex: pinned ? Apps.pinIndex(pinId) : -1
    readonly property real slot: width + 4
    z: drag.active ? 10 : 0
    transform: Translate {
        x: !tb.bar || !tb.pinned ? 0
           : drag.active ? drag.translation.x
           : (tb.bar.dragFrom >= 0 && tb.myIndex !== tb.bar.dragFrom
              && tb.myIndex >= Math.min(tb.bar.dragFrom, tb.bar.dragTo) && tb.myIndex <= Math.max(tb.bar.dragFrom, tb.bar.dragTo))
             ? (tb.bar.dragTo > tb.bar.dragFrom ? -tb.slot : tb.slot) : 0
        Behavior on x { enabled: !drag.active; NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
    }
    DragHandler {
        id: drag
        target: null
        yAxis.enabled: false
        enabled: tb.pinned && tb.bar !== null && !Apps.live
        onActiveChanged: {
            if (active) {
                tb.bar.peekDone();
                tb.bar.dragFrom = tb.myIndex;
                tb.bar.dragTo = tb.myIndex;
            } else {
                var to = tb.bar.dragTo;
                tb.bar.dragFrom = -1;
                tb.bar.dragTo = -1;
                Apps.movePin(tb.pinId, to);
            }
        }
        onTranslationChanged: if (active) tb.bar.dragTo = Math.max(0, Math.min(Apps.orderedPins.length - 1,
                                                    tb.myIndex + Math.round(translation.x / tb.slot)))
    }

    // Quick feedback (1.2.3): the icon grows a touch and a soft ring breathes
    // behind it the instant you click, until the app is up.
    scale: starting ? 1.1 : 1
    Behavior on scale { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutBack } }
    Rectangle {
        property real pulse: 0.4
        anchors.fill: parent
        anchors.margins: 1
        radius: tb.radius
        border.width: 1.5
        border.color: Theme.accent
        opacity: tb.starting ? pulse : 0
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.lit(0.14) }
            GradientStop { position: 1.0; color: Theme.lit2(0.08) }
        }
        SequentialAnimation on pulse {
            running: tb.starting && !Theme.reduceMotion
            loops: Animation.Infinite
            NumberAnimation { from: 0.4; to: 1; duration: 420; easing.type: Easing.InOutSine }
            NumberAnimation { from: 1; to: 0.4; duration: 420; easing.type: Easing.InOutSine }
        }
    }
}
