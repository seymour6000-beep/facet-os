import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.SystemTray
import QtQuick.Effects

// Floating glass taskbar along the bottom: Facet button, pinned apps and
// overview on the left; tray, status (opens the control deck), clock and the
// power button on the right.
PanelWindow {
    id: bar

    anchors {
        bottom: true
        left: true
        right: true
    }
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
    // Facet's own status icons (1.2.0)
    readonly property string netIcon: Net.wired ? "net-wired"
        : Net.activeSsid === "" ? "wifi-off"
        : "wifi-" + Math.max(0, Math.min(3, Math.round(Net.activeSignal / 33)))
    readonly property string volIcon: !Audio.ready || Audio.muted || Audio.volume <= 0.001 ? "vol-muted"
        : Audio.volume < 0.34 ? "vol-0" : Audio.volume < 0.67 ? "vol-1" : "vol-2"

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    // ── Right-click menus (1.4.0): the items live in Menus.qml ─────────────
    function menuAt(item, items) {
        var p = item.mapToItem(null, item.width / 2, 0);
        Ui.openMenu(items, p.x, bar.screen);
    }

    Glass {
        id: panel
        anchors.left: parent.left
        anchors.right: parent.right
        height: Theme.barHeight
        y: bar.shown ? 0 : bar.implicitHeight + 2
        Behavior on y { NumberAnimation { duration: Theme.anim + 60; easing.type: Easing.OutCubic } }
        anchors.leftMargin: Theme.gap
        anchors.rightMargin: Theme.gap
        radius: 16

        HoverHandler { id: panelHover }

        // Facet texture (1.4.0): a faint band of crystal facets and fine grain
        // across the glass, with a lit top edge. Drawn once, not animated.
        Canvas {
            id: texture
            anchors.fill: parent
            anchors.margins: 1
            opacity: 0.9
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                var ctx = getContext("2d");
                var w = width, h = height;
                ctx.reset();
                ctx.save();
                // keep everything inside the rounded glass
                var r = panel.radius - 1;
                ctx.beginPath();
                ctx.moveTo(r, 0); ctx.lineTo(w - r, 0); ctx.arcTo(w, 0, w, r, r);
                ctx.lineTo(w, h - r); ctx.arcTo(w, h, w - r, h, r);
                ctx.lineTo(r, h); ctx.arcTo(0, h, 0, h - r, r);
                ctx.lineTo(0, r); ctx.arcTo(0, 0, r, 0, r);
                ctx.closePath();
                ctx.clip();
                // crystal facets: alternating triangles, brighter towards the middle
                var step = 38;
                var seed = 7;
                function rnd() { seed = (seed * 16807) % 2147483647; return (seed - 1) / 2147483646; }
                for (var x = -step; x < w + step; x += step) {
                    var mid = 1 - Math.abs(x / w - 0.5) * 1.4;
                    for (var k = 0; k < 2; k++) {
                        var a = (0.018 + rnd() * 0.035) * Math.max(0.35, mid);
                        ctx.fillStyle = k === 0 ? Qt.rgba(0.70, 0.80, 1, a) : Qt.rgba(0.62, 0.50, 1, a * 0.8);
                        ctx.beginPath();
                        if (k === 0) { ctx.moveTo(x, h); ctx.lineTo(x + step / 2, 0); ctx.lineTo(x + step, h); }
                        else { ctx.moveTo(x + step / 2, 0); ctx.lineTo(x + step, h); ctx.lineTo(x + step * 1.5, 0); }
                        ctx.closePath();
                        ctx.fill();
                    }
                }
                // fine grain
                var dots = Math.min(9000, Math.floor(w * h / 22));
                for (var i = 0; i < dots; i++) {
                    ctx.fillStyle = Qt.rgba(1, 1, 1, 0.025 + rnd() * 0.045);
                    ctx.fillRect(Math.floor(rnd() * w), Math.floor(rnd() * h), 1, 1);
                }
                // lit top edge, fading out at the ends
                var grad = ctx.createLinearGradient(0, 0, w, 0);
                grad.addColorStop(0.0, Qt.rgba(1, 1, 1, 0));
                grad.addColorStop(0.5, Qt.rgba(0.80, 0.86, 1, 0.30));
                grad.addColorStop(1.0, Qt.rgba(1, 1, 1, 0));
                ctx.fillStyle = grad;
                ctx.fillRect(0, 0, w, 1);
                ctx.restore();
            }
        }

        // Right-click on an empty part of the taskbar.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onClicked: mouse => Ui.openMenu(Menus.bar(), mapToItem(null, mouse.x, 0).x, bar.screen)
        }

        // Left: Facet button, pinned apps, overview
        RowLayout {
            id: left
            anchors.left: parent.left
            anchors.leftMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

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

            Rectangle {
                implicitWidth: 1
                implicitHeight: 22
                color: Theme.edge
                Layout.leftMargin: 4
                Layout.rightMargin: 4
            }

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
                    dot: Apps.running[modelData.id] === true || Windows.has(modelData.id)
                    onClicked: if (!pinDrag.active) Apps.open(modelData.id)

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

        // Right: tray, status, clock, power
        RowLayout {
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            Repeater {
                model: SystemTray.items
                delegate: IconButton {
                    required property var modelData
                    implicitWidth: 32
                    implicitHeight: 32
                    onClicked: {
                        if (modelData.onlyMenu && modelData.hasMenu) {
                            var p = mapToItem(null, 0, 0);
                            modelData.display(bar, p.x, p.y - 4);
                        } else {
                            modelData.activate();
                        }
                    }
                    onRightClicked: {
                        if (modelData.hasMenu) {
                            var p = mapToItem(null, 0, 0);
                            modelData.display(bar, p.x, p.y - 4);
                        } else {
                            modelData.secondaryActivate();
                        }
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

            // Phone link (1.4.0): a chip per paired phone; click to put the phone on the desktop.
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
                        Icon { facet: "phone"; size: 16 }
                        Text {
                            text: modelData.battery >= 0 ? modelData.battery + "%" : modelData.name
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 12
                        }
                        Rectangle {
                            implicitWidth: 6
                            implicitHeight: 6
                            radius: 3
                            color: modelData.reachable ? Theme.good : Theme.faint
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

            // Status: one button opens the control deck. Scroll to change volume.
            IconButton {
                id: statusBtn
                implicitWidth: statusRow.implicitWidth + 22
                implicitHeight: bar.btn
                active: Ui.deckOpen
                dot: Updates.ready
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

            // Weather (1.6.0): crystal icon + temperature; click for the forecast.
            // Hidden until there's a first reading, or when switched off.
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

            // Clock (1.6.0): a slim glass pill, time over date, lit Vertex edge.
            // Click for the calendar.
            Rectangle {
                id: clockBtn
                implicitWidth: clockCol.implicitWidth + 30
                implicitHeight: bar.btn - 2
                radius: 12
                color: Ui.calendarOpen ? Qt.rgba(0.36, 0.55, 1, 0.18) : (clockMouse.containsMouse ? Theme.hover : Qt.rgba(1, 1, 1, 0.045))
                border.width: 1
                border.color: Ui.calendarOpen ? Qt.rgba(0.36, 0.55, 1, 0.45) : Theme.edge
                Behavior on color { ColorAnimation { duration: Theme.anim } }
                clip: true
                // the Vertex edge: a short blue-to-violet line along the bottom, cut at the chevron angle
                Canvas {
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 10
                    anchors.bottomMargin: 2
                    width: Math.max(24, parent.width * 0.42)
                    height: 3
                    opacity: clockMouse.containsMouse || Ui.calendarOpen ? 1 : 0.75
                    onWidthChanged: requestPaint()
                    onPaint: {
                        var ctx = getContext("2d");
                        ctx.reset();
                        var g = ctx.createLinearGradient(0, 0, width, 0);
                        g.addColorStop(0, "#8fb0ff");
                        g.addColorStop(0.55, "#5b8cff");
                        g.addColorStop(1, "#8b5cf6");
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
                        anchors.left: parent.left
                        text: Qt.formatDateTime(clock.date, "h:mm AP")
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        font.features: { "tnum": 1 }
                    }
                    Text {
                        visible: bar.width > 760
                        anchors.left: parent.left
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
