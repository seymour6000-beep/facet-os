import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.SystemTray
import QtQuick.Effects

// Vertex 2 taskbar (2.0.0): three groups along the bottom. 2.0.3: one piece that
// runs edge to edge and sits on the bottom of the screen, so there's no strip of
// background showing below or beside it when a window or Chrome is open.
//   left:        Vertex button + search (opens the start menu)
//   middle-left: pinned / open apps (open ones get a small chevron) + overview
//   right:       tray, phone, weather, status (opens the control deck), clock, power
// With Settings > Look & feel > Corner style = rounded (Theme.roundCorners)
// the islands are drawn rounded like 1.x instead of with cut corners.
PanelWindow {
    id: bar

    anchors {
        bottom: true
        left: true
        right: true
    }
    // Same height as 1.x so menus/flyouts that line up above the taskbar
    // (Theme.barHeight + Theme.gap) still sit just above the islands.
    implicitHeight: Theme.barHeight + Theme.gap
    // Auto-hide (1.1.2): no reserved space, so windows and games use the full height.
    exclusiveZone: Ui.taskbarAutoHide ? 0 : implicitHeight
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "facet-taskbar"

    // When hidden, only a thin strip along the bottom edge reacts (to bring it back);
    // everything else passes clicks straight through to the window underneath.
    mask: Region { item: bar.shown ? panel : edge }

    readonly property bool hovering: panelHover.hovered || edgeHover.hovered
    readonly property bool shown: !Ui.taskbarAutoHide || hovering || hideDelay.running || Ui.taskbarPeek
                                  || Ui.launcherOpen || Ui.deckOpen || Ui.powerOpen || Ui.updatesOpen || Ui.settingsOpen || Updates.popup || Ui.menuOpen
                                  || Ui.weatherOpen || Ui.calendarOpen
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
    property int dragFrom: -1     // 1.7.0: pinned app being dragged (its index), and where it would land
    property int dragTo: -1
    // Vertex 2 island look (local tokens; Theme's cut is sized for big panels)
    readonly property int islandCut: Theme.cutFor(Theme.cornerStyle, false) > 0 ? (Theme.cornerStyle === "gem" ? 10 : 14) : 0
    readonly property int islandRadius: 16
    readonly property int islandPad: 6
    // 3.10.0: taskbar style (Settings > Look & feel > Taskbar)
    readonly property string look: Theme.taskbarStyle
    readonly property bool floating: look === "floating"
    readonly property bool islands: look === "islands"
    readonly property int floatSide: 10      // floating: gap to the screen's left/right edges
    readonly property int islandInset: 5     // floating and islands: gap above and below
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

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    // ── Right-click menus (1.4.0): the items live in Menus.qml ─────────────
    function menuAt(item, items) {
        var p = item.mapToItem(null, item.width / 2, 0);
        Ui.openMenu(items, p.x, bar.screen);
    }

    // The strip holding the three islands; slides down out of sight when auto-hidden.
    Item {
        id: panel
        anchors.left: parent.left
        anchors.right: parent.right
        height: bar.implicitHeight
        y: bar.shown ? 0 : bar.implicitHeight + 2
        Behavior on y { NumberAnimation { duration: Theme.anim + 60; easing.type: Easing.OutCubic } }

        HoverHandler { id: panelHover }

        // ── 2.0.3: one bar, edge to edge, flush with the bottom of the screen ──
        // 3.10.0: five looks. Vertex (this), Floating (the same bar lifted off the
        // edges), Islands (three pieces, drawn by each island below), Clear
        // (see-through, no texture) and Solid (deep, plain, accent line on top).
        Rectangle {
            id: rail
            visible: !bar.islands && !bar.floating
            anchors.fill: parent
            color: bar.look === "clear" ? Qt.rgba(Theme.panelStrong.r, Theme.panelStrong.g, Theme.panelStrong.b, 0.12)
                 : bar.look === "solid" ? "#06080d"
                 : Theme.panelStrong
            // soft sheen and the faint crystal lines from the 1.4.0 texture
            Prism {
                anchors.fill: parent
                visible: !Theme.roundCorners && bar.look === "vertex"
                cut: 0
                facets: true
                fill: "transparent"
            }
            Rectangle {
                anchors.fill: parent
                visible: bar.look === "vertex"
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.06) }
                    GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.0) }
                }
            }
            // top edge lit blue on the left, fading to violet on the right
            // (Solid: your accent all the way across)
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: bar.look === "solid" ? 3 : 1.5
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Theme.lit(bar.look === "solid" ? 1 : 0.75) }
                    GradientStop { position: 0.3; color: bar.look === "solid" ? Theme.lit(0.9) : Qt.rgba(1, 1, 1, bar.look === "clear" ? 0.22 : 0.10) }
                    GradientStop { position: 0.7; color: bar.look === "solid" ? Theme.lit2(0.9) : Qt.rgba(1, 1, 1, bar.look === "clear" ? 0.22 : 0.10) }
                    GradientStop { position: 1.0; color: Theme.lit2(bar.look === "solid" ? 1 : 0.75) }
                }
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
            Prism {
                anchors.fill: parent
                visible: !Theme.roundCorners
                strong: true
                cut: bar.islandCut
                facets: true
            }
            Rectangle {
                anchors.fill: parent
                visible: Theme.roundCorners
                radius: bar.islandRadius
                color: Theme.panelStrong
                border.width: 1
                border.color: Theme.edge
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: bar.islandRadius - 1
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.07) }
                        GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0.0) }
                    }
                }
            }
        }
        // thin dividers where the islands used to end
        Rectangle {
            x: startIsland.x + startIsland.width + Math.round(Theme.islandGap / 2)
            visible: !bar.islands
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: Math.round(parent.height * 0.5)
            color: Theme.edge
        }
        Rectangle {
            x: statusIsland.x - Math.round(Theme.islandGap / 2)
            visible: !bar.islands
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

        // ── Left island: Vertex button + search ────────────────────────────
        Item {
            id: startIsland
            x: bar.edgePad
            width: startRow.implicitWidth + bar.islandPad * 2
            height: parent.height

            Prism {
                anchors.fill: parent
                anchors.topMargin: bar.islandInset - 1
                anchors.bottomMargin: bar.islandInset + 1
                visible: bar.islands && !Theme.roundCorners   // 3.10.0: Islands style
                strong: true
                cut: bar.islandCut
                facets: true
            }
            Rectangle {
                anchors.fill: parent
                anchors.topMargin: bar.islandInset - 1
                anchors.bottomMargin: bar.islandInset + 1
                visible: bar.islands && Theme.roundCorners
                radius: bar.islandRadius
                color: Theme.panel
                border.width: 1
                border.color: Theme.edge
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: bar.islandRadius - 1
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.07) }
                        GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0.0) }
                    }
                }
            }

            RowLayout {
                id: startRow
                anchors.left: parent.left
                anchors.leftMargin: bar.islandPad
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                IconButton {
                    id: facetBtn
                    implicitWidth: bar.btn + 6
                    implicitHeight: bar.btn
                    active: Ui.launcherOpen
                    onClicked: Ui.toggleLauncher()
                    onRightClicked: bar.menuAt(facetBtn, Menus.facet())
                    FacetLogo {
                        anchors.centerIn: parent
                        width: 24
                        height: 24
                    }
                }

                // Search: opens the start menu, which has the search box.
                Rectangle {
                    id: searchBtn
                    implicitWidth: bar.roomy ? 168 : bar.btn
                    implicitHeight: bar.btn - 6
                    radius: Theme.smallRadius
                    color: searchMouse.pressed ? Theme.pressed : (searchMouse.containsMouse ? Theme.hover : Theme.field)
                    border.width: 1
                    border.color: Ui.launcherOpen ? Qt.rgba(0.36, 0.55, 1, 0.45) : Theme.edge
                    Behavior on color { ColorAnimation { duration: Theme.anim } }
                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: bar.roomy ? 12 : (searchBtn.width - 16) / 2
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 9
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            facet: "search"
                            size: 16
                            tint: Theme.dim
                        }
                        Text {
                            visible: bar.roomy
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Search"
                            color: Theme.dim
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
            x: startIsland.x - 6 + startIsland.width + Theme.islandGap
            // never runs under the right island on narrow screens
            width: Math.min(appsRow.implicitWidth + bar.islandPad * 2,
                            Math.max(bar.btn + bar.islandPad * 2, parent.width - startIsland.width - statusIsland.width - Theme.islandGap * 2))
            height: parent.height
            clip: true

            Prism {
                anchors.fill: parent
                anchors.topMargin: bar.islandInset - 1
                anchors.bottomMargin: bar.islandInset + 1
                visible: bar.islands && !Theme.roundCorners   // 3.10.0: Islands style
                strong: true
                cut: bar.islandCut
                facets: true
            }
            Rectangle {
                anchors.fill: parent
                anchors.topMargin: bar.islandInset - 1
                anchors.bottomMargin: bar.islandInset + 1
                visible: bar.islands && Theme.roundCorners
                radius: bar.islandRadius
                color: Theme.panel
                border.width: 1
                border.color: Theme.edge
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: bar.islandRadius - 1
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.07) }
                        GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0.0) }
                    }
                }
            }

            RowLayout {
                id: appsRow
                anchors.left: parent.left
                anchors.leftMargin: bar.islandPad
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Repeater {
                    model: Apps.pins
                    delegate: IconButton {
                        id: pin
                        required property var modelData
                        implicitWidth: bar.btn
                        implicitHeight: bar.btn
                        icons: modelData.icons
                        iconSize: 26
                        letter: modelData.name.charAt(0)
                        // Vertex 2: open apps get a small chevron underneath instead of a dot.
                        readonly property bool isOpen: Apps.running[modelData.id] === true || Windows.has(modelData.id)
                        dot: false
                        onClicked: if (!pinDrag.active) Apps.open(modelData.id)

                        Shape {
                            visible: pin.isOpen
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 1
                            width: 10
                            height: 5
                            antialiasing: true
                            ShapePath {
                                strokeWidth: 1.6
                                strokeColor: Theme.accent
                                fillColor: "transparent"
                                PathPolyline { path: [Qt.point(1, 1), Qt.point(5, 4.2), Qt.point(9, 1)] }
                            }
                        }

                        // 1.7.1: hover an open app for previews of its windows (minimized
                        // ones too), drawn by KWin just above the icon.
                        HoverHandler {
                            id: pinHover
                            onHoveredChanged: {
                                if (hovered) peekWait.restart();
                                else { peekWait.stop(); if (pin.peeking) { pin.peeking = false; Windows.unpeek(); } }
                            }
                        }
                        property bool peeking: false
                        Timer {
                            id: peekWait
                            interval: 450
                            onTriggered: {
                                if (!pinHover.hovered || pinDrag.active || Ui.menuOpen || !Windows.has(pin.modelData.id)) return;
                                var p = pin.mapToItem(null, pin.width / 2, 0);
                                var s = bar.screen;
                                pin.peeking = true;
                                Windows.peek(pin.modelData.id, (s ? s.x : 0) + p.x, (s ? s.y + s.height : bar.height) - bar.height + p.y);
                            }
                        }
                        onRightClicked: bar.menuAt(pin, Menus.pin(modelData.id))

                        // 1.7.0: drag a pinned app sideways to move it; the others slide aside.
                        readonly property int myIndex: Apps.pinIndex(modelData.id)
                        readonly property real slot: bar.btn + 4
                        z: pinDrag.active ? 10 : 0
                        transform: Translate {
                            x: pinDrag.active ? pinDrag.translation.x
                               : (bar.dragFrom >= 0 && pin.myIndex !== bar.dragFrom
                                  && pin.myIndex >= Math.min(bar.dragFrom, bar.dragTo) && pin.myIndex <= Math.max(bar.dragFrom, bar.dragTo))
                                 ? (bar.dragTo > bar.dragFrom ? -pin.slot : pin.slot) : 0
                            Behavior on x { enabled: !pinDrag.active; NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                        }
                        DragHandler {
                            id: pinDrag
                            target: null
                            yAxis.enabled: false
                            enabled: !Apps.live
                            onActiveChanged: {
                                if (active) { bar.dragFrom = pin.myIndex; bar.dragTo = pin.myIndex; }
                                else {
                                    var to = bar.dragTo;
                                    bar.dragFrom = -1;
                                    bar.dragTo = -1;
                                    Apps.movePin(modelData.id, to);
                                }
                            }
                            onTranslationChanged: if (active) bar.dragTo = Math.max(0, Math.min(Apps.orderedPins.length - 1,
                                                        pin.myIndex + Math.round(translation.x / pin.slot)))
                        }

                        // Quick feedback (1.2.3): the icon grows a touch and a soft glow
                        // breathes behind it the instant you click, until the app is up.
                        readonly property bool starting: Apps.launching[modelData.id] !== undefined
                        scale: starting ? 1.1 : 1
                        Behavior on scale { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutBack } }
                        // (children of an IconButton sit in a layer above its icon, so
                        // this is a ring with only a faint tint, not a solid fill)
                        Rectangle {
                            property real pulse: 0.4
                            anchors.fill: parent
                            anchors.margins: 1
                            radius: pin.radius
                            border.width: 1.5
                            border.color: Theme.accent
                            opacity: pin.starting ? pulse : 0
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: Qt.rgba(0.36, 0.55, 1, 0.14) }
                                GradientStop { position: 1.0; color: Qt.rgba(0.55, 0.36, 0.96, 0.08) }
                            }
                            SequentialAnimation on pulse {
                                running: pin.starting && !Theme.reduceMotion
                                loops: Animation.Infinite
                                NumberAnimation { from: 0.4; to: 1; duration: 420; easing.type: Easing.InOutSine }
                                NumberAnimation { from: 1; to: 0.4; duration: 420; easing.type: Easing.InOutSine }
                            }
                        }
                    }
                }

                Rectangle {
                    implicitWidth: 1
                    implicitHeight: 22
                    color: Theme.edge
                    Layout.leftMargin: 2
                    Layout.rightMargin: 2
                }

                IconButton {
                    id: overviewBtn
                    implicitWidth: bar.btn
                    implicitHeight: bar.btn
                    icons: ["view-grid-symbolic", "view-app-grid-symbolic", "window-duplicate"]
                    facet: "overview"
                    iconSize: 18
                    tint: Theme.text
                    onClicked: Ui.run(["facet-open", "overview"])
                    onRightClicked: bar.menuAt(overviewBtn, Menus.bar())
                }
            }
        }

        // ── Right island: tray, phone, weather, status, clock, power ───────
        Item {
            id: statusIsland
            anchors.right: parent.right
            anchors.rightMargin: bar.edgePad
            width: rightRow.implicitWidth + bar.islandPad * 2
            height: parent.height

            Prism {
                anchors.fill: parent
                anchors.topMargin: bar.islandInset - 1
                anchors.bottomMargin: bar.islandInset + 1
                visible: bar.islands && !Theme.roundCorners   // 3.10.0: Islands style
                strong: true
                cut: bar.islandCut
                facets: true
            }
            Rectangle {
                anchors.fill: parent
                anchors.topMargin: bar.islandInset - 1
                anchors.bottomMargin: bar.islandInset + 1
                visible: bar.islands && Theme.roundCorners
                radius: bar.islandRadius
                color: Theme.panel
                border.width: 1
                border.color: Theme.edge
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: bar.islandRadius - 1
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.07) }
                        GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0.0) }
                    }
                }
            }

            RowLayout {
                id: rightRow
                anchors.right: parent.right
                anchors.rightMargin: bar.islandPad
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Repeater {
                    model: SystemTray.items
                    delegate: IconButton {
                        required property var modelData
                        implicitWidth: 32
                        implicitHeight: 32
                        id: trayBtn
                        // 2.0.3: tray apps' menus open in the Vertex style, like every taskbar menu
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
                            colorizationColor: Theme.text
                            brightness: 1.0
                        }
                    }
                }

                Rectangle {
                    visible: SystemTray.items.values.length > 0
                    implicitWidth: 1
                    implicitHeight: 22
                    color: Theme.edge
                    Layout.leftMargin: 4
                    Layout.rightMargin: 4
                }

                // Phone link (1.4.0): a chip per paired phone; click to open Phone link (2.0.1: a Vertex 2 window).
                Repeater {
                    model: Phone.list
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool on: Phone.isShown(modelData.id)
                        implicitWidth: chipRow.implicitWidth + 20
                        implicitHeight: 34
                        radius: Theme.smallRadius
                        color: on ? Qt.rgba(0.36, 0.55, 1, 0.22) : (chipMouse.containsMouse ? Theme.hover : Qt.rgba(1, 1, 1, 0.05))
                        border.width: on ? 1 : 0
                        border.color: Qt.rgba(0.36, 0.55, 1, 0.5)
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
                                text: modelData.name
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 12
                                elide: Text.ElideRight
                                Layout.maximumWidth: 110
                            }
                            Icon { visible: !bar.roomy; facet: "phone"; size: 16 }
                            Text {
                                visible: modelData.battery >= 0
                                text: (bar.roomy ? "· " : "") + modelData.battery + "%"
                                color: Theme.text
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
                    visible: Weather.enabled && Weather.has
                    implicitWidth: weatherRow.implicitWidth + 22
                    implicitHeight: bar.btn - 2
                    radius: 12
                    color: Ui.weatherOpen ? Qt.rgba(0.36, 0.55, 1, 0.18) : (weatherMouse.containsMouse ? Theme.hover : "transparent")
                    border.width: Ui.weatherOpen ? 1 : 0
                    border.color: Qt.rgba(0.36, 0.55, 1, 0.45)
                    opacity: Weather.stale ? 0.6 : 1
                    Behavior on color { ColorAnimation { duration: Theme.anim } }
                    Row {
                        id: weatherRow
                        anchors.centerIn: parent
                        spacing: 7
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            facet: Weather.has ? "weather-" + Weather.data.current.icon : "weather-cloudy"
                            size: 20
                            tint: Theme.text
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Weather.has ? Weather.data.current.temp + "°" : ""
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }
                        Text {
                            visible: bar.roomy && text !== ""
                            anchors.verticalCenter: parent.verticalCenter
                            text: Weather.has && Weather.data.place ? Weather.data.place : ""
                            color: Theme.dim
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
                    Rectangle {
                        // hover card: condition and today's high/low
                        visible: weatherMouse.containsMouse && !Ui.weatherOpen && Weather.has
                        anchors.bottom: parent.top
                        anchors.bottomMargin: 12
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: tipText.implicitWidth + 24
                        height: 32
                        radius: 10
                        color: Theme.panelStrong
                        border.width: 1
                        border.color: Theme.edge
                        Text {
                            id: tipText
                            anchors.centerIn: parent
                            text: Weather.has ? Weather.data.current.word + " · H " + Weather.data.high + "°  L " + Weather.data.low + "°" : ""
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                    }
                }

                // 2.0.3: update icon, shown only while there's an update to get or finish.
                // Click opens Updates; right-click has the update options.
                IconButton {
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
                    tint: state2 === "downloading" ? Theme.dim : Theme.text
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
                    Rectangle {
                        // hover card
                        visible: updateHover.hovered && !Ui.updatesOpen && !Ui.menuOpen
                        anchors.bottom: parent.top
                        anchors.bottomMargin: 12
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: updTip.implicitWidth + 24
                        height: 32
                        radius: Theme.cornerR(10, 2)
                        color: Theme.panelStrong
                        border.width: 1
                        border.color: Theme.edge
                        Text {
                            id: updTip
                            anchors.centerIn: parent
                            text: updateBtn.state2 === "ready" ? "Vertex OS " + Updates.stagedVersion + " is ready · restart to finish"
                                : updateBtn.state2 === "downloading" ? (Updates.progress >= 0 ? "Downloading update · " + Math.round(Updates.progress * 100) + "%" : "Downloading update…")
                                : "Update available" + (Updates.availableVersion !== "" ? " · Vertex OS " + Updates.availableVersion : "")
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                    }
                    HoverHandler { id: updateHover }
                }

                // Status: one button opens the control deck. Scroll to change volume.
                IconButton {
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
                            size: 18
                            tint: Net.online || Net.wired || Net.activeSsid !== "" ? Theme.text : Theme.warn
                        }
                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 5
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: Audio.icon
                                names: ["audio-volume-high"]
                                facet: bar.volIcon
                                size: 18
                                tint: Theme.text
                            }
                            Text {
                                visible: bar.roomy
                                anchors.verticalCenter: parent.verticalCenter
                                text: Audio.ready ? Math.round(Audio.volume * 100) + "%" : ""
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 13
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
                                tint: Battery.percent <= 15 && !Battery.charging ? Theme.bad : Theme.text
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Battery.percent + "%"
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 13
                            }
                        }
                        Icon {
                            // Only shown when something needs attention (firewall off, threat found…)
                            visible: Security.status !== null && !Security.protectedOk
                            anchors.verticalCenter: parent.verticalCenter
                            names: ["security-medium-symbolic", "security-medium"]
                            facet: "shield-warn"
                            size: 18
                            tint: Theme.warn
                        }
                    }
                }

                // 3.6.0: screen recording: a red dot and how long, click to stop and save
                Rectangle {
                    id: recBtn
                    visible: bar.recSince > 0
                    implicitWidth: recRow.implicitWidth + 20
                    implicitHeight: bar.btn - 6
                    radius: 12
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
                            color: Theme.bad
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
                            color: Theme.text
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

                // Clock (1.6.0): time over date, lit Vertex edge. Click for the calendar.
                Rectangle {
                    id: clockBtn
                    implicitWidth: clockCol.implicitWidth + 30
                    implicitHeight: bar.btn - 2
                    radius: 12
                    color: Ui.calendarOpen ? Theme.lit(0.18) : (clockMouse.containsMouse ? Theme.hover : "transparent")
                    border.width: Ui.calendarOpen ? 1 : 0
                    border.color: Theme.lit(0.45)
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
                    // the Vertex edge: a short blue-to-violet line along the bottom, cut at the chevron angle
                    Canvas {
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.rightMargin: 10
                        anchors.bottomMargin: 2
                        width: Math.max(24, parent.width * 0.42)
                        height: 3
                        opacity: clockMouse.containsMouse || Ui.calendarOpen ? 1 : 0.6
                        onWidthChanged: requestPaint()
                        readonly property string accentKey: Theme.accentName + Theme.season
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
                        anchors.verticalCenterOffset: -2
                        spacing: -1
                        Text {
                            anchors.right: parent.right
                            text: Qt.formatDateTime(clock.date, Theme.timeFormat)
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }
                        Text {
                            visible: bar.width > 760
                            anchors.right: parent.right
                            text: Qt.formatDateTime(clock.date, "ddd MMM d")
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 11
                            font.letterSpacing: 0.3
                        }
                    }
                    MouseArea {
                        id: clockMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) { bar.menuAt(clockBtn, Menus.clock()); return; }
                            var p = clockBtn.mapToItem(null, clockBtn.width, 0);
                            Ui.calendarRight = p.x;
                            Ui.flyoutScreen = bar.screen;
                            Ui.toggleCalendar();
                        }
                    }
                    Rectangle {
                        // hover: the full date
                        visible: clockMouse.containsMouse && !Ui.calendarOpen
                        anchors.bottom: parent.top
                        anchors.bottomMargin: 12
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: fullDate.implicitWidth + 24
                        height: 32
                        radius: 10
                        color: Theme.panelStrong
                        border.width: 1
                        border.color: Theme.edge
                        Text {
                            id: fullDate
                            anchors.centerIn: parent
                            text: Qt.formatDateTime(clock.date, "dddd, MMMM d, yyyy")
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                    }
                }

                // Power menu
                IconButton {
                    id: powerBtn
                    implicitWidth: bar.btn
                    implicitHeight: bar.btn
                    active: Ui.powerOpen
                    icons: ["system-shutdown-symbolic", "system-shutdown"]
                    facet: "power"
                    iconSize: 19
                    tint: Theme.text
                    onClicked: Ui.togglePower()
                    onRightClicked: bar.menuAt(powerBtn, Menus.power())
                }
            }
        }
    }
}
