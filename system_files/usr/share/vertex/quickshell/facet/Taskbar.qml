import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.SystemTray
import QtQuick.Effects

// Sunholm's taskbar: dark glass under the line of light (BarBridge.qml).
//   left:  Start, then your pinned and open apps (each open one is a plate) and the desktops
//   the clock, in the line's curve: left, middle or right (BridgeBlock.qml)
//   right: the song, tray, phone, storm warnings, status (opens Quick controls), volume, power
PanelWindow {
    id: bar
    visible: Ui.oskHeight === 0          // 6.3: the on-screen keyboard takes its place

    anchors {
        bottom: true
        left: true
        right: true
    }
    // Same height as 1.x so menus/flyouts that line up above the taskbar
    // (Theme.barHeight + Theme.gap) sit just above it.
    readonly property int barH: Theme.barHeight + Theme.gap
    // 2.4: room above the bar for the clock's block to stand in. Windows still end at the
    // bar, and clicks beside the block go through.
    readonly property int headroom: !narrow && !Theme.tablet && lined ? 46 : 0
    implicitHeight: barH + headroom
    // Auto-hide (1.1.2): no reserved space, so windows and games use the full height.
    exclusiveZone: Ui.taskbarAutoHide ? 0 : barH
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "facet-taskbar"

    // When hidden, only a thin strip along the bottom edge reacts (to bring it back);
    // everything else passes clicks straight through to the window underneath.
    mask: Region { item: bar.shown ? panel : edge; Region { x: block.x; y: bar.shown ? bar.implicitHeight - block.height : 0; width: bar.shown ? block.width : 0; height: bar.shown ? block.height : 0 } }
    BackgroundEffect.blurRegion: !Theme.glass || !bar.shown || look === "solid" || look === "glow" ? null : floats ? platesGlass : barGlass
    // (in numbers: a Region doesn't notice when what its item is in has moved)
    Region { id: barGlass; y: bar.headroom; width: bar.width; height: bar.barH }
    component PlateGlass: Region {
        property int n: 0
        readonly property var at: bar.plates[n] || { x: 0, w: 0 }
        readonly property int big: Theme.cutCorners ? 30 : 17
        readonly property int little: Theme.cutCorners ? 2 : 17
        x: Math.round(at.x) + 1
        y: 5
        width: Math.max(0, Math.round(at.w) - 2)
        height: at.w > 2 ? bar.barH - 10 : 0
        topLeftRadius: big; bottomRightRadius: big; topRightRadius: little; bottomLeftRadius: little
    }
    Region {
        id: platesGlass
        PlateGlass { n: 0 }
        PlateGlass { n: 1 }
        PlateGlass { n: 2 }
        PlateGlass { n: 3 }
    }
    // Settings > Taskbar > Style: the line of light, or one of Vertex's (BarBack.qml)
    readonly property string look: Theme.barStyle
    readonly property bool lined: look === "line"
    readonly property bool floats: Theme.barFloats(look)
    readonly property int side: floats ? 12 : 0         // off the screen's ends
    // the pieces a floating one is made of; what's side by side is one piece
    readonly property var plates: {
        if (!floats) return [];
        if (look === "floating") return [{ x: side, w: width - side * 2 }];
        var trim = clockSide === "center" ? block.lean * 0.55 : 0, out = [];
        var all = [[startIsland.x, startIsland.x + startIsland.width], [appsIsland.x, appsIsland.x + appsIsland.width],
                   [block.x + trim, block.x + block.width - trim], [statusIsland.x - 4, clockSide === "right" ? block.x : width - side]];
        if (lifted) all.splice(2, 1);        // the clock has gone up with Start
        all.sort((a, b) => a[0] - b[0]);
        for (var i = 0; i < all.length; i++) {
            var last = out[out.length - 1];
            if (last && all[i][0] - (last.x + last.w) < 22) last.w = Math.max(last.w, all[i][1] - last.x);
            else out.push({ x: all[i][0], w: all[i][1] - all[i][0] });
        }
        return out;
    }

    readonly property bool hovering: panelHover.hovered || edgeHover.hovered
    readonly property bool shown: !Ui.taskbarAutoHide || hovering || hideDelay.running || Ui.taskbarPeek
                                  || Ui.launcherOpen || Ui.deckOpen || Ui.powerOpen || Ui.updatesOpen || Ui.settingsOpen || Updates.popup || Ui.menuOpen
                                  || Ui.weatherOpen || Ui.liftOpen || Ui.notifyOpen || Ui.calendarOpen || peek.want
    onHoveringChanged: if (!hovering) hideDelay.restart()
    Timer {
        id: hideDelay
        interval: 600
    }

    Item {
        id: edge
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 3
        HoverHandler { id: edgeHover }
    }

    // Narrow screens (portrait monitors, small laptops at high scale) drop text labels.
    readonly property bool roomy: width > 1100
    readonly property int btn: Theme.barHeight - 10
    // 2.5.1: everything on the bar takes clicks over the bar's whole height, down to the last line of the screen
    function reach(h) { return Math.max(0, Math.ceil((barH - h) / 2) + 2); }
    // an open app shows its name, while there's room for them all
    readonly property int plateW: Theme.barHeight >= 60 ? 236 : 208
    readonly property bool names: Theme.barOption("names") === "on" && look !== "dock" && !Theme.tablet
        && (openPins + Windows.extras.length) * plateW + (Apps.pins.length - openPins) * (btn + 18) + extrasW < room.w
    // 2.4: where the apps can be. The clock's block may stand in the middle, so they go on
    // one side of it: `from` is the left end of that room, `w` how wide it is.
    readonly property real extrasW: 24 + (overviewBtn.visible ? btn : 0) + (desks.visible ? desks.width + 8 : 0)
    readonly property var room: {
        var l = startIsland.x + startIsland.width + (clockSide === "left" ? block.width - block.lean : 0) + 14;
        var r = statusIsland.x - 14;
        if (clockSide !== "center") return { from: l, w: r - l };
        return appSide === "right" ? { from: block.x + block.width + 8, w: r - block.x - block.width - 8 } : { from: l, w: block.x + 4 - l };
    }
    readonly property bool tight: Apps.pins.length * (btn + 18) + Windows.extras.length * (btn + 18) + extrasW > room.w       // smaller steps before anything is cut off
    readonly property int openPins: { var n = 0; for (var i = 0; i < Apps.pins.length; i++) if (Windows.forPin(Apps.pins[i].id).length > 0) n++; return n; }
    property int dragFrom: -1     // 1.7.0: pinned app being dragged (its index), and where it would land
    property int dragTo: -1
    property real dragW: 0        // how wide the one being dragged is: the others make that much room
    // Where a pin dragged dx sideways would land. Open apps with their names showing are far
    // wider than the others, so it goes by where each one is, not by counting equal steps.
    function dropAt(from, dx) {
        var me = pinned.itemAt(from), to = 0;
        if (!me) return from;
        var mid = me.x + me.width / 2 + dx;
        for (var i = 0; i < pinned.count; i++) {
            var b = pinned.itemAt(i);
            if (i !== from && b && b.x + b.width / 2 < mid) to++;
        }
        return to;
    }
    readonly property int islandPad: 6
    // 2.4: Bridge. The clock's block: left, middle or right. It stands up on an open desktop,
    // and comes level with the bar when a window reaches down to it or a panel is open.
    readonly property bool narrow: width < 1500
    readonly property string clockSide: look === "dock" ? "right" : narrow && Theme.barOption("clock") === "center" ? "right" : Theme.barOption("clock")
    readonly property string appSide: look === "dock" ? "center" : Theme.barOption("apps")
    readonly property bool blockFree: {
        if (!lined) return false;
        if (Ui.settingsOpen || Ui.snapping || Ui.launcherOpen || Ui.deckOpen || Ui.powerOpen || Ui.weatherOpen || Ui.calendarOpen || Ui.menuOpen || Ui.liftOpen || peek.want || Ui.taskbarAutoHide || Theme.barOption("stand") === "off") return false;
        var sh = bar.screen ? bar.screen.height : 1440, x0 = block.x, x1 = block.x + block.width;
        for (var i = 0; i < Windows.list.length; i++) {
            var w = Windows.list[i];
            if (w.min || w.here === false || !w.g) continue;
            if (w.g[1] + w.g[3] > sh - barH - headroom + 2 && w.g[0] < x1 && w.g[0] + w.g[2] > x0) return false;
        }
        return true;
    }
    // Start has lifted the line, and the clock with it (StartSheet.qml)
    readonly property bool given: Ui.launcherOpen && !Theme.tablet && width >= 1100 && (!bar.screen || bar.screen.height >= 700)      // the line
    readonly property bool lifted: given && width >= 1500
    readonly property bool searchBox: roomy && Theme.barOption("search") === "box"
    // the bar is dark on every theme
    readonly property color endText: Theme.plateText
    readonly property color endDim: Theme.plateDim
    readonly property color endWarn: "#fbbf24"
    readonly property color endBad: "#f87171"
    readonly property color endEdge: Qt.rgba(1, 1, 1, 0.18)
    readonly property color endHover: Qt.rgba(1, 1, 1, 0.12)
    readonly property color endPressed: Qt.rgba(1, 1, 1, 0.20)
    readonly property color endOn: Qt.rgba(1, 1, 1, 0.16)
    // Facet's own status icons (1.2.0)
    readonly property string netIcon: Net.wired ? "net-wired"
        : Net.activeSsid === "" ? "wifi-off"
        : "wifi-" + Math.max(0, Math.min(3, Math.round(Net.activeSignal / 33)))
    readonly property string volIcon: !Audio.ready || Audio.muted || Audio.volume <= 0.001 ? "vol-muted"
        : Audio.volume < 0.34 ? "vol-0" : Audio.volume < 0.67 ? "vol-1" : "vol-2"

    // 3.6.0: screen recording (facet-record writes this file while it records)
    property int recSince: 0
    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/facet/recording"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { bar.recSince = JSON.parse(text()).since || 0; } catch (e) { bar.recSince = 0; }
        }
        onLoadFailed: bar.recSince = 0
    }

    // 6.3: swipe up on the taskbar with a finger for Start
    DragHandler {
        target: null
        acceptedDevices: PointerDevice.TouchScreen
        dragThreshold: 24
        property bool done: false
        onActiveChanged: if (active) done = false
        onTranslationChanged: if (active && !done && translation.y < -30) { done = true; if (!Ui.launcherOpen) Ui.toggleLauncher(); }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    // ── Right-click menus (1.4.0): the items live in Menus.qml ─────────────
    function menuAt(item, items) {
        var p = item.mapToItem(null, item.width / 2, 0);
        Ui.openMenu(items, p.x, bar.screen);
    }

    // ── 4.0: hover cards and window previews, in their own layer above the bar ──
    // (3.x drew the hover cards inside the taskbar's window, above its top edge,
    // where they were cut off and never showed.)
    property var tipOwner: null
    property string tipText: ""
    function tip(item, text) {
        if (peek.want || Ui.menuOpen || !text) return;
        tipOwner = item;
        tipText = text;
        tipPop.centerX = item.mapToItem(null, item.width / 2, 0).x;
        tipShow.restart();
    }
    function untip(item) {
        if (tipOwner === item) { tipOwner = null; tipShow.stop(); tipPop.want = false; }
    }
    Timer { id: tipShow; interval: 250; onTriggered: tipPop.want = bar.tipOwner !== null }
    BarPopup {
        id: tipPop
        screen: bar.screen
        VCard {
            width: tipLabel.implicitWidth + 26
            height: 34
            strong: true
            radius: Theme.soft(10)
            Text {
                id: tipLabel
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: bar.tipText
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 12
            }
        }
    }

    // 5.0: the button of the app in front, for Halo's peak (TaskButton.qml says which)
    property var front: null
    readonly property real frontX: front ? appsIsland.x + appsRow.x + front.x + front.width / 2 : width / 2
    function setFront(b, on) { if (on) front = b; else if (front === b) front = null; }     // (a button that goes away sets this to null by itself)

    property var peekOwner: null
    property bool peekPinned: false      // opened by a click: stays until you pick or leave it
    function peekAt(item, pinned) {
        if (Ui.menuOpen) return;
        untip(tipOwner);
        var again = peekOwner === item && peek.want && peekPinned;
        if (again && pinned) { peekDone(); return; }   // click again: close
        peekOwner = item;
        peekPinned = pinned || again;        // (hovering doesn't undo a click)
        peek.pinId = item.pinId;
        peek.appName = item.entry.name || "";
        peek.appIcons = item.entry.icons || [];
        peek.centerX = item.mapToItem(null, item.width / 2, 0).x;
        peekClose.stop();
        peek.want = true;
    }
    function peekLeave() { if (peek.want) peekClose.restart(); }
    function peekDone() { peekClose.stop(); peek.want = false; peekOwner = null; peekPinned = false; }
    Timer {
        id: peekClose
        interval: bar.peekPinned ? 900 : 320
        onTriggered: if (!peek.hovered && !(bar.peekOwner && bar.peekOwner.hovered)) bar.peekDone()
    }
    WindowPeek {
        id: peek
        screen: bar.screen
        onPicked: bar.peekDone()
        // nothing left to show (the last window closed)
        onWinsChanged: if (peek.want && peek.wins.length === 0) bar.peekDone()
    }
    Connections {
        target: peek
        function onHoveredChanged() { if (!peek.hovered) bar.peekLeave(); else peekClose.stop(); }
    }
    Connections {
        target: Ui
        function onMenuOpenChanged() { if (Ui.menuOpen) { bar.peekDone(); bar.untip(bar.tipOwner); } }
        function onLauncherOpenChanged() { if (Ui.launcherOpen) bar.peekDone(); }
    }

    // smoke test only
    LazyLoader {
        active: Quickshell.env("FACET_SMOKE") === "1"
        PeekHammer {
            taskbar: bar
            find: () => { for (var i = 0; i < pinned.count; i++) { var b = pinned.itemAt(i); if (b && b.windowCount > 1) return b; } return null; }
        }
    }

    // The bar itself; slides down out of sight when auto-hidden.
    Item {
        id: panel
        anchors.left: parent.left
        anchors.right: parent.right
        height: bar.barH
        y: bar.shown ? bar.headroom : bar.implicitHeight + bar.headroom + 12
        Behavior on y { NumberAnimation { duration: Theme.anim + 60; easing.type: Easing.OutCubic } }

        HoverHandler { id: panelHover }

        // Alloy's own: Bridge (BarBridge.qml, and the clock's block further down)
        Item {
            id: haloBar
            anchors.fill: parent
            BarBack {
                visible: !bar.lined
                anchors.fill: parent
                look: bar.look
                plates: bar.plates
                away: Ui.settingsOpen || (Ui.liftOpen && !Ui.menuTiles)
            }
            BarBridge {
                visible: bar.lined
                anchors.fill: parent
                x0: block.x
                x1: block.x + block.width
                rise: block.rise
                away: Ui.settingsOpen || (Ui.liftOpen && !Ui.menuTiles)      // what's open has the line: Start, quick controls, Settings, or a panel (LiftCard.qml)
            }
        }
        // Right-click on an empty part of the taskbar .
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onClicked: mouse => Ui.openMenu(Menus.bar(), mapToItem(null, mouse.x, 0).x, bar.screen)
        }

        // ── Left island: Alloy button + search ────────────────────────────
        Item {
            id: startIsland
            x: bar.side
            width: startMark.width + 30
            height: parent.height

            // The button is the whole plate, into the corner of the screen (2.5.1), not just the logo
            MouseArea {
                id: startArea
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => { if (mouse.button === Qt.RightButton) bar.menuAt(startMark, Menus.facet()); else Ui.toggleLauncher(); }
            }
            SlantBox { x: 10; y: 9; width: parent.width - 14; height: parent.height - 16; visible: startArea.containsMouse || Ui.launcherOpen; color: Ui.launcherOpen ? Theme.lit(0.16) : bar.endHover }
            Item {
                id: startMark
                x: 16
                width: bar.btn + 20
                height: bar.btn
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 1
                FacetLogo {
                    anchors.centerIn: parent
                    width: Math.round(bar.barH * 0.62)
                    height: width
                    colored: true
                    scale: startArea.pressed ? 0.92 : 1
                    Behavior on scale { NumberAnimation { duration: 90 } }
                }
            }
        }

        // ── Middle-left island: pinned and open apps ──────────────────────
        Item {
            id: appsIsland
            readonly property real roomEnd: bar.room.from + bar.room.w - width
            // 4.3: in the middle if you like, but never over the pieces beside it
            x: (bar.appSide === "left" ? bar.room.from
                : Math.max(bar.room.from, bar.appSide === "right" || bar.clockSide === "center" ? roomEnd : Math.min(roomEnd, Math.round((parent.width - width) / 2))))
            // never runs under the right island on narrow screens
            width: Math.max(bar.btn + 24, Math.min(appsRow.implicitWidth + 24, bar.room.w))
            height: parent.height
            clip: bar.tight

            RowLayout {
                id: appsRow
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 2
                spacing: 0

                // 4.0: TaskButton.qml (pins, then open apps you haven't pinned)
                Repeater {
                    id: pinned
                    model: Apps.pins
                    delegate: TaskButton {
                        required property var modelData
                        entry: modelData
                        taskbar: bar
                        pinned: true
                        implicitWidth: plateSlot
                        implicitHeight: bar.btn
                    }
                }
                Repeater {
                    model: Windows.extras
                    delegate: TaskButton {
                        required property var modelData
                        entry: modelData
                        taskbar: bar
                        pinned: false
                        implicitWidth: plateSlot
                        implicitHeight: bar.btn
                    }
                }

                Rectangle {
                    implicitWidth: 1
                    implicitHeight: 22
                    color: bar.endEdge
                    Layout.leftMargin: 10
                    Layout.rightMargin: 6
                }

                IconButton {
                    id: overviewBtn
                    reach: bar.reach(height)
                    hoverColor: bar.endHover
                    pressedColor: bar.endPressed
                    ownInk: bar.endText
                    visible: Theme.barOption("overview") === "on"
                    implicitWidth: bar.btn
                    implicitHeight: bar.btn
                    icons: ["view-grid-symbolic", "view-app-grid-symbolic", "window-duplicate"]
                    facet: "overview"
                    iconSize: 18
                    tint: bar.endText
                    onClicked: Ui.run(["facet-open", "overview"])
                    onRightClicked: bar.menuAt(overviewBtn, Menus.bar())
                    HoverHandler {
                        onHoveredChanged: hovered ? bar.tip(overviewBtn, "All windows (Super+W)") : bar.untip(overviewBtn)
                    }
                }

                // 4.0: virtual desktops (Niri): a small chip per desktop and a +.
                // Click a number to go there; + makes a new one (an empty desktop
                // closes by itself when you leave it). Super+Ctrl+Left/Right too.
                Row {
                    id: desks
                    visible: Windows.niri && Theme.barOption("desktops") === "on"
                    spacing: 3
                    Layout.leftMargin: 2
                    Repeater {
                        model: Windows.desktopCount > 1 ? Windows.desktops : []
                        delegate: Rectangle {
                            id: deskChip
                            required property var modelData
                            width: 26
                            height: 26
                            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                            radius: Theme.cornerR(8)
                            color: (modelData.active ? bar.endOn : deskMouse.containsMouse ? bar.endHover : "transparent")
                            border.width: 1
                            border.color: bar.endEdge
                            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                            Text {
                                anchors.centerIn: parent
                                text: deskChip.modelData.n
                                color: deskChip.modelData.active ? bar.endText : bar.endDim
                                font.family: Theme.font
                                font.pixelSize: 12
                                font.weight: deskChip.modelData.active ? Font.DemiBold : Font.Normal
                            }
                            // a dot per window, up to three
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 2
                                spacing: 2
                                Repeater {
                                    model: Math.min(3, deskChip.modelData.count)
                                    Rectangle { width: 3; height: 3; radius: 1.5; color: bar.endDim }
                                }
                            }
                            MouseArea {
                                id: deskMouse
                                anchors.fill: parent
                                anchors.topMargin: -bar.reach(parent.height)
                                anchors.bottomMargin: -bar.reach(parent.height)
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Windows.goDesktop(deskChip.modelData.n)
                                onContainsMouseChanged: containsMouse ? bar.tip(deskChip, "Desktop " + deskChip.modelData.n
                                                         + (deskChip.modelData.count ? " · " + deskChip.modelData.count + (deskChip.modelData.count === 1 ? " window" : " windows") : ""))
                                                       : bar.untip(deskChip)
                            }
                        }
                    }
                    Rectangle {
                        id: deskAdd
                        visible: Windows.desktopCount < 9
                        width: 26
                        height: 26
                        radius: Theme.cornerR(8)
                        color: addMouse.containsMouse ? bar.endHover : "transparent"
                        border.width: 1
                        border.color: addMouse.containsMouse ? Theme.lit(0.45) : bar.endEdge
                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                        Icon {
                            anchors.centerIn: parent
                            facet: "plus"
                            size: 13
                            tint: addMouse.containsMouse ? bar.endText : bar.endDim
                        }
                        MouseArea {
                            id: addMouse
                            anchors.fill: parent
                            anchors.topMargin: -bar.reach(parent.height)
                            anchors.bottomMargin: -bar.reach(parent.height)
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Windows.goDesktop(Math.max(1, Windows.desktopCount) + 1)
                            onContainsMouseChanged: containsMouse ? bar.tip(deskAdd, "New desktop (Super+Ctrl+Right from the last one)") : bar.untip(deskAdd)
                        }
                    }
                }
            }
        }

        // ── Right island: tray, phone, weather, status, clock, power ───────
        Item {
            id: statusIsland
            anchors.right: parent.right
            anchors.rightMargin: (bar.clockSide === "right" ? block.width + 4 : 14) + bar.side
            width: rightRow.implicitWidth + bar.islandPad * 2
            height: parent.height

            RowLayout {
                id: rightRow
                anchors.right: parent.right
                anchors.rightMargin: bar.islandPad
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 1
                spacing: 4

                // 2.4: the song that's playing
                Loader {
                    id: song
                    active: Theme.barOption("song") === "on" && bar.width >= 1800
                    visible: active && item !== null && item.on
                    source: Qt.resolvedUrl("SongChip.qml")
                    onLoaded: { item.ink = Qt.binding(() => bar.endText); item.dim = Qt.binding(() => bar.endDim); item.glow = Qt.binding(() => bar.endHover); item.room = Qt.binding(() => bar.width > 3000 ? 300 : 150); }
                    Connections { target: song.item; ignoreUnknownSignals: true; function onHint(words) { if (words !== "") bar.tip(song, words); else bar.untip(song); } }
                }
                Repeater {
                    model: SystemTray.items
                    delegate: IconButton {
     hoverColor: bar.endHover
     pressedColor: bar.endPressed
     ownInk: bar.endText
                        required property var modelData
                        implicitWidth: Math.min(32, bar.btn)
                        implicitHeight: Math.min(32, bar.btn)
                        id: trayBtn
                        reach: bar.reach(height)
                        // 2.0.3: tray apps' menus open in the Alloy style, like every taskbar menu
                        function openMenu() {
                            var p = trayBtn.mapToItem(null, trayBtn.width / 2, 0);
                            Ui.openTrayMenu(modelData.menu, modelData.tooltipTitle || modelData.title || modelData.id, p.x, bar.screen);
                        }
                        onClicked: {
                            if (modelData.onlyMenu && modelData.hasMenu) openMenu();
                            else modelData.activate();
                        }
                        onRightClicked: {
                            if (modelData.hasMenu) openMenu();
                            else modelData.secondaryActivate();
                        }
                        // App tray icons drawn in Facet's colour so they match (1.2.0).
                        MultiEffect {
                            anchors.fill: trayImg
                            source: trayImg
                            colorization: 1.0
                            colorizationColor: bar.endText
                            brightness: 1.0
                        }
                    }
                }

                Rectangle {
                    visible: SystemTray.items.values.length > 0
                    implicitWidth: 1
                    implicitHeight: 22
                    color: bar.endEdge
                    Layout.leftMargin: 4
                    Layout.rightMargin: 4
                }

                // Phone link (1.4.0): a chip per paired phone; click to open Phone link (2.0.1: an Alloy 2 window).
                Repeater {
                    model: Phone.list
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool on: Phone.isShown(modelData.id)
                        implicitWidth: chipRow.implicitWidth + 20
                        implicitHeight: 34
                        radius: Theme.cornerR(12)
                        color: on ? Theme.lit(0.22) : (chipMouse.containsMouse ? bar.endHover : bar.endPressed)
                        border.width: on ? 1 : 0
                        border.color: Theme.lit(0.5)
                        Behavior on color { ColorAnimation { duration: Theme.anim } }
                        RowLayout {
                            id: chipRow
                            anchors.centerIn: parent
                            spacing: 6
                            Rectangle {
                                implicitWidth: 6
                                implicitHeight: 6
                                radius: 3
                                color: modelData.reachable ? Theme.good : Theme.faint
                            }
                            Text {
                                visible: bar.roomy
                                textFormat: Text.PlainText
                                text: modelData.name
                                color: bar.endDim
                                font.family: Theme.font
                                font.pixelSize: 12
                                elide: Text.ElideRight
                                Layout.maximumWidth: 110
                            }
                            Icon { visible: !bar.roomy; facet: "phone"; size: 16 }
                            Text {
                                visible: modelData.battery >= 0
                                text: (bar.roomy ? "· " : "") + modelData.battery + "%"
                                color: bar.endText
                                font.family: Theme.font
                                font.pixelSize: 12
                            }
                        }
                        MouseArea {
                            id: chipMouse
                            anchors.fill: parent
                            anchors.topMargin: -bar.reach(parent.height)
                            anchors.bottomMargin: -bar.reach(parent.height)
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Phone.toggle(modelData.id)
                        }
                    }
                }

                // 4.4.1: a storm warning for your town (the weather itself is on the clock's block)
                Rectangle {
                    id: weatherBtn
                    visible: Weather.enabled && Weather.storm !== null
                    readonly property color ink: Weather.alertColor(Weather.storm, true)
                    implicitWidth: stormRow.implicitWidth + 22
                    implicitHeight: 32
                    radius: Theme.cornerR(9)
                    color: Qt.rgba(ink.r, ink.g, ink.b, weatherMouse.containsMouse ? 0.28 : 0.16)
                    border.width: 1
                    border.color: Qt.rgba(ink.r, ink.g, ink.b, 0.6)
                    Row {
                        id: stormRow
                        anchors.centerIn: parent
                        spacing: 7
                        Icon { anchors.verticalCenter: parent.verticalCenter; facet: "warning"; size: 17; tint: weatherBtn.ink; exact: true }
                        Text {
                            visible: bar.roomy
                            anchors.verticalCenter: parent.verticalCenter
                            text: Weather.storm ? Weather.storm.title : ""
                            textFormat: Text.PlainText
                            color: weatherBtn.ink
                            font.family: Theme.font
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            width: Math.min(implicitWidth, 220)
                        }
                    }
                    MouseArea {
                        id: weatherMouse
                        anchors.fill: parent
                        anchors.topMargin: -bar.reach(parent.height)
                        anchors.bottomMargin: -bar.reach(parent.height)
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onContainsMouseChanged: containsMouse && !Ui.weatherOpen && Weather.storm
                            ? bar.tip(weatherBtn, Weather.storm.title + (Weather.storm.when ? " · " + Weather.storm.when.charAt(0).toLowerCase() + Weather.storm.when.slice(1) : ""))
                            : bar.untip(weatherBtn)
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) { bar.menuAt(weatherBtn, Menus.weather()); return; }
                            Ui.weatherRight = weatherBtn.mapToItem(null, weatherBtn.width, 0).x;
                            Ui.flyoutScreen = bar.screen;
                            Ui.toggleWeather();
                        }
                    }
                }

                // 2.0.3: update icon, shown only while there's an update to get or finish.
                // Click opens Updates; right-click has the update options.
                IconButton {
                    hoverColor: bar.endHover
                    pressedColor: bar.endPressed
                    ownInk: bar.endText
                    id: updateBtn
                    reach: bar.reach(height)
                    readonly property string state2: Updates.ready ? "ready"
                        : (Updates.busy || Updates.downloading) ? "downloading"
                        : Updates.canDownload ? "available" : ""
                    visible: state2 !== ""
                    implicitWidth: bar.btn - 4
                    implicitHeight: bar.btn
                    active: Ui.updatesOpen
                    facet: "update"
                    iconSize: 18
                    tint: state2 === "downloading" ? bar.endDim : bar.endText
                    dot: state2 !== "downloading"
                    onClicked: Ui.openUpdates()
                    onRightClicked: bar.menuAt(updateBtn, Menus.update())
                    // dimmer and brighter, once a second, while it downloads (3.6: it used to fade, which
                    // drew the whole taskbar again 60 times a second for as long as the download took)
                    opacity: dimNow ? 0.55 : 1
                    property bool dimNow: false
                    Timer {
                        interval: 1000
                        repeat: true
                        running: updateBtn.state2 === "downloading" && updateBtn.visible && !Theme.reduceMotion
                        onTriggered: updateBtn.dimNow = !updateBtn.dimNow
                        onRunningChanged: if (!running) updateBtn.dimNow = false
                    }
                    HoverHandler {
                        id: updateHover
                        onHoveredChanged: hovered && !Ui.updatesOpen
                            ? bar.tip(updateBtn, updateBtn.state2 === "ready" ? Ui.osLabel(Updates.stagedVersion) + " is ready · restart to finish"
                                : updateBtn.state2 === "downloading" ? (Updates.progress >= 0 ? "Downloading update · " + Math.round(Updates.progress * 100) + "%" : "Downloading update…")
                                : "Update available" + (Updates.availableVersion !== "" ? " · " + Ui.osLabel(Updates.availableVersion) : ""))
                            : bar.untip(updateBtn)
                    }
                }

                // 3.0: the scene you're in. Click for the shifter, right-click to go back to neutral,
                // turn the wheel to go through the gears. Not there in neutral.
                IconButton {
                    hoverColor: bar.endHover
                    pressedColor: bar.endPressed
                    ownInk: bar.endText
                    id: sceneBtn
                    reach: bar.reach(height)
                    visible: Scenes.current !== null
                    implicitWidth: bar.btn
                    implicitHeight: bar.btn
                    active: Scenes.open
                    facet: Scenes.current ? Scenes.current.icon : "shifter"
                    iconSize: 20
                    tint: bar.endText
                    onClicked: Scenes.open = !Scenes.open
                    onRightClicked: Scenes.neutral()
                    onWheeled: delta => { if (!turned.running) { turned.start(); Scenes.shift(delta > 0 ? 1 : -1); } }
                    Timer { id: turned; interval: 400 }
                    HoverHandler { onHoveredChanged: hovered && Scenes.current ? bar.tip(sceneBtn, "Scene: " + Scenes.current.name + " · right-click for neutral") : bar.untip(sceneBtn) }
                }

                // 6.3: the on-screen keyboard, on a PC with a touch screen
                IconButton {
                    hoverColor: bar.endHover
                    pressedColor: bar.endPressed
                    ownInk: bar.endText
                    id: oskBtn
                    reach: bar.reach(height)
                    visible: Theme.tablet || (Theme.touch && Theme.touchKeys)
                    implicitWidth: bar.btn
                    implicitHeight: bar.btn
                    facet: "keyboard"
                    iconSize: 20
                    tint: bar.endText
                    onClicked: Ui.oskWanted = true
                    onRightClicked: Ui.openSettings("tablet")
                }

                // Status: one button opens the control deck. Scroll to change volume.
                IconButton {
                    hoverColor: bar.endHover
                    pressedColor: bar.endPressed
                    ownInk: bar.endText
                    id: statusBtn
                    reach: bar.reach(height)
                    implicitWidth: statusRow.implicitWidth + 22
                    implicitHeight: bar.btn
                    active: Ui.deckOpen
                    onClicked: Ui.toggleDeck()
                    onRightClicked: bar.menuAt(statusBtn, Menus.status())
                    onWheeled: delta => Audio.nudge(delta > 0 ? 0.05 : -0.05)
                    Row {
                        id: statusRow
                        anchors.centerIn: parent
                        spacing: 12
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: Net.icon
                            names: ["network-wireless", "network-wired"]
                            facet: bar.netIcon
                            size: 24
                            tint: Net.online || Net.wired || Net.activeSsid !== "" ? bar.endText : bar.endWarn
                        }
                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 5
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: Audio.icon
                                names: ["audio-volume-high"]
                                facet: bar.volIcon
                                size: 24
                                tint: bar.endText
                            }
                            Text {
                                visible: bar.roomy && !volBar.visible
                                anchors.verticalCenter: parent.verticalCenter
                                text: Audio.ready ? Math.round(Audio.volume * 100) + "%" : ""
                                color: bar.endDim
                                font.family: Theme.font
                                font.pixelSize: 16
                            }
                        }
                        Row {
                            visible: Battery.present
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 5
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: Battery.icon
                                names: ["battery"]
                                size: 17
                                tint: Battery.percent <= 15 && !Battery.charging ? bar.endBad : bar.endText
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Battery.percent + "%"
                                color: bar.endDim
                                font.family: Theme.font
                                font.pixelSize: 16
                            }
                        }
                        Icon {
                            // Only shown when something needs attention (firewall off, threat found…)
                            visible: Security.status !== null && !Security.protectedOk
                            anchors.verticalCenter: parent.verticalCenter
                            names: ["security-medium-symbolic", "security-medium"]
                            facet: "shield-warn"
                            size: 24
                            tint: bar.endWarn
                        }
                    }
                }

                // 2.4: the volume, right on the bar
                Item {
                    id: volBar
                    visible: Theme.barOption("volume") === "slider" && Audio.ready && bar.width >= 1800
                    implicitWidth: 128
                    implicitHeight: bar.btn
                    Layout.rightMargin: 12
                    SlantBox { anchors.verticalCenter: parent.verticalCenter; width: 128; height: 10; round: 5; metal: false; color: Qt.rgba(1, 1, 1, volMouse.containsMouse ? 0.26 : 0.18) }
                    SlantBox {
                        visible: width > 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, Math.min(1, Audio.volume)) * 128
                        height: 10
                        round: 5
                        color: Audio.muted ? Qt.rgba(1, 1, 1, 0.35) : Theme.pal.light
                    }
                    MouseArea {
                        id: volMouse
                        anchors.fill: parent
                        anchors.topMargin: -bar.reach(parent.height)
                        anchors.bottomMargin: -bar.reach(parent.height)
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        function set(x) { if (Audio.muted) Audio.toggleMute(); Audio.setVolume(Math.max(0, Math.min(1, x / width))); }
                        onPressed: mouse => { if (mouse.button === Qt.LeftButton) set(mouse.x); }
                        onPositionChanged: mouse => { if (pressedButtons & Qt.LeftButton) set(mouse.x); }
                        onClicked: mouse => { if (mouse.button === Qt.RightButton) bar.menuAt(volBar, Menus.status()); }
                        onWheel: w => Audio.nudge(w.angleDelta.y > 0 ? 0.05 : -0.05)
                        onContainsMouseChanged: containsMouse ? bar.tip(volBar, "Volume " + Math.round(Audio.volume * 100) + "%") : bar.untip(volBar)
                    }
                }

                // 3.6.0: screen recording: a red dot and how long, click to stop and save
                Rectangle {
                    id: recBtn
                    visible: bar.recSince > 0
                    implicitWidth: recRow.implicitWidth + 20
                    implicitHeight: bar.btn - 6
                    radius: Theme.cornerR(12)
                    color: recMouse.containsMouse ? Qt.rgba(0.97, 0.44, 0.44, 0.25) : Qt.rgba(0.97, 0.44, 0.44, 0.12)
                    border.width: 1
                    border.color: Qt.rgba(0.97, 0.44, 0.44, 0.5)
                    Row {
                        id: recRow
                        anchors.centerIn: parent
                        spacing: 7
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 9; height: 9; radius: 4.5
                            color: bar.endBad
                            opacity: Theme.reduceMotion || Math.floor(recTick.now / 1000) % 2 === 0 ? 1 : 0.35       // 3.6: with the seconds, not 60 times in each
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: {
                                var t = Math.max(0, Math.floor(recTick.now / 1000) - bar.recSince);
                                var m = Math.floor(t / 60), sec = t % 60;
                                return (m >= 60 ? Math.floor(m / 60) + ":" + ("0" + (m % 60)).slice(-2) : m) + ":" + ("0" + sec).slice(-2);
                            }
                            color: bar.endText
                            font.family: Theme.font
                            font.pixelSize: 13
                            font.features: { "tnum": 1 }
                        }
                    }
                    Timer {
                        id: recTick
                        property double now: Date.now()
                        interval: 1000
                        repeat: true
                        running: recBtn.visible
                        triggeredOnStart: true
                        onTriggered: now = Date.now()
                    }
                    MouseArea {
                        id: recMouse
                        anchors.fill: parent
                        anchors.topMargin: -bar.reach(parent.height)
                        anchors.bottomMargin: -bar.reach(parent.height)
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { bar.recSince = 0; Ui.run(["facet-record", "stop"]); }
                    }
                }

                // Power menu
                IconButton {
                    hoverColor: bar.endHover
                    pressedColor: bar.endPressed
                    ownInk: bar.endText
                    id: powerBtn
                    reach: bar.reach(height)
                    implicitWidth: bar.btn
                    implicitHeight: bar.btn
                    active: Ui.powerOpen
                    icons: ["system-shutdown-symbolic", "system-shutdown"]
                    facet: "power"
                    iconSize: 24
                    tint: bar.endText
                    onClicked: Ui.togglePower()
                    onRightClicked: bar.menuAt(powerBtn, Menus.power())
                }
            }
        }

        // ── 2.4: the clock on its block, over everything else on the bar ──
        BridgeBlock {
            id: block
            side: bar.clockSide
            barH: bar.barH
            floats: bar.floats
            compact: bar.narrow
            now: clock.date
            rise: bar.blockFree && bar.shown ? bar.headroom - 6 : 0
            Behavior on rise { NumberAnimation { duration: Theme.reduceMotion ? 0 : 260; easing.type: Easing.OutCubic } }
            x: side === "center" ? Math.round((parent.width - width) / 2) : side === "right" ? parent.width - width - bar.side : startIsland.x + startIsland.width - 20
            y: parent.height - height
            opacity: bar.lifted ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
            onHint: (item, words) => { if (words !== "" && !Ui.calendarOpen && !Ui.weatherOpen) bar.tip(item, words); else bar.untip(item); }
            function middle(item) { return item.mapToItem(null, item.width / 2, 0).x; }
            onTimeHit: { Ui.calendarMid = x + mid; Ui.calendarRight = x + mid + 180; Ui.flyoutScreen = bar.screen; Ui.toggleCalendar(); }
            onTimeMenu: bar.menuAt(timeItem, Menus.clock())
            onWeatherHit: { Ui.weatherRight = middle(weatherItem) + 252; Ui.flyoutScreen = bar.screen; Ui.toggleWeather(); }
            onWeatherMenu: bar.menuAt(weatherItem, Menus.weather())
        }
        // 2.4: the very corner shows the desktop, and brings your windows back
        MouseArea {
            id: cornerBtn
            visible: Theme.barOption("corner") === "on"
            anchors.right: parent.right
            width: 9
            height: parent.height
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Windows.showDesktop()
            onContainsMouseChanged: containsMouse ? bar.tip(cornerBtn, "Show the desktop (Super+D)") : bar.untip(cornerBtn)
            Rectangle { visible: !bar.floats; x: 2; y: 14; width: 1; height: parent.height - 26; color: bar.clockSide === "right" ? Theme.edge : bar.endEdge }
            Rectangle { anchors.fill: parent; anchors.leftMargin: 3; anchors.topMargin: 4; color: Theme.accent; opacity: cornerBtn.pressed ? 1 : cornerBtn.containsMouse ? 0.7 : 0 }
        }
    }
}
