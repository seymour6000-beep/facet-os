import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Calendar flyout (1.6.0): click the taskbar clock. A month at a time, today
// lit in Vertex blue-violet; arrows (or the mouse wheel) for other months.
PanelWindow {
    id: win

    visible: Ui.calendarOpen
    screen: Ui.flyoutScreen
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-calendar"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    property int shift: 0      // months away from this month
    readonly property date today: clock.date
    readonly property date shown: new Date(today.getFullYear(), today.getMonth() + shift, 1)
    // 42 cells (6 weeks), weeks starting on Sunday as on Canadian calendars.
    readonly property var cells: {
        var first = new Date(shown.getFullYear(), shown.getMonth(), 1);
        var start = new Date(first.getFullYear(), first.getMonth(), 1 - first.getDay());
        var out = [];
        for (var i = 0; i < 42; i++) {
            var d = new Date(start.getFullYear(), start.getMonth(), start.getDate() + i);
            out.push({
                day: d.getDate(),
                inMonth: d.getMonth() === shown.getMonth(),
                isToday: d.getFullYear() === today.getFullYear() && d.getMonth() === today.getMonth() && d.getDate() === today.getDate()
            });
        }
        return out;
    }

    onVisibleChanged: {
        shift = 0;
        if (visible) keys.forceActiveFocus();
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: Ui.calendarOpen = false
    }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Ui.calendarOpen = false
        Keys.onLeftPressed: win.shift -= 1
        Keys.onRightPressed: win.shift += 1
    }

    Glass {
        id: card
        strong: true
        revealed: win.visible
        revealOrigin: Item.BottomRight
        radius: Theme.radius
        width: 360
        height: body.implicitHeight + 40
        x: Math.max(Theme.gap, Math.min(win.width - width - Theme.gap, (Ui.calendarRight > 0 ? Ui.calendarRight : win.width) - width + 8))
        y: win.height - Theme.barHeight - Theme.gap - height - 10

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onWheel: wheel => win.shift += wheel.angleDelta.y > 0 ? -1 : 1
        }

        ColumnLayout {
            id: body
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 20
            spacing: 14

            // Today, big
            ColumnLayout {
                spacing: 0
                Text {
                    text: Qt.formatDateTime(win.today, "h:mm AP")
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 34
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
                Text {
                    text: Qt.formatDateTime(win.today, "dddd, MMMM d, yyyy")
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 13
                }
            }

            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.edge }

            // Month + arrows
            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: Qt.formatDateTime(win.shown, "MMMM yyyy")
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }
                Text {
                    visible: win.shift !== 0
                    text: "Today"
                    color: todayMouse.containsMouse ? Theme.text : Theme.accent
                    font.family: Theme.font
                    font.pixelSize: 12
                    rightPadding: 8
                    MouseArea {
                        id: todayMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.shift = 0
                    }
                }
                IconButton {
                    implicitWidth: 30
                    implicitHeight: 30
                    facet: "back"
                    iconSize: 14
                    tint: Theme.text
                    onClicked: win.shift -= 1
                }
                IconButton {
                    implicitWidth: 30
                    implicitHeight: 30
                    facet: "next"
                    iconSize: 14
                    tint: Theme.text
                    onClicked: win.shift += 1
                }
            }

            // Day names
            Row {
                Repeater {
                    model: ["S", "M", "T", "W", "T", "F", "S"]
                    delegate: Text {
                        required property string modelData
                        width: (card.width - 40) / 7
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData
                        color: Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                }
            }

            // The month
            Grid {
                columns: 7
                Repeater {
                    model: win.cells
                    delegate: Item {
                        required property var modelData
                        width: (card.width - 40) / 7
                        height: 36
                        Rectangle {
                            anchors.centerIn: parent
                            width: 32
                            height: 32
                            radius: 10
                            visible: modelData.isToday
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: Theme.accent }
                                GradientStop { position: 1; color: Theme.accent2 }
                            }
                        }
                        Text {
                            anchors.centerIn: parent
                            text: modelData.day
                            color: modelData.isToday ? "#ffffff" : (modelData.inMonth ? Theme.text : Theme.faint)
                            opacity: modelData.inMonth ? 1 : 0.55
                            font.family: Theme.font
                            font.pixelSize: 13
                            font.weight: modelData.isToday ? Font.DemiBold : Font.Normal
                        }
                    }
                }
            }
        }
    }

    // Test-only preview picture of this window (FACET_SHOTS, 1.6.0).
    Connections {
        target: Ui
        function onShotRequested(name) {
            if (name === "calendar" && Ui.shotDir !== "")
                { var p = card.mapToItem(null, 0, 0); console.info("FACET-SHOTPOS calendar " + Math.round(p.x) + " " + Math.round(p.y) + " " + Math.round(card.width) + " " + Math.round(card.height)); var ok = card.grabToImage(function (r) { console.info("FACET-SHOTSAVE calendar " + r.saveToFile(Ui.shotDir + "/calendar.png")); }); console.info("FACET-SHOTGRAB calendar " + ok); }
        }
    }
}
