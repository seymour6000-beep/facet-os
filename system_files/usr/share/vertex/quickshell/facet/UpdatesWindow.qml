import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import "lib/logic.js" as Logic

// Alloy Updates. 3.7: a new version is an optional update, on a card of its own with its size and what's
// in it. You choose: download and install, or skip it. Also: your version, updating apps, letting
// new versions download by themselves, and going back a version.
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
    BackgroundEffect.blurRegion: Theme.glass && visible ? card.glassArea : null
    exclusionMode: ExclusionMode.Normal
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "facet-updates"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    property bool confirmRollback: false

    onVisibleChanged: {
        confirmRollback = false;
        if (!visible) Updates.whatsNewOpen = false;
        if (visible) {
            if (!Updates.working) Updates.message = "";
            Updates.refresh();
            Updates.checkServer();
            showNotes();
            keys.forceActiveFocus();
        }
    }
    // the notes go with what the card is about: the new version, or the one you're on
    readonly property string newVersion: Updates.ready ? Updates.stagedVersion : Updates.canDownload ? Updates.availableVersion : ""
    onNewVersionChanged: if (visible) showNotes()
    Connections {
        target: Updates
        function onReadyChanged() { if (win.visible) win.showNotes(); }      // a downloaded one brings its own notes
    }
    function showNotes() {
        if (newVersion !== "") Updates.showWhatsNew();
        else { Updates.whatsNewOpen = false; Updates.loadNotes(""); }
    }

    Timer {
        id: rollbackReset
        interval: 5000
        onTriggered: { win.confirmRollback = false; }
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

    // 2.0.0: `boxPath` outlines a box with softly rounded corners.
    function boxPath(w, h) {
        var r = 10;
        return "M" + r + " 0H" + (w - r) + "Q" + w + " 0 " + w + " " + r + "V" + (h - r) + "Q" + w + " " + h + " " + (w - r) + " " + h + "H" + r + "Q0 " + h + " 0 " + (h - r) + "V" + r + "Q0 0 " + r + " 0Z";
    }
    readonly property bool downloadingNow: (Updates.working && Updates.downloading) || Updates.busy
    readonly property bool progressKnown: Updates.downloading && Updates.progress >= 0
    readonly property bool offer: newVersion !== "" || downloadingNow

    WinFrame {
        id: card
        title: "Updates"
        facet: "update"
        revealed: win.visible
        onClosed: Ui.updatesOpen = false
        width: Math.min(win.width - 40, 860)
        height: Math.min(win.height - 110, 800)
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -24

        MouseArea { anchors.fill: parent }   // keep clicks inside

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 28
            spacing: 16

            // the version you're on
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text {
                        text: "You're on"
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 14
                    }
                    Text {
                        Layout.fillWidth: true
                        text: "Alloy OS " + Ui.version
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 28
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }
                }
                FButton {
                    implicitHeight: 40
                    enabled2: !Updates.working && !Updates.busy
                    text: "Update my apps"
                    onClicked: Updates.act("apps")
                }
                FButton {
                    implicitHeight: 40
                    enabled2: !Updates.working && !Updates.busy
                    text: "Check for updates"
                    onClicked: Updates.act("check")
                }
            }
            Text {
                Layout.fillWidth: true
                visible: text !== ""
                wrapMode: Text.WordWrap
                text: win.downloadingNow || (Updates.ready && !Updates.messageIsError) ? "" : Updates.message
                color: Updates.messageIsError ? Theme.bad : Theme.dim
                font.family: Theme.font
                font.pixelSize: 16
            }

            // the card: the optional update, or what's new in the version you're on
            Item {
                id: notesCard
                Layout.fillWidth: true
                Layout.fillHeight: true
                Shape {
                    anchors.fill: parent
                    antialiasing: true
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeWidth: win.offer ? 2 : 1
                        strokeColor: !win.offer ? Theme.edge : Updates.ready ? Theme.good : Theme.accent
                        fillColor: win.offer ? Theme.card : Theme.over(0.05)
                        PathSvg { path: win.boxPath(notesCard.width, notesCard.height) }
                    }
                }
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 22
                    spacing: 14
                    RowLayout {
                        visible: win.offer
                        Layout.fillWidth: true
                        spacing: 18
                        Item {
                            id: tile
                            implicitWidth: 76
                            implicitHeight: 76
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

                            readonly property bool idle: !win.downloadingNow && !Updates.ready
                            Icon {
                                visible: tile.idle
                                anchors.centerIn: parent
                                z: 1
                                facet: "update"
                                size: 36
                            }
                            Shape {
                                anchors.fill: parent
                                antialiasing: true
                                preferredRendererType: Shape.CurveRenderer
                                ShapePath {
                                    strokeWidth: 1.5
                                    strokeColor: Updates.ready ? Qt.rgba(0.2, 0.83, 0.6, 0.5) : Theme.edgeLit
                                    fillColor: Theme.field
                                    PathSvg { path: win.boxPath(tile.width, tile.height) }
                                }
                                // the empty chevron
                                ShapePath {
                                    strokeWidth: 1
                                    strokeColor: tile.idle ? "transparent" : Theme.over(0.14)
                                    fillColor: tile.idle ? "transparent" : Theme.over(0.07)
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
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: win.downloadingNow ? (Updates.phase === "install" ? "Nearly there" : "Downloading")
                                    : Updates.ready ? "Ready to install" : Updates.held ? "The version you went back from"
                                    : Updates.skipped ? "Optional update · you skipped it" : "Optional update"
                                color: Updates.ready ? Theme.good : Theme.accentLight
                                font.family: Theme.font
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                            }
                            Text {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: Updates.going ? Updates.other.name + " " + Updates.other.version : (Updates.ready ? Updates.readyName : "Alloy OS") + (win.newVersion !== "" ? " " + win.newVersion : "")
                                color: Theme.text
                                font.family: Theme.font
                                font.pixelSize: 26
                                font.weight: Font.Bold
                            }
                            Text {
                                Layout.fillWidth: true
                                visible: win.downloadingNow
                                text: (win.progressKnown && Updates.phase !== "install" ? Math.round(Updates.progress * 100) + "%  ·  " : "") + (Updates.progressText || "Getting ready…")
                                color: Theme.dim
                                font.family: Theme.font
                                font.pixelSize: 15
                                elide: Text.ElideRight
                            }
                        }
                        Text {
                            visible: !win.downloadingNow && !Updates.ready && Updates.availableSize > 0
                            text: Updates.sizeText(Updates.availableSize)
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 16
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: win.offer && !Updates.going ? "What's in it" : "What's new in " + Ui.version
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                    }
                    Item {
                        id: notesBox
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Rectangle {
                            visible: notesFlick.contentHeight > notesFlick.height
                            anchors.right: parent.right
                            anchors.rightMargin: -10
                            y: notesFlick.visibleArea.yPosition * notesFlick.height
                            width: 4
                            height: Math.max(24, notesFlick.visibleArea.heightRatio * notesFlick.height)
                            radius: Theme.cornerR(2)
                            color: Theme.lit(notesFlick.moving ? 0.6 : 0.25)
                            Behavior on color { ColorAnimation { duration: Theme.motionNormal } }
                        }
                        Flickable {
                            id: notesFlick
                            anchors.fill: parent
                            anchors.margins: 0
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
                    Text {
                        Layout.fillWidth: true
                        visible: win.offer
                        wrapMode: Text.WordWrap
                        text: win.downloadingNow ? (Updates.message !== "" ? Updates.message : "You can keep using your PC.")
                            : Updates.ready ? "Restart your PC to install it. Your apps and files won't change."
                            : "You don't have to take it. Your PC stays on " + Ui.version + " until you do."
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 16
                    }
                    RowLayout {
                        visible: win.offer && !(win.downloadingNow && !Updates.downloading)
                        Layout.fillWidth: true
                        spacing: 10
                        FButton {
                            visible: Updates.ready && !win.downloadingNow
                            primary: true
                            implicitHeight: 42
                            text: "Restart and install"
                            onClicked: Ui.restartForUpdate()
                        }
                        FButton {
                            visible: Updates.canDownload && !win.downloadingNow
                            primary: true
                            implicitHeight: 42
                            enabled2: !Updates.working
                            text: "Download and install"
                            onClicked: Updates.act("download")
                        }
                        FButton {
                            visible: Updates.offered && !win.downloadingNow
                            implicitHeight: 42
                            enabled2: !Updates.working
                            text: "Skip this version"
                            onClicked: Updates.skip()
                        }
                        FButton {
                            visible: Updates.downloading
                            implicitHeight: 42
                            enabled2: Updates.canStop
                            text: "Stop"
                            onClicked: Updates.stop()
                        }
                        FButton {
                            visible: Updates.moving !== ""
                            implicitHeight: 42
                            enabled2: !Updates.working
                            text: "Stay on Alloy"
                            onClicked: Updates.act("stay")
                        }
                        Item { Layout.fillWidth: true }
                    }
                }
            }

            // 3.8: the sister system, optional too. It shows when that one is really online
            Item {
                id: otherCard
                visible: Updates.other.name !== undefined && !Updates.ready && !win.downloadingNow
                Layout.fillWidth: true
                implicitHeight: otherRow.implicitHeight + 28
                SlantBox { anchors.fill: parent; slant: 0; round: 10; metal: false; color: Theme.over(0.05); edge: Theme.edge }
                RowLayout {
                    id: otherRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 22
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 18
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Text { text: "Optional"; color: Theme.accentLight; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold }
                        Text {
                            text: (Updates.other.name || "") + " " + (Updates.other.version || "") + (Updates.other.size > 0 ? "  ·  " + Updates.sizeText(Updates.other.size) : "")
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: 20
                            font.weight: Font.Bold
                        }
                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: (Updates.other.name === "Sunholm" ? "A system of its own, built on this one, with its own look." : "The system this one is built on.")
                                + " Your files, apps and games stay. Make a backup first, and you can come back the same way."
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 15
                        }
                    }
                    FButton { implicitHeight: 42; enabled2: !Updates.working && !Updates.busy; text: "Switch to " + (Updates.other.name || ""); onClicked: Updates.act("other") }
                }
            }

            // new versions by themselves, or only when you choose
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: "Download new versions by themselves"
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 17
                        font.weight: Font.DemiBold
                    }
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        text: Updates.autoOn ? "On: a pop-up tells you when one is ready to install. Not during a game or on a phone's hotspot."
                                             : "Off: Alloy tells you about a new version and waits for you to choose it."
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 15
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
                    color: win.confirmRollback ? Theme.warn : Theme.accentLight
                    font.family: Theme.font
                    font.pixelSize: 15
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
            }
        }
    }
}
