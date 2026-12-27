import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import "lib/logic.js" as Logic

// Alloy Updates (redrawn for Alloy 2 in 2.0.0): your version and what's new, check / download / restart,
// app updates, automatic updates on or off, and going back a version.
PanelWindow {
    id: win

    visible: Ui.updatesOpen
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "facet-updates"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    property bool confirmRollback: false
    property bool confirmVertex: false

    onVisibleChanged: {
        confirmRollback = false;
        confirmVertex = false;
        if (!visible) Updates.whatsNewOpen = false;
        if (visible) {
            Updates.refresh();
            Updates.checkServer();
            if (!Updates.whatsNewOpen && (Updates.notesVersion === "" || Updates.notes === ""))
                Updates.loadNotes(Updates.stagedVersion);
            keys.forceActiveFocus();
        }
    }

    Timer {
        id: rollbackReset
        interval: 5000
        onTriggered: { win.confirmRollback = false; win.confirmVertex = false; }
    }

    // Invisible catcher (no darkening): click outside to close.
    MouseArea {
        anchors.fill: parent
        onClicked: Ui.updatesOpen = false
    }
    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Ui.updatesOpen = false
    }

    // 2.0.0: drawn in the Alloy 2 style. `cutPath` outlines a box with the
    // logo-angle cuts at top-left and bottom-right (square when corners are rounded).
    function cutPath(c, w, h) {
        return Theme.cutOutline(Theme.cornerStyle, c, w, h);   // 3.8.0: follows the corner style
    }
    readonly property bool downloadingNow: (Updates.working && Updates.downloading) || Updates.busy
    readonly property bool progressKnown: Updates.downloading && Updates.progress >= 0
    readonly property string shownVersion: Updates.ready ? Updates.stagedVersion
                                         : Updates.canDownload ? Updates.availableVersion : Ui.version

    Glass {
        id: card
        strong: true
        revealed: win.visible
        width: Math.min(win.width - 40, 860)
        height: Math.min(win.height - 60, 760)
        anchors.centerIn: parent
        radius: 26

        MouseArea { anchors.fill: parent }   // keep clicks inside

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 28
            spacing: 16

            // Title bar
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Icon {
                    names: ["system-software-update-symbolic", "system-software-update"]
                    size: 18
                    facet: "update"
                    tint: Theme.text
                }
                Text {
                    Layout.fillWidth: true
                    text: "Alloy Updates"
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                }
                IconButton {
                    implicitWidth: 36
                    implicitHeight: 36
                    icons: ["window-close-symbolic", "window-close"]
                    facet: "close"
                    iconSize: 18
                    tint: Theme.text
                    onClicked: Ui.updatesOpen = false
                }
            }

            // Status: the progress chevron, then the version and what's happening.
            RowLayout {
                Layout.fillWidth: true
                spacing: 22

                Item {
                    id: tile
                    implicitWidth: 108
                    implicitHeight: 108
                    readonly property real c: Theme.roundCorners ? 0 : Theme.cutSmall + 6
                    // How much of the chevron is lit: the download's progress, a
                    // moving band while the size isn't known yet, all of it when ready.
                    property real sweep: 0
                    readonly property bool sweeping: win.visible && win.downloadingNow && !win.progressKnown
                    readonly property real fill: win.progressKnown ? Updates.progress
                                               : Updates.ready ? 1 : 0
                    function chevron(w, h) {       // the slanted bar of the Alloy mark
                        return [Qt.point(w * 0.22, h * 0.76), Qt.point(w * 0.52, h * 0.24), Qt.point(w * 0.78, h * 0.24), Qt.point(w * 0.48, h * 0.76), Qt.point(w * 0.22, h * 0.76)];
                    }

                    NumberAnimation on sweep {
                        from: 0
                        to: 1
                        duration: 1400
                        loops: Animation.Infinite
                        running: tile.sweeping
                    }

                    Shape {
                        anchors.fill: parent
                        antialiasing: true
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeWidth: 1.5
                            strokeColor: Updates.ready ? Qt.rgba(0.2, 0.83, 0.6, 0.5) : Theme.edgeLit
                            fillColor: Theme.field
                            PathPolyline { path: win.cutPath(tile.c, tile.width, tile.height) }
                        }
                        // the empty chevron
                        ShapePath {
                            strokeWidth: 1
                            strokeColor: Theme.over(0.14)
                            fillColor: Theme.over(0.07)
                            PathPolyline { path: tile.chevron(tile.width, tile.height) }
                        }
                    }
                    // the lit part, filling left to right
                    Item {
                        id: litClip
                        clip: true
                        height: tile.height
                        x: tile.sweeping ? tile.sweep * (tile.width * 1.35) - tile.width * 0.35 : 0
                        width: tile.sweeping ? tile.width * 0.35 : tile.width * tile.fill
                        Behavior on width { enabled: win.progressKnown; NumberAnimation { duration: Theme.motionNormal } }
                        Shape {
                            x: -litClip.x
                            width: tile.width
                            height: tile.height
                            antialiasing: true
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeWidth: 0
                                strokeColor: "transparent"
                                fillGradient: LinearGradient {
                                    x1: 0; y1: 0; x2: tile.width; y2: 0
                                    GradientStop { position: 0; color: Updates.ready ? Theme.good : Theme.accent }
                                    GradientStop { position: 1; color: Updates.ready ? Theme.good : Theme.accent2 }
                                }
                                PathPolyline { path: tile.chevron(tile.width, tile.height) }
                            }
                        }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: tile.height * 0.72
                        text: win.progressKnown ? Math.round(Updates.progress * 100) + "%"
                            : win.downloadingNow ? "…"
                            : Updates.ready ? "Ready" : ""
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 17
                        font.weight: Font.Bold
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text {
                        Layout.fillWidth: true
                        text: win.downloadingNow ? "DOWNLOADING"
                            : Updates.ready ? "READY TO INSTALL"
                            : Updates.canDownload ? "UPDATE AVAILABLE"
                            : Updates.working ? "ONE MOMENT"
                            : "YOU'RE ON"
                        color: Updates.ready ? Theme.good : Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.6
                        elide: Text.ElideRight
                    }
                    Row {
                        spacing: 10
                        Text {
                            text: Updates.ready ? Updates.readyName : "Alloy OS"
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 30
                            font.weight: Font.Bold
                        }
                        Text {
                            text: win.shownVersion
                            color: Theme.accent
                            font.family: Theme.font
                            font.pixelSize: 30
                            font.weight: Font.Bold
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: Updates.working || Updates.message !== "" ? Updates.message
                            : Updates.busy ? "Downloading the update in the background…"
                            : Updates.ready ? "Restart your PC to install it. Your apps and files won't change."
                            : Updates.canDownload ? "Download it now. It installs the next time you restart your PC."
                            : Updates.autoOn ? "Alloy looks for updates every few minutes and downloads them for you." : "Automatic updates are off. Press Check for updates to look for one."
                        color: Updates.messageIsError ? Theme.bad : Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 14
                    }
                    // 1.3.3: download progress in words
                    Text {
                        Layout.fillWidth: true
                        visible: win.downloadingNow
                        text: win.progressKnown ? Math.round(Updates.progress * 100) + "%" + (Updates.progressText !== "" ? "  ·  " + Updates.progressText : "") : "Getting ready…"
                        color: Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                // 1.7.0: what's in the update that's downloaded or available
                FButton {
                    visible: Updates.ready || Updates.canDownload
                    implicitHeight: 40
                    text: "What's in this update"
                    onClicked: Updates.showWhatsNew()
                }
                FButton {
                    visible: Updates.ready
                    primary: true
                    implicitHeight: 40
                    text: "Restart and install"
                    onClicked: Ui.restartForUpdate()
                }
                FButton {
                    visible: !Updates.ready && Updates.canDownload
                    primary: true
                    implicitHeight: 40
                    enabled2: !Updates.working && !Updates.busy
                    text: "Download"
                    onClicked: Updates.act("download")
                }
                FButton {
                    visible: Updates.moving !== ""
                    implicitHeight: 40
                    enabled2: !Updates.working
                    text: "Stay on Alloy"
                    onClicked: Updates.act("stay")
                }
                FButton {
                    visible: !Updates.ready
                    implicitHeight: 40
                    enabled2: !Updates.working && !Updates.busy
                    text: "Check for updates"
                    onClicked: { Updates.act("check"); Updates.checkServer(); }
                }
                FButton {
                    implicitHeight: 40
                    enabled2: !Updates.working && !Updates.busy
                    text: "Update my apps"
                    onClicked: Updates.act("apps")
                }
                Item { Layout.fillWidth: true }
            }

            // What's new
            Text {
                Layout.fillWidth: true
                Layout.topMargin: 4
                text: (Updates.whatsNewOpen ? "What's in " + Updates.notesVersion + " (everything since " + Ui.version + ")"
                                            : "What's new" + (Updates.notesVersion !== "" ? " in " + Updates.notesVersion : "")).toUpperCase()
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 11
                font.weight: Font.DemiBold
                font.letterSpacing: 1.6
                elide: Text.ElideRight
            }
            Item {
                id: notesBox
                Layout.fillWidth: true
                Layout.fillHeight: true
                readonly property real c: Theme.roundCorners ? 0 : Theme.cutSmall
                Shape {
                    anchors.fill: parent
                    antialiasing: true
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeWidth: 1
                        strokeColor: Theme.edge
                        fillGradient: LinearGradient {
                            x1: 0; y1: 0; x2: notesBox.width; y2: notesBox.height
                            GradientStop { position: 0; color: Theme.over(0.07) }
                            GradientStop { position: 1; color: Theme.over(0.035) }
                        }
                        PathPolyline { path: win.cutPath(notesBox.c, notesBox.width, notesBox.height) }
                    }
                }
                Rectangle {
                    visible: notesFlick.contentHeight > notesFlick.height
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    y: 18 + notesFlick.visibleArea.yPosition * notesFlick.height
                    width: 4
                    height: Math.max(24, notesFlick.visibleArea.heightRatio * notesFlick.height)
                    radius: Theme.cornerR(2, 1)
                    color: Theme.lit(notesFlick.moving ? 0.6 : 0.25)
                    Behavior on color { ColorAnimation { duration: Theme.motionNormal } }
                }
                Flickable {
                    id: notesFlick
                    anchors.fill: parent
                    anchors.margins: 18
                    contentHeight: notesCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    onContentHeightChanged: contentY = 0
                    // 4.0: laid out as versions, headings and points with room to breathe
                    Column {
                        id: notesCol
                        width: notesFlick.width - 10
                        spacing: 9
                        Repeater {
                            model: Updates.notes !== "" ? Logic.noteBlocks(Updates.notes) : [{ kind: "text", html: "Loading…" }]
                            delegate: Item {
                                id: note
                                required property var modelData
                                required property int index
                                readonly property string kind: modelData.kind
                                readonly property bool point: kind === "bullet" || kind === "sub"
                                width: notesCol.width
                                height: noteText.implicitHeight + ((kind === "version" || kind === "heading") && index > 0 ? 10 : 0)
                                // the Alloy chevron as the point's mark
                                Shape {
                                    visible: note.point
                                    x: note.kind === "sub" ? 24 : 2
                                    y: 6
                                    width: 6
                                    height: 9
                                    antialiasing: true
                                    ShapePath {
                                        strokeWidth: 1.8
                                        strokeColor: note.kind === "sub" ? Theme.faint : Theme.accent
                                        fillColor: "transparent"
                                        PathPolyline { path: [Qt.point(1, 0.5), Qt.point(5, 4.5), Qt.point(1, 8.5)] }
                                    }
                                }
                                Text {
                                    id: noteText
                                    x: note.kind === "sub" ? 40 : note.point ? 18 : 0
                                    width: parent.width - x
                                    anchors.bottom: parent.bottom
                                    wrapMode: Text.WordWrap
                                    textFormat: Text.StyledText
                                    text: note.modelData.html
                                    color: note.kind === "heading" ? Theme.accentLight : note.kind === "version" || note.point ? Theme.text : Theme.dim
                                    font.family: Theme.font
                                    font.pixelSize: note.kind === "version" ? 19 : note.kind === "heading" ? 15 : 14
                                    font.weight: note.kind === "version" || note.kind === "heading" ? Font.DemiBold : Font.Normal
                                    lineHeight: 1.18
                                }
                            }
                        }
                    }
                }
            }

            // Automatic updates
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: "Install updates automatically"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                    }
                    // 1.2.5 fix: this line must wrap. In 1.2.4 it was too long to fit,
                    // which pushed the whole window wider than its glass (cut-off switch).
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: "Alloy looks for new versions every few minutes and downloads them for you. A pop-up tells you when one is ready to install."
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 13
                    }
                }
                FSwitch {
                    checked: Updates.autoOn
                    enabled2: !Updates.working
                    onToggled: checked => Updates.act(checked ? "auto-on" : "auto-off")
                }
            }

            // Go back a version
            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: win.confirmRollback ? "Click again to confirm. Your PC goes back to the previous version when you next restart (you'll need your password)."
                                              : "Problem with this version? Go back to the previous one"
                    color: win.confirmRollback ? Theme.warn : Theme.accent
                    font.family: Theme.font
                    font.pixelSize: 13
                    wrapMode: Text.WordWrap
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!win.confirmRollback) {
                                win.confirmRollback = true;
                                rollbackReset.restart();
                            } else {
                                win.confirmRollback = false;
                                Updates.act("rollback");
                            }
                        }
                    }
                }
                // the way back to Vertex, for as long as you like
                Text {
                    visible: Ui.cameFromVertex && Updates.moving === ""
                    text: win.confirmVertex ? "Click again to download Vertex" : "Go back to Vertex"
                    color: win.confirmVertex ? Theme.warn : Theme.accent
                    font.family: Theme.font
                    font.pixelSize: 13
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        enabled: !Updates.working
                        onClicked: {
                            if (!win.confirmVertex) { win.confirmVertex = true; rollbackReset.restart(); }
                            else { win.confirmVertex = false; Updates.act("vertex"); }
                        }
                    }
                }
            }
        }
    }
}
