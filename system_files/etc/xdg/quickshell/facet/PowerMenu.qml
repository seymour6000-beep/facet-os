import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Power menu: six big buttons. Lock and Sleep act straight away; Shut down,
// Restart, Sign out and Restart into Windows count down 5 seconds first with a
// Cancel button, so a misclick is harmless. Arrow keys + Enter work, Esc closes.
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
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-power"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property var actions: [
        { id: "shutdown", label: "Shut down",  icons: ["system-shutdown-symbolic", "system-shutdown"], facet: "power", wait: true,  doing: "Shutting down" },
        { id: "restart",  label: "Restart",    icons: ["system-reboot-symbolic", "system-reboot"], facet: "restart",     wait: true,  doing: "Restarting" },
        { id: "sleep",    label: "Sleep",      icons: ["system-suspend-symbolic", "system-suspend"], facet: "sleep",   wait: false, doing: "" },
        { id: "lock",     label: "Lock",       icons: ["system-lock-screen-symbolic", "system-lock-screen"], facet: "lock", wait: false, doing: "" },
        { id: "logout",   label: "Sign out",   icons: ["system-log-out-symbolic", "system-log-out"], facet: "logout",   wait: true,  doing: "Signing out" },
        { id: "windows",  label: "Restart into Windows", icons: ["computer-symbolic", "computer"], facet: "windows",     wait: true,  doing: "Restarting into Windows" }
    ]

    property int selected: 0
    property var pending: null     // action counting down
    property int secondsLeft: 5

    onVisibleChanged: {
        pending = null;
        selected = 0;
        if (visible) {
            keys.forceActiveFocus();
            if (Ui.powerPreset !== "") {
                for (var i = 0; i < actions.length; i++)
                    if (actions[i].id === Ui.powerPreset) choose(actions[i]);
            }
        }
        Ui.powerPreset = "";
    }

    function choose(it) {
        if (!it.wait) {
            Ui.powerOpen = false;
            Ui.run(["facet-power", it.id]);
            return;
        }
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

    Timer {
        id: countdown
        interval: 1000
        repeat: true
        onTriggered: {
            pm.secondsLeft -= 1;
            if (pm.secondsLeft <= 0) pm.now();
        }
    }

    // Invisible catcher (no darkening): click outside to close (and cancel).
    MouseArea {
        anchors.fill: parent
        onClicked: { pm.cancel(); Ui.powerOpen = false; }
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                if (pm.pending) pm.cancel(); else Ui.powerOpen = false;
                event.accepted = true;
            } else if (pm.pending) {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { pm.cancel(); event.accepted = true; }
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) {
                pm.selected = (pm.selected + 1) % pm.actions.length; event.accepted = true;
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) {
                pm.selected = (pm.selected + pm.actions.length - 1) % pm.actions.length; event.accepted = true;
            } else if (event.key === Qt.Key_Down) {
                pm.selected = Math.min(pm.actions.length - 1, pm.selected + 3); event.accepted = true;
            } else if (event.key === Qt.Key_Up) {
                pm.selected = Math.max(0, pm.selected - 3); event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                pm.choose(pm.actions[pm.selected]); event.accepted = true;
            }
        }
    }

    Glass {
        id: card
        strong: true
        revealed: pm.visible
        width: Math.min(pm.width - 40, 640)
        height: body.implicitHeight + 48
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -Math.round(Theme.barHeight / 2)
        radius: 28

        MouseArea { anchors.fill: parent }   // keep clicks inside

        ColumnLayout {
            id: body
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 24
            spacing: 18

            Text {
                Layout.fillWidth: true
                text: pm.pending ? pm.pending.doing + " in " + pm.secondsLeft + "…" : "Power"
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 22
                font.weight: Font.DemiBold
            }

            Text {
                Layout.fillWidth: true
                visible: Updates.busy
                wrapMode: Text.WordWrap
                text: "An update is downloading right now. Restarting or shutting down stops it; it will start again later."
                color: Theme.warn
                font.family: Theme.font
                font.pixelSize: 14
            }

            // Six big buttons
            GridLayout {
                Layout.fillWidth: true
                visible: pm.pending === null
                columns: 3
                rowSpacing: 12
                columnSpacing: 12
                Repeater {
                    model: pm.actions
                    delegate: Rectangle {
                        id: big
                        required property var modelData
                        required property int index
                        readonly property bool sel: pm.selected === index
                        Layout.fillWidth: true
                        implicitHeight: 118
                        radius: 20
                        color: bm.pressed ? Theme.pressed
                             : (bm.containsMouse || sel ? Qt.rgba(0.36, 0.55, 1, 0.22) : Theme.field)
                        border.width: sel ? 2 : 1
                        border.color: sel ? Qt.rgba(0.36, 0.55, 1, 0.7) : Theme.edge
                        Behavior on color { ColorAnimation { duration: Theme.anim } }
                        scale: bm.pressed ? 0.97 : 1
                        Behavior on scale { NumberAnimation { duration: 90 } }

                        Column {
                            anchors.centerIn: parent
                            width: parent.width - 16
                            spacing: 10
                            Icon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                names: big.modelData.icons
                                facet: big.modelData.facet
                                size: 34
                                tint: Theme.text
                            }
                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                text: big.modelData.label
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                            }
                        }
                        MouseArea {
                            id: bm
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: pm.selected = big.index
                            onClicked: pm.choose(big.modelData)
                        }
                    }
                }
            }

            // Countdown
            ColumnLayout {
                Layout.fillWidth: true
                visible: pm.pending !== null
                spacing: 16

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
                    font.pixelSize: 14
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    FButton {
                        Layout.fillWidth: true
                        implicitHeight: 52
                        primary: true
                        text: "Cancel"
                        onClicked: pm.cancel()
                    }
                    FButton {
                        Layout.fillWidth: true
                        implicitHeight: 52
                        text: "Do it now"
                        onClicked: pm.now()
                    }
                }
            }
        }
    }
}
