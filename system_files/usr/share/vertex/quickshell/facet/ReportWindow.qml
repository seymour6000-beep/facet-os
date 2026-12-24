import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Review a bug report before sending it. Personal details are already removed;
// you can edit anything. "Send" sends it (4.1: once GitHub is connected, see
// ReportQuick.qml), or opens a pre-filled GitHub page in Chrome where you press
// Submit. Nothing is uploaded without you.
//   qs -p /usr/share/vertex/quickshell/facet/shell.qml ipc call report review /path/to/report.md  (see Ui.qml)
PanelWindow {
    id: win

    visible: Ui.reportShown
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "facet-report"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    function load(text) {
        var i = text.indexOf("\n---\n");
        if (i >= 0) {
            title.text = text.slice(0, i).trim();
            body.text = text.slice(i + 5);
        } else {
            title.text = "Problem report";
            body.text = text;
        }
    }

    // Each report has its own file name, so a new report always loads fresh.
    FileView {
        path: Ui.reportPath
        onLoaded: win.load(text())
    }

    // Invisible catcher (no darkening).
    MouseArea {
        anchors.fill: parent
        onClicked: Ui.reportShown = false
    }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Ui.reportShown = false       // 4.0
    }

    Glass {
        id: card
        strong: true
        revealed: win.visible
        width: Math.min(win.width - 40, 760)
        height: Math.min(win.height - 60, 720)
        anchors.centerIn: parent
        radius: 26

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 24
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Icon {
                    names: ["tools-report-bug-symbolic", "tools-report-bug", "dialog-warning"]
                    size: 26
                    facet: "bug"
                    tint: Theme.text
                }
                Text {
                    Layout.fillWidth: true
                    text: "Report a problem"
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 22
                    font.weight: Font.DemiBold
                }
                IconButton {
                    implicitWidth: 38
                    implicitHeight: 38
                    icons: ["window-close-symbolic", "window-close"]
                    facet: "close"
                    iconSize: 18
                    tint: Theme.text
                    onClicked: Ui.reportShown = false
                }
            }

            Text {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: "This report goes to Vertex's public bug list so it can be fixed. Network names, addresses, your name and passwords were removed. Check it and change anything you like."
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 14
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 46
                radius: Theme.cornerR(12, 4)
                color: Theme.field
                border.width: 1
                border.color: title.activeFocus ? Theme.accent : Theme.edge
                TextInput {
                    id: title
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                    clip: true
                    selectionColor: Theme.accent
                    Keys.onEscapePressed: Ui.reportShown = false
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: Theme.cornerR(14, 4)
                color: Theme.field
                border.width: 1
                border.color: Theme.edge
                Flickable {
                    id: flick
                    anchors.fill: parent
                    anchors.margins: 14
                    contentHeight: body.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    TextEdit {
                        id: body
                        width: flick.width
                        wrapMode: TextEdit.Wrap
                        color: Theme.text
                        selectionColor: Theme.accent
                        font.family: Theme.mono
                        font.pixelSize: 13
                        Keys.onEscapePressed: Ui.reportShown = false
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Item { Layout.fillWidth: true }
                FButton {
                    implicitHeight: 44
                    text: "Don't send"
                    onClicked: Ui.reportShown = false
                }
                FButton {
                    implicitHeight: 44
                    primary: true
                    text: "Send report"
                    onClicked: {
                        Ui.run(["facet-report", "send", title.text, body.text]);
                        Ui.reportShown = false;
                    }
                }
            }
        }
    }
}
