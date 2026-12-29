import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Power panel (Alloy 2, 2.0.0): Lock, Sleep, Sign out, Restart, Shut down and
// Windows in one row, bottom-right above the taskbar. Lock and Sleep act straight
// away. Shut down must be HELD for a second (the button fills up; letting go
// early cancels), so it can't be clicked by accident. Restart, Sign out and
// Restart into Windows still count down 5 seconds with a Cancel button.
// Keyboard: arrows + Enter, Esc closes; Enter on Shut down is held too, or
// pressed a second time.
PanelWindow {
    id: pm

    visible: Ui.powerOpen
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    BackgroundEffect.blurRegion: Theme.glass && visible ? card.glassArea : null
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-power"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // hold: true = must be held (Shut down); wait: true = 5-second countdown first
    readonly property var actions: [
        { id: "lock",     label: "Lock",      icons: ["system-lock-screen-symbolic", "system-lock-screen"], facet: "lock", hold: false, wait: false, doing: "" },
        { id: "sleep",    label: "Sleep",     icons: ["system-suspend-symbolic", "system-suspend"], facet: "sleep",   hold: false, wait: false, doing: "" },
        { id: "logout",   label: "Sign out",  icons: ["system-log-out-symbolic", "system-log-out"], facet: "logout",   hold: false, wait: true,  doing: "Signing out" },
        { id: "restart",  label: "Restart",   icons: ["system-reboot-symbolic", "system-reboot"], facet: "restart",     hold: false, wait: true,  doing: "Restarting" },
        { id: "shutdown", label: "Shut down", icons: ["system-shutdown-symbolic", "system-shutdown"], facet: "power", hold: true,  wait: true,  doing: "Shutting down" },
        { id: "windows",  label: "Windows",   icons: ["computer-symbolic", "computer"], facet: "windows",     hold: false, wait: true,  doing: "Restarting into Windows" }
    ]
    readonly property int shutdownIndex: 4
    readonly property int holdMs: 1000

    property int selected: 0
    property var pending: null     // action counting down
    property int secondsLeft: 5
    property real holdProgress: 0  // 0..1 while Shut down is held
    property bool holding: false
    property bool enterArmed: false   // Enter pressed once on Shut down; a second Enter confirms
    property string hint: ""
    property string uptime: ""

    onVisibleChanged: {
        pending = null;
        selected = 0;
        stopHold();
        enterArmed = false;
        hint = "";
        countdown.stop();
        if (visible) {
            keys.forceActiveFocus();
            if (!uptimeProc.running) uptimeProc.running = true;
            if (Ui.powerPreset !== "") {
                // Opened from elsewhere on one action (e.g. "Restart now" for an
                // update): that was the choice, so start its countdown.
                for (var i = 0; i < actions.length; i++)
                    if (actions[i].id === Ui.powerPreset) { selected = i; start(actions[i]); }
            }
        }
        Ui.powerPreset = "";
    }

    function choose(it) {
        if (it.hold) {
            hint = "Hold Shut down for a second to turn off";
            hintReset.restart();
            return;
        }
        if (!it.wait) {
            Ui.powerOpen = false;
            Ui.run(["facet-power", it.id]);
            return;
        }
        start(it);
    }
    function start(it) {
        secondsLeft = 5;
        pending = it;
        countdown.restart();
    }
    function cancel() {
        countdown.stop();
        pending = null;
    }
    function now() {
        var it = pending;
        countdown.stop();
        pending = null;
        Ui.powerOpen = false;
        if (it) Ui.run(["facet-power", it.id]);
    }
    function shutDownNow() {
        stopHold();
        enterArmed = false;
        Ui.powerOpen = false;
        Ui.run(["facet-power", "shutdown"]);
    }
    function startHold() {
        if (pending !== null) return;
        selected = shutdownIndex;
        holding = true;
        holdTimer.restart();
        holdAnim.restart();
    }
    function stopHold() {
        holdTimer.stop();
        holdAnim.stop();
        holding = false;
        holdProgress = 0;
    }

    Timer {
        id: countdown
        interval: 1000
        repeat: true
        onTriggered: {
            pm.secondsLeft -= 1;
            if (pm.secondsLeft <= 0) pm.now();
        }
    }

    // The real "held long enough" check; the animation is only the picture.
    Timer {
        id: holdTimer
        interval: pm.holdMs
        onTriggered: if (pm.holding) pm.shutDownNow()
    }
    NumberAnimation {
        id: holdAnim
        target: pm
        property: "holdProgress"
        from: 0
        to: 1
        duration: pm.holdMs
    }

    Timer {
        id: hintReset
        interval: 3000
        onTriggered: { pm.hint = ""; pm.enterArmed = false; }
    }

    Process {
        id: uptimeProc
        command: ["cat", "/proc/uptime"]
        stdout: StdioCollector {
            onStreamFinished: {
                var secs = parseFloat(this.text);
                if (isNaN(secs)) { pm.uptime = ""; return; }
                var mins = Math.floor(secs / 60);
                var hrs = Math.floor(mins / 60);
                pm.uptime = "Up for " + (hrs > 0 ? hrs + " h " : "") + (mins % 60) + " min";
            }
        }
    }

    // Invisible catcher (no darkening): click outside to close (and cancel).
    MouseArea {
        anchors.fill: parent
        onClicked: { pm.cancel(); pm.stopHold(); Ui.powerOpen = false; }
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            var enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space;
            if (event.key === Qt.Key_Escape) {
                if (pm.pending) pm.cancel(); else { pm.stopHold(); Ui.powerOpen = false; }
                event.accepted = true;
            } else if (pm.pending) {
                if (enter) { pm.cancel(); event.accepted = true; }
            } else if (enter) {
                event.accepted = true;
                if (event.isAutoRepeat) return;
                if (pm.selected === pm.shutdownIndex) {
                    if (pm.enterArmed) { pm.shutDownNow(); return; }
                    pm.enterArmed = true;
                    pm.hint = "Keep holding, or press Enter again to shut down";
                    hintReset.restart();
                    pm.startHold();
                } else {
                    pm.choose(pm.actions[pm.selected]);
                }
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab || event.key === Qt.Key_Down) {
                pm.stopHold(); pm.enterArmed = false;
                pm.selected = (pm.selected + 1) % pm.actions.length; event.accepted = true;
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab || event.key === Qt.Key_Up) {
                pm.stopHold(); pm.enterArmed = false;
                pm.selected = (pm.selected + pm.actions.length - 1) % pm.actions.length; event.accepted = true;
            }
        }
        Keys.onReleased: event => {
            var enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space;
            if (enter && !event.isAutoRepeat && pm.holding) {
                pm.stopHold();
                event.accepted = true;
            }
        }
    }

    // Hint above the panel
    Text {
        z: 5                              // 2.0: on the card, across from its name
        anchors.top: card.top
        anchors.topMargin: Theme.lifts ? 24 : -30
        anchors.right: card.right
        anchors.rightMargin: 26
        width: card.width - 130
        horizontalAlignment: Text.AlignRight
        visible: pm.pending === null
        text: pm.hint !== "" ? pm.hint : (Theme.lifts && pm.uptime !== "" ? pm.uptime + "  ·  " : "") + "Hold Shut down for a second"
        color: Theme.lifts ? Theme.dim : Theme.text                 // (over the desktop: an outline keeps it readable on any picture)
        style: Theme.lifts ? Text.Normal : Text.Outline
        styleColor: Theme.panelStrong
        font.family: Theme.font
        font.pixelSize: 15
        elide: Text.ElideRight
    }

    LiftCard {          // 5.0: rises out of the taskbar's line of light
        id: card
        strong: true
        revealed: pm.visible
        revealOrigin: Item.BottomRight
        width: Math.min(pm.width - Theme.gap * 2, 640)
        height: body.implicitHeight + 40
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        anchors.bottomMargin: Theme.barHeight + Theme.gap + gap
        anchors.rightMargin: lifted ? 34 : Theme.gap
        radius: 24

        MouseArea { anchors.fill: parent }   // keep clicks inside

        ColumnLayout {
            id: body
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 20
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Text {
                    Layout.fillWidth: true
                    text: pm.pending ? pm.pending.doing + " in " + pm.secondsLeft + "…" : "Power"
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 19
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    visible: pm.pending === null && pm.uptime !== "" && !Theme.lifts      // (on the card it's in the line above)
                    text: pm.uptime
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 14
                }
            }

            Text {
                Layout.fillWidth: true
                visible: Updates.busy
                wrapMode: Text.WordWrap
                text: "An update is downloading right now. Restarting or shutting down stops it; it will start again later."
                color: Theme.warn
                font.family: Theme.font
                font.pixelSize: 16
            }

            // Six buttons in one row
            RowLayout {
                Layout.fillWidth: true
                visible: pm.pending === null
                spacing: Theme.halo ? -20 : 8
                Repeater {
                    model: pm.actions
                    delegate: Item {
                        id: big
                        required property var modelData
                        required property int index
                        readonly property bool sel: pm.selected === index
                        readonly property bool isHold: modelData.hold === true
                        readonly property int cutSize: Theme.roundCorners ? 0 : Theme.cutSmall
                        readonly property color fillColor: bm.pressed && !isHold ? Theme.pressed
                            : isHold ? (bm.containsMouse || sel ? Theme.acc(0.55) : Theme.acc(0.40))
                            : (bm.containsMouse || sel ? Theme.acc(0.22) : Theme.field)
                        readonly property color edgeColor: sel ? Theme.lit(0.8) : Theme.edge
                        Layout.fillWidth: true
                        Layout.preferredWidth: 90
                        implicitHeight: 96
                        scale: bm.pressed ? 0.97 : 1
                        Behavior on scale { NumberAnimation { duration: 90 } }

                        // Alloy: slanted plates; Shut down is the dark one
                        SlantBox {
                            visible: Theme.halo
                            anchors.fill: parent
                            anchors.leftMargin: 2
                            anchors.rightMargin: 2
                            slant: 28
                            round: 10
                            color: bm.containsMouse || big.sel ? Theme.accent : big.isHold ? Theme.plateTop : Theme.over(0.09)
                        }
                        Shape {
                            anchors.fill: parent
                            antialiasing: true
                            visible: big.cutSize > 0 && !Theme.halo
                            ShapePath {
                                strokeWidth: big.sel ? 2 : 1
                                strokeColor: big.edgeColor
                                fillColor: big.fillColor
                                PathPolyline {
                                    path: Theme.cutOutline(Theme.cornerStyle, big.cutSize, big.width, big.height)
                                }
                            }
                        }
                        Rectangle {
                            anchors.fill: parent
                            visible: big.cutSize === 0 && !Theme.halo
                            radius: Theme.cornerR(16, 2)
                            color: big.fillColor
                            border.width: big.sel ? 2 : 1
                            border.color: big.edgeColor
                        }

                        // Hold progress: fills from the bottom while Shut down is held
                        Item {
                            anchors.fill: parent
                            anchors.margins: 2
                            clip: true
                            visible: big.isHold && pm.holdProgress > 0
                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: parent.height * pm.holdProgress
                                radius: Theme.cornerR(14, 2)
                                gradient: Gradient {
                                    GradientStop { position: 0; color: Theme.accent }
                                    GradientStop { position: 1; color: Theme.accent2 }
                                }
                                opacity: 0.85
                            }
                        }

                        Column {
                            anchors.centerIn: parent
                            width: parent.width - 10
                            spacing: 8
                            Icon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                names: big.modelData.icons
                                facet: big.modelData.facet
                                size: 24
                                tint: Theme.halo && (big.isHold || big.sel || bm.containsMouse) ? "#ffffff" : Theme.text
                            }
                            Text {
                                width: parent.width - (Theme.halo ? 22 : 0)
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.horizontalCenterOffset: Theme.halo ? -5 : 0        // the plate leans: its lower half is further left
                                horizontalAlignment: Text.AlignHCenter
                                text: big.modelData.label
                                color: Theme.halo && (big.isHold || big.sel || bm.containsMouse) ? "#ffffff" : Theme.text
                                font.family: Theme.font
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                                fontSizeMode: Text.HorizontalFit
                                minimumPixelSize: 12
                                elide: Text.ElideRight
                            }
                        }
                        MouseArea {
                            id: bm
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: if (!pm.holding) pm.selected = big.index
                            onPressed: if (big.isHold) pm.startHold()
                            onReleased: if (big.isHold && pm.holding) {
                                pm.stopHold();
                                pm.hint = "Hold Shut down for a second to turn off";
                                hintReset.restart();
                            }
                            onCanceled: if (big.isHold) pm.stopHold()
                            onClicked: if (!big.isHold) pm.choose(big.modelData)
                        }
                    }
                }
            }

            // Countdown
            ColumnLayout {
                Layout.fillWidth: true
                visible: pm.pending !== null
                spacing: 14

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 10
                    radius: 5
                    color: Theme.field
                    Rectangle {
                        height: parent.height
                        radius: 5
                        width: parent.width * (pm.secondsLeft / 5)
                        color: Theme.accent
                        Behavior on width { NumberAnimation { duration: 950 } }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    visible: pm.pending !== null && pm.pending.id === "windows"
                    wrapMode: Text.WordWrap
                    text: "Your PC restarts once into Windows. You may be asked for your password."
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 16
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    FButton {
                        Layout.fillWidth: true
                        implicitHeight: 48
                        primary: true
                        text: "Cancel"
                        onClicked: pm.cancel()
                    }
                    FButton {
                        Layout.fillWidth: true
                        implicitHeight: 48
                        text: "Do it now"
                        onClicked: pm.now()
                    }
                }
            }
        }
    }
}
