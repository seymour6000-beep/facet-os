import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// Calendar flyout (1.6.0): click the taskbar clock. A month at a time, today
// lit in Alloy blue-violet; arrows (or the mouse wheel) for other months.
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
    BackgroundEffect.blurRegion: Theme.glass && visible ? card.glassArea : null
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

    LiftCard {          // 5.0: rises out of the taskbar's line of light
        id: card
        standoff: 10
        strong: true
        revealed: win.visible
        revealOrigin: Item.BottomRight
        radius: Theme.radius
        readonly property bool both: lifted && notes.visible          // Alloy: the calendar with your notifications beside it
        width: both ? 780 : 360
        height: body.implicitHeight + 40
        x: lifted ? (Ui.calendarMid < 0 || Ui.calendarMid - width / 2 < 60 ? 0 : Math.min(win.width - width, Ui.calendarMid - width / 2)) : Math.max(Theme.gap, Math.min(win.width - width - (lifted ? 34 : Theme.gap), (Ui.calendarRight > 0 ? Ui.calendarRight : win.width) - width + 8))
        y: win.height - Theme.barHeight - Theme.gap - height - gap

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onWheel: wheel => win.shift += wheel.angleDelta.y > 0 ? -1 : 1
        }

        ColumnLayout {
            id: body
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.margins: 20
            width: 320
            spacing: 14

            // Today, big
            ColumnLayout {
                spacing: 0
                Text {
                    text: Qt.formatDateTime(win.today, Theme.timeFormat)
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
                    font.pixelSize: 15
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
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                }
                Text {
                    visible: win.shift !== 0
                    text: "Today"
                    color: todayMouse.containsMouse ? Theme.text : Theme.accent
                    font.family: Theme.font
                    font.pixelSize: 14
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
                        width: body.width / 7
                        horizontalAlignment: Text.AlignHCenter
                        text: modelData
                        color: Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 12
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
                        width: body.width / 7
                        height: 36
                        Rectangle {
                            anchors.centerIn: parent
                            width: 32
                            height: 32
                            radius: Theme.cornerR(10)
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
                            font.pixelSize: 15
                            font.weight: modelData.isToday ? Font.DemiBold : Font.Normal
                        }
                    }
                }
            }
        }
    }

    // 3.3.0: notification history, just above the calendar (Alloy on Niri;
    // on KDE, Plasma keeps its own). Newest first; click one to remove it.
    Glass {
        id: notes
        visible: Quickshell.env("VERTEX_COMPOSITOR") === "niri"
        strong: true
        revealed: win.visible
        bare: card.both
        revealOrigin: Item.BottomRight
        radius: Theme.radius
        width: card.both ? card.width - 360 : card.width
        height: card.both ? card.height - 10 : Math.min(head.height + 40 + (Ui.notifyHistory.length > 0 ? list.contentHeight : 44), win.height - Theme.barHeight - card.height - 80)
        x: card.both ? card.x + 360 : card.x
        y: card.both ? card.y + 10 : card.y - height - 12

        MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton }

        RowLayout {
            id: head
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 18
            anchors.bottomMargin: 0
            height: 24
            Text {
                Layout.fillWidth: true
                text: "Notifications"
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 17
                font.weight: Font.DemiBold
            }
            Text {
                visible: Ui.notifyHistory.length > 0
                text: "Clear all"
                color: clearMouse.containsMouse ? Theme.text : Theme.accent
                font.family: Theme.font
                font.pixelSize: 14
                MouseArea {
                    id: clearMouse
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Ui.clearHistory()
                }
            }
        }
        Text {
            visible: Ui.notifyHistory.length === 0
            anchors.left: parent.left
            anchors.top: head.bottom
            anchors.leftMargin: 18
            anchors.topMargin: 10
            text: "No new notifications"
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 15
        }
        ListView {
            cacheBuffer: 0      // see Launcher.qml: rows made ahead, in the background, can take the desktop down
            id: list
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: head.bottom
            anchors.bottom: parent.bottom
            anchors.margins: 10
            anchors.topMargin: 10
            clip: true
            spacing: 6
            model: Ui.notifyHistory
            boundsBehavior: Flickable.StopAtBounds
            delegate: Rectangle {
                id: row
                required property var modelData
                width: list.width
                height: col.implicitHeight + 20
                color: rowMouse.containsMouse ? Theme.hover : Theme.over(0.035)
                radius: Theme.cornerR(8)
                Rectangle {
                    width: 2
                    height: parent.height
                    color: Theme.accent
                    opacity: 0.8
                }
                NotifyPic {
                    id: ico
                    x: 12
                    y: 12
                    width: 22
                    height: 22
                    sourceSize: Qt.size(44, 44)
                    fillMode: Image.PreserveAspectCrop
                    // 3.10.1: tries each picture in turn, never the pink "missing" one
                    sources: row.modelData.icons || (row.modelData.icon && row.modelData.icon.indexOf("image://icon/") !== 0
                             ? [{ src: row.modelData.icon, picture: false }] : [])
                }
                Column {
                    id: col
                    x: ico.visible ? 44 : 14
                    y: 10
                    width: parent.width - x - 34
                    spacing: 3
                    Text {
                        width: parent.width
                        text: row.modelData.summary
                        textFormat: Text.PlainText
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        visible: text !== ""
                        text: row.modelData.body
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 14
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }
                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: (row.modelData.app ? row.modelData.app + " · " : "") + Qt.formatDateTime(new Date(row.modelData.time), Theme.timeFormat)
                        color: Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 12
                    }
                }
                Text {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 10
                    visible: rowMouse.containsMouse || Theme.touch
                    text: "✕"
                    color: Theme.dim
                    font.pixelSize: 14
                }
                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Ui.removeHistory(row.modelData.stamp)
                }
            }
        }
    }
}
