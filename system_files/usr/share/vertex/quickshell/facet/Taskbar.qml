import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.SystemTray
import QtQuick.Effects

// Alloy 2 taskbar (2.0.0): three groups along the bottom. 2.0.3: one piece that
// runs edge to edge and sits on the bottom of the screen, so there's no strip of
// background showing below or beside it when a window or Chrome is open.
//   left:        Alloy button + search (opens the start menu)
//   middle-left: pinned / open apps (open ones get a small chevron) + overview
//   right:       tray, phone, weather, status (opens the control deck), clock, power
// With Settings > Look & feel > Corner style = rounded (Theme.roundCorners)
// the islands are drawn rounded like 1.x instead of with cut corners.
PanelWindow {
    id: bar
    visible: Ui.oskHeight === 0          // 6.3: the on-screen keyboard takes its place

    anchors {
        bottom: true
        left: true
        right: true
    }
    // Same height as 1.x so menus/flyouts that line up above the taskbar
    // (Theme.barHeight + Theme.gap) still sit just above the islands.
    readonly property int barH: Theme.barHeight + Theme.gap
    // 2.4: room above the bar for the clock's block to stand in. Windows still end at the
    // bar, and clicks beside the block go through.
    readonly property int headroom: bridge && !narrow && !Theme.tablet ? 30 : 0
    implicitHeight: barH + headroom
    // Auto-hide (1.1.2): no reserved space, so windows and games use the full height.
    exclusiveZone: Ui.taskbarAutoHide ? 0 : barH
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "facet-taskbar"

    // When hidden, only a thin strip along the bottom edge reacts (to bring it back);
    // everything else passes clicks straight through to the window underneath.
    mask: Region { item: bar.shown ? panel : edge; Region { item: bar.shown && bar.bridge ? block : null } }
    BackgroundEffect.blurRegion: Theme.glass && bar.halo && bar.shown ? barGlass : null
    Region { id: barGlass; item: haloBar }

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
    // an open app shows its name, while there's room for them all
    readonly property int plateW: Theme.barHeight >= 60 ? 236 : 208
    readonly property bool names: halo && Theme.barOption("names") === "on" && !Theme.tablet
        && (openPins + Windows.extras.length) * plateW + (Apps.pins.length - openPins) * (btn + 18) + extrasW < room.w
    // 2.4: where the apps can be. The clock's block may stand in the middle, so they go on
    // one side of it: `from` is the left end of that room, `w` how wide it is.
    readonly property real extrasW: 24 + (overviewBtn.visible ? btn : 0) + (desks.visible ? desks.width + 8 : 0)
    readonly property var room: {
        var l = startIsland.x + startIsland.width + (clockSide === "left" ? block.width - block.lean : 0) + 14;
        var r = statusIsland.x - 14;
        if (!bridge || clockSide !== "center") return { from: l, w: r - l };
        return appSide === "right" ? { from: block.x + block.width + 8, w: r - block.x - block.width - 8 } : { from: l, w: block.x + 4 - l };
    }
    readonly property bool tight: bridge && Apps.pins.length * (btn + 18) + Windows.extras.length * (btn + 18) + extrasW > room.w       // smaller steps before anything is cut off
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
    // Alloy 2 island look (local tokens; Theme's cut is sized for big panels)
    readonly property int islandCut: Theme.cutFor(Theme.cornerStyle, false) > 0 ? (Theme.cornerStyle === "gem" ? 10 : 14) : 0
    readonly property int islandRadius: 16
    readonly property int islandPad: 6
    // 2.4: Bridge. The clock's block: left, middle or right. It stands up on an open desktop,
    // and comes level with the bar when a window reaches down to it or a panel is open.
    readonly property bool bridge: halo
    readonly property bool narrow: width < 1500
    readonly property string clockSide: narrow && Theme.barOption("clock") === "center" ? "right" : Theme.barOption("clock")
    readonly property string appSide: Theme.barOption("apps")
    readonly property bool blockFree: {
        if (Ui.snapping || Ui.launcherOpen || Ui.deckOpen || Ui.powerOpen || Ui.weatherOpen || Ui.calendarOpen || Ui.menuOpen || Ui.liftOpen || peek.want || Ui.taskbarAutoHide || Theme.barOption("stand") === "off") return false;
        var sh = bar.screen ? bar.screen.height : 1440, x0 = block.x, x1 = block.x + block.width;
        for (var i = 0; i < Windows.list.length; i++) {
            var w = Windows.list[i];
            if (w.min || w.here === false || !w.g) continue;
            if (w.g[1] + w.g[3] > sh - barH - headroom + 2 && w.g[0] < x1 && w.g[0] + w.g[2] > x0) return false;
        }
        return true;
    }
    // 3.10.0: taskbar style (Settings > Look & feel > Taskbar)
    readonly property string look: Theme.taskbarStyle
    readonly property bool halo: look === "halo"            // Alloy's own: Bridge
    readonly property bool floating: look === "floating"
    readonly property bool islands: look === "islands" || look === "dock"
    readonly property bool centered: look === "dock" || Theme.barOption("apps") === "center"      // 4.3
    readonly property bool searchBox: roomy && Theme.barOption("search") === "box"
    readonly property bool strongLine: look === "solid" || look === "glow"
    readonly property int floatSide: 10      // floating: gap to the screen's left/right edges
    readonly property int islandInset: 5     // floating and islands: gap above and below
    // Alloy: the ends of the Cut bar are dark on every theme
    readonly property color endText: halo ? Theme.plateText : Theme.text
    readonly property color endDim: halo ? Theme.plateDim : Theme.dim
    readonly property color endWarn: halo ? "#fbbf24" : Theme.warn
    readonly property color endBad: halo ? "#f87171" : Theme.bad
    readonly property color endEdge: halo ? Qt.rgba(1, 1, 1, 0.18) : Theme.edge
    readonly property color endHover: halo ? Qt.rgba(1, 1, 1, 0.12) : Theme.hover
    readonly property color endPressed: halo ? Qt.rgba(1, 1, 1, 0.20) : Theme.pressed
    readonly property color endOn: halo ? Qt.rgba(1, 1, 1, 0.16) : Theme.lit(0.18)
    readonly property int edgePad: floating ? floatSide + 6 : 6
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
            sheen: false
            cut: Theme.cutFor(Theme.cornerStyle, true) > 0 ? 7 : 0
            radius: 10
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

    // The strip holding the three islands; slides down out of sight when auto-hidden.
    Item {
        id: panel
        anchors.left: parent.left
        anchors.right: parent.right
        height: bar.barH
        y: bar.shown ? bar.headroom : bar.implicitHeight + bar.headroom + 12
        Behavior on y { NumberAnimation { duration: Theme.anim + 60; easing.type: Easing.OutCubic } }

        HoverHandler { id: panelHover }

        // ── 2.0.3: one bar, edge to edge, flush with the bottom of the screen ──
        // 3.10.0: five looks. Alloy (this), Floating (the same bar lifted off the
        // edges), Islands (three pieces, drawn by each island below), Clear
        // (see-through, no texture) and Solid (deep, plain, accent line on top).
        Rectangle {
            id: rail
            visible: !bar.islands && !bar.floating && !bar.halo
            anchors.fill: parent
            color: bar.look === "clear" ? Qt.rgba(Theme.panelStrong.r, Theme.panelStrong.g, Theme.panelStrong.b, 0.12)
                 : bar.look === "solid" || bar.look === "glow" ? Theme.solid
                 : bar.look === "tinted" ? Qt.tint(Theme.panelStrong, Theme.acc(0.30))
                 : Theme.panelStrong
            // soft sheen and the faint crystal lines from the 1.4.0 texture
            Prism {
                anchors.fill: parent
                visible: !Theme.roundCorners && (bar.look === "vertex" || bar.look === "tinted")
                cut: 0
                facets: true
                fill: "transparent"
            }
            Rectangle {
                anchors.fill: parent
                visible: bar.look === "vertex"
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Theme.over(0.06) }
                    GradientStop { position: 0.5; color: Theme.over(0.0) }
                }
            }
            // 4.0: depth: the glass darkens a touch towards the screen's edge,
            // and the lit top edge throws a soft glow of your accent into it
            Rectangle {
                anchors.fill: parent
                visible: bar.look !== "clear"
                gradient: Gradient {
                    GradientStop { position: 0.55; color: Theme.shade(0.0) }
                    GradientStop { position: 1.0; color: Theme.shade(bar.look === "solid" ? 0.10 : 0.22) }
                }
            }
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: bar.look === "glow" ? parent.height : 14
                visible: bar.look === "vertex" || bar.look === "glow"
                gradient: Gradient {
                    GradientStop { position: 0.0; color: bar.look === "glow" ? Theme.acc(0.42) : Theme.lit(0.09) }
                    GradientStop { position: 1.0; color: Theme.lit(0.0) }
                }
            }
            // top edge lit blue on the left, fading to violet on the right
            // (Solid: your accent all the way across)
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: bar.strongLine ? 3 : 1.5
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Theme.lit(bar.strongLine ? 1 : 0.75) }
                    GradientStop { position: 0.3; color: bar.strongLine ? Theme.lit(0.9) : Theme.over(bar.look === "clear" ? 0.22 : 0.10) }
                    GradientStop { position: 0.7; color: bar.strongLine ? Theme.lit2(0.9) : Theme.over(bar.look === "clear" ? 0.22 : 0.10) }
                    GradientStop { position: 1.0; color: Theme.lit2(bar.strongLine ? 1 : 0.75) }
                }
            }
        }
        // Alloy's own: Bridge (BarBridge.qml, and the clock's block further down)
        Item {
            id: haloBar
            visible: bar.halo
            anchors.fill: parent
            BarBridge {
                anchors.fill: parent
                startW: startIsland.width
                lit: startHover.hovered || Ui.launcherOpen
            }
        }
        // Floating: one bar with your corner style, lifted off the edges
        Item {
            id: floatBar
            visible: bar.floating
            anchors.fill: parent
            anchors.leftMargin: bar.floatSide
            anchors.rightMargin: bar.floatSide
            anchors.topMargin: bar.islandInset - 1
            anchors.bottomMargin: bar.islandInset + 1
            VCard {
                anchors.fill: parent
                strong: true
                facets: true
                cut: bar.islandCut
                radius: bar.islandRadius
            }
        }
        // thin dividers where the islands used to end
        Rectangle {
            x: startIsland.x + startIsland.width + Math.round(Theme.islandGap / 2)
            visible: !bar.islands && !bar.halo
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: Math.round(parent.height * 0.5)
            color: Theme.edge
        }
        Rectangle {
            x: statusIsland.x - Math.round(Theme.islandGap / 2)
            visible: !bar.islands && !bar.halo
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: Math.round(parent.height * 0.5)
            color: Theme.edge
        }

        // Right-click on an empty part of the taskbar (between or inside the islands).
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onClicked: mouse => Ui.openMenu(Menus.bar(), mapToItem(null, mouse.x, 0).x, bar.screen)
        }

        // ── Left island: Alloy button + search ────────────────────────────
        Item {
            id: startIsland
            x: bar.bridge ? 0 : bar.edgePad
            width: startRow.implicitWidth + (bar.bridge ? 22 + Math.round(bar.barH * 0.55) : bar.islandPad * 2)
            HoverHandler { id: startHover }
            height: parent.height

            VCard {      // 3.10.0: Islands style (4.0: VCard follows every corner style)
                anchors.fill: parent
                anchors.topMargin: bar.islandInset - 1
                anchors.bottomMargin: bar.islandInset + 1
                visible: bar.islands
                strong: true
                facets: true
                cut: bar.islandCut
                radius: bar.islandRadius
            }

            RowLayout {
                id: startRow
                anchors.left: parent.left
                anchors.leftMargin: bar.bridge ? 12 : bar.islandPad
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: bar.bridge ? 1 : 0
                spacing: 6

                IconButton {
                    hoverColor: bar.endHover
                    pressedColor: bar.endPressed
                    ownInk: bar.endText
                    id: facetBtn
                    implicitWidth: bar.btn + (bar.bridge ? 20 : 6)
                    implicitHeight: bar.btn
                    active: Ui.launcherOpen && !bar.bridge
                    onClicked: Ui.toggleLauncher()
                    onRightClicked: bar.menuAt(facetBtn, Menus.facet())
                    FacetLogo {
                        anchors.centerIn: parent
                        width: bar.bridge ? Math.round(bar.barH * 0.55) : 25
                        height: width
                        ink: bar.endText
                    }
                }

                // Search: opens the start menu, which has the search box.
                Rectangle {
                    id: searchBtn
                    visible: bar.halo ? Theme.barOptions.search === "icon" || Theme.barOptions.search === "box" : Theme.barOption("search") !== "off"     // Cut: just start typing in Start
                    implicitWidth: bar.searchBox ? 168 : bar.btn
                    implicitHeight: bar.btn - 6
                    radius: Theme.cornerR(12, 5)
                    color: searchMouse.pressed ? bar.endPressed : (searchMouse.containsMouse ? bar.endHover : bar.halo ? "transparent" : Theme.field)
                    border.width: bar.halo ? 0 : 1
                    border.color: Ui.launcherOpen ? bar.endEdge : Theme.edge
                    Behavior on color { ColorAnimation { duration: Theme.anim } }
                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: bar.searchBox ? 12 : (searchBtn.width - 16) / 2
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 9
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            facet: "search"
                            size: 16
                            tint: bar.endDim
                        }
                        Text {
                            visible: bar.searchBox
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Search"
                            color: bar.endDim
                            font.family: Theme.font
                            font.pixelSize: 14
                        }
                    }
                    MouseArea {
                        id: searchMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) { bar.menuAt(searchBtn, Menus.facet()); return; }
                            Ui.toggleLauncher();
                        }
                    }
                }
            }
        }

        // ── Middle-left island: pinned and open apps ──────────────────────
        Item {
            id: appsIsland
            readonly property real leftmost: startIsland.x - 6 + startIsland.width + Theme.islandGap
            readonly property real roomEnd: bar.room.from + bar.room.w - width
            // 4.3: in the middle if you like, but never over the pieces beside it
            x: bar.bridge ? (bar.appSide === "left" ? bar.room.from
                : Math.max(bar.room.from, bar.appSide === "right" || bar.clockSide === "center" ? roomEnd : Math.min(roomEnd, Math.round((parent.width - width) / 2))))
             : bar.centered ? Math.max(leftmost, Math.min(statusIsland.x - Theme.islandGap - width, Math.round((parent.width - width) / 2))) : leftmost
            // never runs under the right island on narrow screens
            width: bar.bridge ? Math.max(bar.btn + 24, Math.min(appsRow.implicitWidth + 24, bar.room.w))
                 : Math.min(appsRow.implicitWidth + bar.islandPad * 2,
                            Math.max(bar.btn + bar.islandPad * 2, parent.width - startIsland.width - statusIsland.width - Theme.islandGap * 2))
            height: parent.height
            clip: bar.bridge ? bar.tight : !bar.names

            VCard {      // 3.10.0: Islands style (4.0: VCard follows every corner style)
                anchors.fill: parent
                anchors.topMargin: bar.islandInset - 1
                anchors.bottomMargin: bar.islandInset + 1
                visible: bar.islands
                strong: true
                facets: true
                cut: bar.islandCut
                radius: bar.islandRadius
            }

            RowLayout {
                id: appsRow
                anchors.left: parent.left
                anchors.leftMargin: bar.bridge ? 12 : bar.islandPad
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: bar.bridge ? 2 : 0
                spacing: bar.halo ? 0 : 4

                // 4.0: TaskButton.qml (pins, then open apps you haven't pinned)
                Repeater {
                    id: pinned
                    model: Apps.pins
                    delegate: TaskButton {
                        required property var modelData
                        entry: modelData
                        taskbar: bar
                        pinned: true
                        implicitWidth: bar.halo ? plateSlot : bar.btn
                        implicitHeight: bar.btn
                    }
                }
                Rectangle {
                    visible: Windows.extras.length > 0 && !bar.halo
                    implicitWidth: 1
                    implicitHeight: 18
                    color: Theme.edge
                    opacity: 0.6
                }
                Repeater {
                    model: Windows.extras
                    delegate: TaskButton {
                        required property var modelData
                        entry: modelData
                        taskbar: bar
                        pinned: false
                        implicitWidth: bar.halo ? plateSlot : bar.btn
                        implicitHeight: bar.btn
                    }
                }

                Rectangle {
                    implicitWidth: 1
                    implicitHeight: 22
                    color: bar.endEdge
                    Layout.leftMargin: bar.bridge ? 10 : 2
                    Layout.rightMargin: bar.bridge ? 6 : 2
                }

                IconButton {
                    id: overviewBtn
                    hoverColor: bar.endHover
                    pressedColor: bar.endPressed
                    ownInk: bar.bridge ? bar.endText : "transparent"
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
                            radius: Theme.cornerR(8, 2)
                            color: bar.bridge ? (modelData.active ? bar.endOn : deskMouse.containsMouse ? bar.endHover : "transparent") : modelData.active ? Theme.lit(0.20) : deskMouse.containsMouse ? Theme.hover : Theme.over(0.03)
                            border.width: 1
                            border.color: bar.bridge ? bar.endEdge : modelData.active ? Theme.lit(0.6) : Theme.edge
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
                                    Rectangle { width: 3; height: 3; radius: 1.5; color: bar.bridge ? bar.endDim : deskChip.modelData.active ? Theme.accentLight : Theme.faint }
                                }
                            }
                            MouseArea {
                                id: deskMouse
                                anchors.fill: parent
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
                        radius: Theme.cornerR(8, 2)
                        color: addMouse.containsMouse ? bar.endHover : "transparent"
                        border.width: 1
                        border.color: addMouse.containsMouse ? Theme.lit(0.45) : bar.bridge ? bar.endEdge : Theme.over(0.06)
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
            anchors.rightMargin: bar.bridge ? (bar.clockSide === "right" ? block.width + 4 : 14) : bar.edgePad
            width: rightRow.implicitWidth + bar.islandPad * 2
            height: parent.height

            VCard {      // 3.10.0: Islands style (4.0: VCard follows every corner style)
                anchors.fill: parent
                anchors.topMargin: bar.islandInset - 1
                anchors.bottomMargin: bar.islandInset + 1
                visible: bar.islands
                strong: true
                facets: true
                cut: bar.islandCut
                radius: bar.islandRadius
            }

            RowLayout {
                id: rightRow
                anchors.right: parent.right
                anchors.rightMargin: bar.islandPad
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: bar.bridge ? 1 : 0
                spacing: 4

                // 2.4: the song that's playing
                Loader {
                    id: song
                    active: bar.bridge && Theme.barOption("song") === "on" && bar.width >= 1800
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
                        Image {
                            id: trayImg
                            anchors.centerIn: parent
                            width: 18
                            height: 18
                            sourceSize: Qt.size(36, 36)
                            source: modelData.icon
                            smooth: true
                            visible: false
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
                        radius: Theme.cornerR(12, 5)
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
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Phone.toggle(modelData.id)
                        }
                    }
                }

                // Weather (1.6.0): crystal icon + temperature (+ place on wide screens);
                // click for the forecast. Hidden until there's a first reading, or when switched off.
                Rectangle {
                    id: weatherBtn
                    visible: Weather.enabled && (Weather.storm !== null || (Weather.has && !bar.bridge))       // Bridge: on the clock's block
                    implicitWidth: weatherRow.implicitWidth + 22
                    implicitHeight: bar.btn - 2
                    radius: Theme.cornerR(12, 5)
                    color: Ui.weatherOpen ? bar.endOn : (weatherMouse.containsMouse ? bar.endHover : "transparent")
                    border.width: Ui.weatherOpen ? 1 : 0
                    border.color: bar.endEdge
                    opacity: Weather.stale ? 0.6 : 1
                    Behavior on color { ColorAnimation { duration: Theme.anim } }
                    Row {
                        id: weatherRow
                        anchors.centerIn: parent
                        spacing: 7
                        // 4.4.1: a storm warning for your town
                        Rectangle {
                            id: stormTag
                            visible: Weather.storm !== null
                            readonly property color ink: Weather.alertColor(Weather.storm, bar.halo)
                            anchors.verticalCenter: parent.verticalCenter
                            width: stormRow.implicitWidth + 16
                            height: 28
                            radius: Theme.cornerR(9, 3)
                            color: Qt.rgba(ink.r, ink.g, ink.b, 0.16)
                            border.width: 1
                            border.color: Qt.rgba(ink.r, ink.g, ink.b, 0.6)
                            Row {
                                id: stormRow
                                anchors.centerIn: parent
                                spacing: 6
                                Icon { anchors.verticalCenter: parent.verticalCenter; facet: "warning"; size: 16; tint: stormTag.ink; exact: true }
                                Text {
                                    visible: bar.roomy
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Weather.storm ? Weather.storm.title : ""
                                    textFormat: Text.PlainText
                                    color: stormTag.ink
                                    font.family: Theme.font
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    width: Math.min(implicitWidth, 220)
                                }
                            }
                        }
                        Icon {
                            visible: !bar.bridge
                            anchors.verticalCenter: parent.verticalCenter
                            facet: Weather.has ? "weather-" + Weather.data.current.icon : "weather-cloudy"
                            size: 22
                            tint: Weather.has ? Weather.tintOf(Weather.data.current.icon, bar.halo) : bar.endText
                        }
                        Text {
                            visible: !bar.bridge
                            anchors.verticalCenter: parent.verticalCenter
                            text: Weather.has ? Weather.data.current.temp + "°" : ""
                            color: bar.endText
                            font.family: Theme.font
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }
                        Text {
                            visible: !bar.bridge && bar.roomy && text !== "" && Theme.barOption("weather") === "full"
                            anchors.verticalCenter: parent.verticalCenter
                            text: Weather.has && Weather.data.place ? Weather.data.place : ""
                            color: bar.endDim
                            font.family: Theme.font
                            font.pixelSize: 12
                            elide: Text.ElideRight
                            width: Math.min(implicitWidth, 120)
                        }
                    }
                    MouseArea {
                        id: weatherMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onContainsMouseChanged: containsMouse && !Ui.weatherOpen && Weather.has
                            ? bar.tip(weatherBtn, (Weather.storm ? Weather.storm.title + (Weather.storm.when ? " · " + Weather.storm.when.charAt(0).toLowerCase() + Weather.storm.when.slice(1) : "") + "  —  " : "") + Weather.data.current.word + " · H " + Weather.data.high + "°  L " + Weather.data.low + "°")
                            : bar.untip(weatherBtn)
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) { bar.menuAt(weatherBtn, Menus.weather()); return; }
                            var p = weatherBtn.mapToItem(null, weatherBtn.width, 0);
                            Ui.weatherRight = p.x;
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
                    // slow pulse while it downloads
                    SequentialAnimation on opacity {
                        running: updateBtn.state2 === "downloading"
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.45; duration: 700; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1.0; duration: 700; easing.type: Easing.InOutSine }
                        onRunningChanged: if (!running) updateBtn.opacity = 1
                    }
                    HoverHandler {
                        id: updateHover
                        onHoveredChanged: hovered && !Ui.updatesOpen
                            ? bar.tip(updateBtn, updateBtn.state2 === "ready" ? "Alloy OS " + Updates.stagedVersion + " is ready · restart to finish"
                                : updateBtn.state2 === "downloading" ? (Updates.progress >= 0 ? "Downloading update · " + Math.round(Updates.progress * 100) + "%" : "Downloading update…")
                                : "Update available" + (Updates.availableVersion !== "" ? " · Alloy OS " + Updates.availableVersion : ""))
                            : bar.untip(updateBtn)
                    }
                }

                // 6.3: the on-screen keyboard, on a PC with a touch screen
                IconButton {
                    hoverColor: bar.endHover
                    pressedColor: bar.endPressed
                    ownInk: bar.endText
                    id: oskBtn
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
                            size: bar.halo ? 21 : 18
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
                                size: bar.halo ? 21 : 18
                                tint: bar.endText
                            }
                            Text {
                                visible: bar.roomy && !volBar.visible
                                anchors.verticalCenter: parent.verticalCenter
                                text: Audio.ready ? Math.round(Audio.volume * 100) + "%" : ""
                                color: bar.endDim
                                font.family: Theme.font
                                font.pixelSize: bar.halo ? 16 : 13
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
                                font.pixelSize: bar.halo ? 16 : 13
                            }
                        }
                        Icon {
                            // Only shown when something needs attention (firewall off, threat found…)
                            visible: Security.status !== null && !Security.protectedOk
                            anchors.verticalCenter: parent.verticalCenter
                            names: ["security-medium-symbolic", "security-medium"]
                            facet: "shield-warn"
                            size: bar.halo ? 21 : 18
                            tint: bar.endWarn
                        }
                    }
                }

                // 2.4: the volume, right on the bar
                Item {
                    id: volBar
                    visible: bar.bridge && Theme.barOption("volume") === "slider" && Audio.ready && bar.width >= 1800
                    implicitWidth: 128
                    implicitHeight: bar.btn
                    Layout.rightMargin: 12
                    SlantBox { anchors.verticalCenter: parent.verticalCenter; width: 128; height: 12; round: 2; color: Qt.rgba(1, 1, 1, volMouse.containsMouse ? 0.26 : 0.18) }
                    SlantBox {
                        visible: width > 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(0, Math.min(1, Audio.volume)) * 128
                        height: 12
                        round: 2
                        color: Audio.muted ? Qt.rgba(1, 1, 1, 0.35) : Theme.pal.light
                    }
                    MouseArea {
                        id: volMouse
                        anchors.fill: parent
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
                    radius: Theme.cornerR(12, 5)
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
                            SequentialAnimation on opacity {
                                running: recBtn.visible && !Theme.reduceMotion
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.3; duration: 700 }
                                NumberAnimation { to: 1; duration: 700 }
                            }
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
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { bar.recSince = 0; Ui.run(["facet-record", "stop"]); }
                    }
                }

                // Clock (1.6.0): time over date, lit Alloy edge. Click for the calendar.
                Rectangle {
                    id: clockBtn
                    visible: !bar.bridge             // Bridge: on its own block
                    implicitWidth: clockCol.implicitWidth + 30
                    implicitHeight: bar.btn - 2
                    radius: Theme.cornerR(12, 5)
                    color: Ui.calendarOpen ? bar.endOn : (clockMouse.containsMouse ? bar.endHover : "transparent")
                    border.width: Ui.calendarOpen && !bar.halo ? 1 : 0
                    border.color: bar.endEdge
                    // 3.3.0: a dot when there are notifications you haven't seen
                    Rectangle {
                        visible: Ui.notifyUnseen > 0
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.rightMargin: 5
                        anchors.topMargin: 5
                        width: 8
                        height: 8
                        radius: 4
                        color: Theme.accent
                        border.width: 1
                        border.color: Theme.ink
                        z: 5
                    }
                    Behavior on color { ColorAnimation { duration: Theme.anim } }
                    clip: true
                    // the Alloy edge: a short blue-to-violet line along the bottom, cut at the chevron angle
                    Canvas {
                        visible: !bar.halo
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.rightMargin: 10
                        anchors.bottomMargin: 2
                        width: Math.max(24, parent.width * 0.42)
                        height: 3
                        opacity: clockMouse.containsMouse || Ui.calendarOpen ? 1 : 0.6
                        onWidthChanged: requestPaint()
                        readonly property string accentKey: Theme.accentName
                        onAccentKeyChanged: requestPaint()
                        onPaint: {
                            var ctx = getContext("2d");
                            ctx.reset();
                            var g = ctx.createLinearGradient(0, 0, width, 0);
                            g.addColorStop(0, Theme.accentLight.toString());
                            g.addColorStop(0.55, Theme.accent.toString());
                            g.addColorStop(1, Theme.accent2.toString());
                            ctx.fillStyle = g;
                            ctx.beginPath();
                            ctx.moveTo(0, 0); ctx.lineTo(width - 3, 0); ctx.lineTo(width, height); ctx.lineTo(3, height);
                            ctx.closePath();
                            ctx.fill();
                        }
                    }
                    Column {
                        id: clockCol
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: bar.halo ? 0 : -2
                        spacing: -1
                        Text {
                            anchors.right: bar.halo ? undefined : parent.right
                            text: Qt.formatDateTime(clock.date, Theme.timeFormat)
                            color: bar.endText
                            font.family: Theme.font
                            font.pixelSize: bar.halo ? 19 : 16
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }
                        Text {
                            visible: bar.width > 760 && Theme.barOption("date") === "on"
                            anchors.right: bar.halo ? undefined : parent.right
                            text: Qt.formatDateTime(clock.date, bar.halo ? "dddd, MMMM d" : "ddd MMM d")
                            color: bar.endDim
                            font.family: Theme.font
                            font.pixelSize: bar.halo ? 15 : 11
                            font.letterSpacing: bar.halo ? 0 : 0.3
                        }
                    }
                    MouseArea {
                        id: clockMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onContainsMouseChanged: containsMouse && !Ui.calendarOpen
                            ? bar.tip(clockBtn, Qt.formatDateTime(clock.date, "dddd, MMMM d, yyyy"))
                            : bar.untip(clockBtn)
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) { bar.menuAt(clockBtn, Menus.clock()); return; }
                            var p = clockBtn.mapToItem(null, bar.halo ? 0 : clockBtn.width, 0);
                            Ui.calendarRight = p.x;
                            Ui.flyoutScreen = bar.screen;
                            Ui.toggleCalendar();
                        }
                    }
                }

                // Power menu
                IconButton {
                    hoverColor: bar.endHover
                    pressedColor: bar.endPressed
                    ownInk: bar.endText
                    id: powerBtn
                    implicitWidth: bar.btn
                    implicitHeight: bar.btn
                    active: Ui.powerOpen
                    icons: ["system-shutdown-symbolic", "system-shutdown"]
                    facet: "power"
                    iconSize: bar.halo ? 21 : 19
                    tint: bar.endText
                    onClicked: Ui.togglePower()
                    onRightClicked: bar.menuAt(powerBtn, Menus.power())
                }
            }
        }

        // ── 2.4: the clock on its block, over everything else on the bar ──
        BridgeBlock {
            id: block
            visible: bar.bridge
            side: bar.clockSide
            barH: bar.barH
            compact: bar.narrow
            now: clock.date
            rise: bar.blockFree && bar.shown ? bar.headroom - 2 : 0
            Behavior on rise { NumberAnimation { duration: Theme.reduceMotion ? 0 : 260; easing.type: Easing.OutCubic } }
            x: side === "center" ? Math.round((parent.width - width) / 2) : side === "right" ? parent.width - width : startIsland.width - Math.round(lean * 0.6)
            y: parent.height - height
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
            visible: bar.bridge && Theme.barOption("corner") === "on"
            anchors.right: parent.right
            width: 9
            height: parent.height
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Windows.showDesktop()
            onContainsMouseChanged: containsMouse ? bar.tip(cornerBtn, "Show the desktop (Super+D)") : bar.untip(cornerBtn)
            Rectangle { x: 2; y: 14; width: 1; height: parent.height - 26; color: bar.clockSide === "right" ? Theme.edge : bar.endEdge }
            Rectangle { anchors.fill: parent; anchors.leftMargin: 3; anchors.topMargin: 4; color: Theme.accent; opacity: cornerBtn.pressed ? 1 : cornerBtn.containsMouse ? 0.7 : 0 }
        }
    }
}
