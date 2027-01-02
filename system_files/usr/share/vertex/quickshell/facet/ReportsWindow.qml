import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// 4.1: Your reports (Greg picked it from mock-ups): what you've sent and how far
// each one is. reports.py reads it from Alloy's public bug list.
PanelWindow {
    id: win

    property var items: []
    property bool looked: false
    property bool offline: false

    visible: Ui.reportsOpen
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    BackgroundEffect.blurRegion: Theme.glass && visible ? card.glassArea : null
    exclusionMode: ExclusionMode.Normal
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "vertex-reports"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    onVisibleChanged: if (visible) { if (!listProc.running) listProc.running = true; keys.forceActiveFocus(); }

    Process {
        id: listProc
        command: ["/usr/libexec/facet/reports.py", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var r = JSON.parse(text);
                    win.items = Array.isArray(r.items) ? r.items : [];
                    win.offline = r.ok !== true;
                } catch (e) { win.offline = true; }
                win.looked = true;
            }
        }
    }
    function stage(s) { return s === "fixed" || s === "closed" ? 3 : s === "fixing" ? 2 : 1; }
    function tone(s) { return s === "fixed" ? Theme.good : s === "fixing" ? Theme.warn : s === "closed" ? Theme.dim : Theme.accentLight; }
    function words(i) {
        return i.state === "fixed" ? (i.version ? "Fixed in " + i.version : "Fixed") : i.state === "fixing" ? "Being fixed" : i.state === "closed" ? "Closed" : "Sent";
    }
    function day(t) {
        var d = new Date(t * 1000);
        var now = new Date();
        if (d.toDateString() === now.toDateString()) return "Today, " + Qt.formatTime(d, Theme.timeFormat);
        return Qt.formatDate(d, d.getFullYear() === now.getFullYear() ? "MMM d" : "MMM d, yyyy");
    }

    MouseArea { anchors.fill: parent; onClicked: Ui.reportsOpen = false }
    Item { id: keys; anchors.fill: parent; focus: true; Keys.onEscapePressed: Ui.reportsOpen = false }

    WinFrame {
        id: card
        title: "Your reports"
        facet: "bug"
        revealed: win.visible
        onClosed: Ui.reportsOpen = false
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -24
        width: Math.min(win.width - 40, 860)
        height: Math.min(win.height - 60, 640)

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 30
            spacing: 16
            RowLayout {
                Layout.fillWidth: true
                spacing: 14
                Text { Layout.fillWidth: true; text: "Your reports"; color: Theme.text; font.family: Theme.font; font.pixelSize: 26; font.weight: Font.DemiBold }
                FButton { implicitHeight: 42; primary: true; text: "Report a problem"; onClicked: { Ui.reportsOpen = false; Ui.reportProblem(); } }
            }
            Text {
                Layout.fillWidth: true
                text: win.offline ? "Couldn't reach GitHub, so this may be out of date." : "Reports are looked at every Tuesday at 1 am. You'll get a pop-up when one is fixed."
                color: win.offline ? Theme.warn : Theme.dim
                font.family: Theme.font
                font.pixelSize: 17
                wrapMode: Text.WordWrap
            }
            ListView {
                cacheBuffer: 0      // see Launcher.qml: rows made ahead, in the background, can take the desktop down
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 12
                boundsBehavior: Flickable.StopAtBounds
                model: win.items
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    readonly property color tone: win.tone(modelData.state)
                    width: list.width
                    height: 104
                    radius: Theme.cornerR(14)
                    color: rowMouse.containsMouse ? Theme.hover : Theme.field
                    border.width: 1
                    border.color: modelData.state === "sent" ? Theme.lit(0.5) : Theme.edge
                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { Ui.reportsOpen = false; Ui.run(["facet-chrome", "https://github.com/seymour6000-beep/facet-os/issues/" + parseInt(row.modelData.number, 10)]); }
                    }
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 6
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 14
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text { Layout.fillWidth: true; text: row.modelData.title; textFormat: Text.PlainText; elide: Text.ElideRight; color: Theme.text; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.DemiBold }
                                Text { text: win.day(row.modelData.when); color: Theme.dim; font.family: Theme.font; font.pixelSize: 15 }
                            }
                            Rectangle { implicitWidth: 9; implicitHeight: 9; radius: 4.5; color: row.tone }
                            Text { text: win.words(row.modelData); color: row.tone; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
                        }
                        Item { Layout.fillHeight: true }
                        Row {
                            id: steps
                            Layout.fillWidth: true
                            spacing: 6
                            Repeater {
                                model: 3
                                Rectangle {
                                    required property int index
                                    width: (steps.width - 12) / 3
                                    height: 5
                                    radius: Theme.cornerR(2.5)
                                    color: index < win.stage(row.modelData.state) ? row.tone : Theme.over(0.12)
                                }
                            }
                        }
                    }
                }
                Text {
                    anchors.centerIn: parent
                    visible: list.count === 0
                    text: win.looked ? (win.offline ? "" : "Nothing reported yet.") : "Looking…"
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 17
                }
            }
        }
    }
}
