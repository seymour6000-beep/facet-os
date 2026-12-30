import QtQuick

// 4.0: one app on the taskbar (a pinned app, or an open app you haven't pinned).
//   Click: not open → open it. One window → bring it back, focus it, or (if
//   it's in front) minimise it. Several windows → the previews, to pick one.
//   Middle-click: a new window. Hover: the previews (open) or the app's name.
// An open app is a plate; several windows of it are a mark each.
IconButton {
    id: tb

    required property var entry          // { id, name, icons }
    property var taskbar: null           // the Taskbar, for previews, hints and dragging (not "bar": it would hide the id)
    property bool pinned: true
    readonly property string pinId: entry.id
    readonly property int windowCount: Windows.forPin(pinId).length
    readonly property bool isOpen: windowCount > 0 || (pinned && Apps.running[pinId] === true)
    readonly property bool inFront: Windows.hasActive(pinId)
    readonly property bool starting: Apps.launching[pinId] !== undefined

    onInFrontChanged: if (taskbar && taskbar.setFront) taskbar.setFront(tb, inFront)
    onTaskbarChanged: if (taskbar && taskbar.setFront && inFront) taskbar.setFront(tb, true)

    // Bridge: an open app is a slanted plate of lighter glass with its name on it; the one in
    // front is a plate of metal
    readonly property bool plate: isOpen
    readonly property bool named: plate && taskbar !== null && taskbar.names === true && windowCount > 0
    readonly property int plateSlot: named ? taskbar.plateW : (taskbar ? taskbar.btn : 42) + (taskbar && taskbar.tight ? 4 : 18)
    Behavior on implicitWidth { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
    iconX: named ? 26 - width / 2 + iconSize / 2 : 0
    hoverColor: "transparent"
    pressedColor: "transparent"
    under: SlantBox {
        readonly property int barH: tb.taskbar ? tb.taskbar.barH : 62
        visible: (tb.plate || tb.hovered)
        height: barH - 10                 // 2.0: keys set into the bar, not strips cut across it
        width: tb.width + slant - 4
        x: -slant / 2 + 2
        y: (tb.height - height) / 2
        color: tb.inFront ? (Theme.light ? Theme.plateLight : Theme.accentOnDark) : Qt.rgba(1, 1, 1, tb.pressed ? 0.24 : tb.hovered ? 0.18 : 0.11)
        color2: tb.inFront ? (Theme.light ? Theme.plateLight2 : Qt.darker(Theme.accentOnDark, 1.3)) : color
        edge: tb.inFront ? "transparent" : Qt.rgba(1, 1, 1, 0.10)
    }
    Text {
        visible: tb.named
        x: 26 + tb.iconSize + 11
        width: tb.width - x - 16
        anchors.verticalCenter: parent.verticalCenter
        text: tb.entry.name || ""
        textFormat: Text.PlainText
        color: tb.inFront && Theme.light ? Theme.text : Theme.plateText
        font.family: Theme.font
        font.pixelSize: Theme.barHeight >= 60 ? 20 : 18
        font.weight: tb.inFront ? Font.DemiBold : Font.Medium
        elide: Text.ElideRight
    }
    icons: entry.icons
    iconSize: (Theme.barHeight >= 60 ? 32 : Theme.barHeight < 50 ? 21 : 26)        // 4.3: with the taskbar's size
    letter: String(entry.name || "?").charAt(0)
    dot: false
    ownInk: inFront && Theme.light ? Theme.text : Theme.plateText

    onClicked: {
        if (drag.active) return;
        if (windowCount > 1 && taskbar) { taskbar.peekAt(tb, true); return; }
        if (taskbar) taskbar.peekDone();
        if (windowCount === 1 && Windows.activate(pinId)) return;
        if (pinned) Apps.open(pinId);
    }
    onMiddleClicked: { if (pinned) Apps.open(pinId); else { var e = Windows.entryFor(entry.app); if (e) Apps.launch(e); } }
    onRightClicked: if (taskbar) { taskbar.peekDone(); taskbar.menuAt(tb, Menus.pin(pinId, entry.name, pinned)); }

    // several windows: a mark for each
    Row {
        visible: tb.windowCount > 1
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 1
        spacing: 3
        Repeater {
            model: Math.min(4, tb.windowCount)      // one mark a window
            Rectangle { width: 8; height: 3; radius: 1.5; color: tb.inFront && Theme.light ? Theme.accent : Theme.plateText }
        }
    }
    // ── hover: previews (open) or the name (closed) ──
    HoverHandler {
        id: hover
        onHoveredChanged: {
            if (!tb.taskbar) return;
            if (hovered) wait.restart();
            else { wait.stop(); tb.taskbar.peekLeave(); tb.taskbar.untip(tb); }
        }
    }
    Timer {
        id: wait
        interval: 420
        onTriggered: {
            if (!hover.hovered || drag.active || Ui.menuOpen || !tb.taskbar) return;
            if (tb.windowCount > 0) tb.taskbar.peekAt(tb, false);
            else tb.taskbar.tip(tb, tb.entry.name);
        }
    }

    // ── 1.7.0: drag a pinned app sideways to move it; the others slide aside ──
    readonly property int myIndex: pinned ? Apps.pinIndex(pinId) : -1
    readonly property real slot: width
    z: drag.active ? 10 : 0
    transform: Translate {
        x: !tb.taskbar || !tb.pinned ? 0
           : drag.active ? drag.translation.x
           : (tb.taskbar.dragFrom >= 0 && tb.myIndex !== tb.taskbar.dragFrom
              && tb.myIndex >= Math.min(tb.taskbar.dragFrom, tb.taskbar.dragTo) && tb.myIndex <= Math.max(tb.taskbar.dragFrom, tb.taskbar.dragTo))
             ? (tb.taskbar.dragTo > tb.taskbar.dragFrom ? -tb.taskbar.dragW : tb.taskbar.dragW) : 0
        Behavior on x { enabled: !drag.active; NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
    }
    DragHandler {
        id: drag
        target: null
        yAxis.enabled: false
        enabled: tb.pinned && tb.taskbar !== null && !Apps.live
        onActiveChanged: {
            if (active) {
                tb.taskbar.peekDone();
                tb.taskbar.dragFrom = tb.myIndex;
                tb.taskbar.dragTo = tb.myIndex;
                tb.taskbar.dragW = tb.slot;
            } else {
                var to = tb.taskbar.dragTo;
                tb.taskbar.dragFrom = -1;
                tb.taskbar.dragTo = -1;
                Apps.movePin(tb.pinId, to);
            }
        }
        onTranslationChanged: if (active) tb.taskbar.dragTo = tb.taskbar.dropAt(tb.myIndex, translation.x)
    }

    // Alloy: a light plate runs across from left to right the instant you click, until
    // the app is up. (Other taskbar styles: a soft ring.)
    Item {
        anchors.fill: parent
        clip: true
        visible: tb.starting
        SlantBox {
            id: runner
            property real t: Theme.reduceMotion ? 0.5 : 0
            width: 54
            height: parent.height
            x: -width + t * (parent.width + width)
            color: Qt.rgba(1, 1, 1, 0.30)
            NumberAnimation on t { running: tb.starting && !Theme.reduceMotion; from: 0; to: 1; duration: 620; loops: Animation.Infinite; easing.type: Easing.InOutQuad }
        }
    }
}
