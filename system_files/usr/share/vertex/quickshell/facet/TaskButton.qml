import QtQuick
import QtQuick.Shapes

// 4.0: one app on the taskbar (a pinned app, or an open app you haven't pinned).
//   Click: not open → open it. One window → bring it back, focus it, or (if
//   it's in front) minimise it. Several windows → the previews, to pick one.
//   Middle-click: a new window. Hover: the previews (open) or the app's name.
// Open apps get the Alloy chevron underneath; the app in front gets a lit
// underline that slides out, and several windows a second, fainter chevron.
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

    readonly property bool halo: Theme.taskbarStyle === "halo"       // 5.0: the bar's own line marks the app in front
    onInFrontChanged: if (taskbar && taskbar.setFront) taskbar.setFront(tb, inFront)
    onTaskbarChanged: if (taskbar && taskbar.setFront && inFront) taskbar.setFront(tb, true)

    // Bridge: an open app is a slanted plate of lighter glass with its name on it; the one in
    // front is a plate of metal
    readonly property bool plate: halo && isOpen
    readonly property bool named: plate && taskbar !== null && taskbar.names === true && windowCount > 0
    readonly property int plateSlot: named ? taskbar.plateW : (taskbar ? taskbar.btn : 42) + (taskbar && taskbar.tight ? 4 : 18)
    Behavior on implicitWidth { enabled: tb.halo; NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
    iconX: named ? 26 - width / 2 + iconSize / 2 : 0
    hoverColor: halo ? "transparent" : Theme.hover
    pressedColor: halo ? "transparent" : Theme.pressed
    under: SlantBox {
        readonly property int barH: tb.taskbar ? tb.taskbar.barH : 62
        visible: tb.halo && (tb.plate || tb.hovered)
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
    iconSize: halo ? (Theme.barHeight >= 60 ? 32 : Theme.barHeight < 50 ? 21 : 26) : Theme.barHeight >= 60 ? 38 : Theme.barHeight < 50 ? 23 : 29        // 4.3: with the taskbar's size
    letter: String(entry.name || "?").charAt(0)
    dot: false
    active: inFront && !halo
    ownInk: !halo ? "transparent" : inFront && Theme.light ? Theme.text : Theme.plateText

    onClicked: {
        if (drag.active) return;
        if (windowCount > 1 && taskbar) { taskbar.peekAt(tb, true); return; }
        if (taskbar) taskbar.peekDone();
        if (windowCount === 1 && Windows.activate(pinId)) return;
        if (pinned) Apps.open(pinId);
    }
    onMiddleClicked: { if (pinned) Apps.open(pinId); else { var e = Windows.entryFor(entry.app); if (e) Apps.launch(e); } }
    onRightClicked: if (taskbar) { taskbar.peekDone(); taskbar.menuAt(tb, Menus.pin(pinId, entry.name, pinned)); }

    // ── open / in front indicators ──
    Shape {
        visible: tb.isOpen && !tb.halo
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
        visible: tb.windowCount > 1 && !tb.inFront && !tb.halo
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
    // several windows: a mark for each
    Row {
        visible: tb.halo && tb.windowCount > 1
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 1
        spacing: 3
        Repeater {
            model: Math.min(4, tb.windowCount)      // one mark a window
            Rectangle { width: 8; height: 3; radius: 1.5; color: tb.inFront && Theme.light ? Theme.accent : Theme.plateText }
        }
    }
    // in front: a lit blue-to-violet underline that slides out from the middle
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 1
        visible: !tb.halo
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
        visible: !tb.halo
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
    readonly property real slot: width + (halo ? 0 : 4)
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
        visible: tb.halo && tb.starting
        SlantBox {
            id: runner
            property real t: Theme.reduceMotion ? 0.5 : 0
            width: 54
            height: parent.height
            x: -width + t * (parent.width + width)
            color: Qt.rgba(1, 1, 1, 0.30)
            NumberAnimation on t { running: tb.halo && tb.starting && !Theme.reduceMotion; from: 0; to: 1; duration: 620; loops: Animation.Infinite; easing.type: Easing.InOutQuad }
        }
    }
    Rectangle {
        visible: !tb.halo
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
            running: tb.starting && !tb.halo && !Theme.reduceMotion
            loops: Animation.Infinite
            NumberAnimation { from: 0.4; to: 1; duration: 420; easing.type: Easing.InOutSine }
            NumberAnimation { from: 1; to: 0.4; duration: 420; easing.type: Easing.InOutSine }
        }
    }
}
