import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Game mode bar (2.0.0): Super+G over a game opens a small bar at the bottom of
// the screen: Save a clip, FPS overlay, Do not disturb, Sound and Quit game.
// The game keeps running underneath. Esc, Super+G again, or a click outside
// closes it. Quit asks first, then closes the game's window the normal way
// (like its own close button), so the game can save.
PanelWindow {
    id: gb

    visible: Ui.gamebarOpen
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-gamebar"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // The window that was in front when the bar opened (the game), from the
    // taskbar's window list. Empty when nothing was in front.
    property string gameId: ""
    property string gameName: ""
    property bool confirmQuit: false
    property bool overlayOn: false
    property bool overlayOwn: false      // your own MangoHud setup: left alone
    property bool dndOn: false

    function prettyName(app) {
        var s = String(app || "");
        if (s.endsWith(".desktop")) s = s.substring(0, s.length - 8);
        var dot = s.lastIndexOf(".");
        if (dot >= 0 && dot < s.length - 1) s = s.substring(dot + 1);
        s = s.replace(/[_-]+/g, " ").trim();
        return s.length > 0 ? s.charAt(0).toUpperCase() + s.substring(1) : "";
    }
    function findGame() {
        gameId = "";
        gameName = "";
        var l = Windows.list || [];
        for (var i = 0; i < l.length; i++) {
            var w = l[i];
            if (w && w.active === true && w.id) {
                gameId = String(w.id);
                gameName = prettyName(w.app || w.cls);
            }
        }
    }
    function dismiss() { Ui.gamebarOpen = false; }

    onVisibleChanged: {
        confirmQuit = false;
        if (visible) {
            findGame();
            keys.forceActiveFocus();
            overlayStatus.running = true;
            dndStatus.running = true;
        }
    }

    function saveClip() {
        dismiss();
        clipDelay.restart();          // after the bar has gone, so it isn't in the clip's last frame
    }
    Timer {
        id: clipDelay
        interval: 250
        onTriggered: Ui.run(["facet-clips", "save"])
    }
    function toggleOverlay() {
        if (overlayOwn || overlaySet.running) return;
        overlaySet.command = ["facet-overlay", gb.overlayOn ? "off" : "on"];
        overlaySet.running = true;
    }
    function toggleDnd() {
        if (dndSet.running) return;
        dndSet.command = ["facet-dnd", gb.dndOn ? "off" : "on"];
        dndSet.running = true;
    }
    function quitGame() {
        var id = gameId;
        confirmQuit = false;
        dismiss();
        if (id !== "") Windows.run("close", [id], 0, 0);
    }

    Process {
        id: overlayStatus
        command: ["facet-overlay", "status"]
        stdout: StdioCollector {
            onStreamFinished: gb.overlayOn = this.text.trim() === "on"
        }
    }
    Process {
        id: overlaySet
        onExited: (exitCode, exitStatus) => {
            gb.overlayOwn = exitCode === 3;
            overlayStatus.running = true;
        }
    }
    Process {
        id: dndStatus
        command: ["facet-dnd", "status"]
        stdout: StdioCollector {
            onStreamFinished: gb.dndOn = this.text.trim() === "on"
        }
    }
    Process {
        id: dndSet
        onExited: (exitCode, exitStatus) => { dndStatus.running = true; }
    }

    // Invisible catcher (no darkening): click outside to close.
    MouseArea {
        anchors.fill: parent
        onClicked: gb.dismiss()
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                if (gb.confirmQuit) gb.confirmQuit = false; else gb.dismiss();
                event.accepted = true;
            } else if (event.key === Qt.Key_G && (event.modifiers & Qt.MetaModifier)) {
                gb.dismiss();
                event.accepted = true;
            }
        }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: bar.top
        anchors.bottomMargin: 12
        width: Math.min(gb.width - 40, 700)
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: "Super+G or Esc to close · the game keeps running"
        color: Theme.light ? "#c3cbe0" : Theme.dim
        font.family: Theme.font
        font.pixelSize: 15
    }

    // Alloy: dark glass, above the taskbar
    Item {
        id: bar
        width: Math.min(gb.width - 32, 1000)
        height: 112
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Theme.barHeight2 + 44

        SlantBox { anchors.fill: parent; round: 20; metal: false; color: Theme.plateTop; color2: Theme.plateBottom; edge: Theme.glows(0.35) }
        MouseArea { anchors.fill: parent }   // keep clicks inside

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 26
            anchors.rightMargin: 14
            anchors.topMargin: 14
            anchors.bottomMargin: 14
            spacing: 10

            FacetLogo {
                implicitWidth: 34
                implicitHeight: 34
                ink: Theme.plateText
            }
            ColumnLayout {
                Layout.preferredWidth: 150
                Layout.maximumWidth: 150
                spacing: 2
                Text {
                    Layout.fillWidth: true
                    text: "Game mode"
                    color: Theme.plateText
                    font.family: Theme.font
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    text: gb.gameName !== "" ? gb.gameName : "No game in front"
                    color: Theme.plateDim
                    font.family: Theme.font
                    font.pixelSize: 14
                    elide: Text.ElideRight
                }
            }

            // The four actions, or the "Quit?" question in their place.
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !gb.confirmQuit
                spacing: Theme.leanBy > 0 ? -8 : 8

                Repeater {
                    model: [
                        { id: "clip", label: "Save clip", icons: ["camera-video-symbolic", "media-record"], facet: "video" },
                        { id: "overlay", label: "Overlay", icons: ["view-statistics", "utilities-system-monitor"], facet: "activity" },
                        { id: "dnd", label: "Do not disturb", icons: ["notifications-disabled", "notification-disabled-symbolic"], facet: "bell-off" },
                        { id: "sound", label: "Sound", icons: [], facet: "" },
                        { id: "quit", label: "Quit game", icons: ["window-close-symbolic", "window-close"], facet: "close" }
                    ]
                    delegate: Item {
                        id: tile
                        required property var modelData
                        required property int index
                        readonly property bool off: modelData.id === "quit" && gb.gameId === ""
                        readonly property bool lit: (modelData.id === "overlay" && gb.overlayOn) || (modelData.id === "dnd" && gb.dndOn)
                        readonly property string sub: modelData.id === "clip" ? "Alt+F10"
                            : modelData.id === "overlay" ? (gb.overlayOwn ? "Your own setup" : (gb.overlayOn ? "On · Shift+F12" : "Off"))
                            : modelData.id === "dnd" ? (gb.dndOn ? "On" : "Off")
                            : ""
                        readonly property bool isSound: modelData.id === "sound"
                        Layout.fillWidth: !isSound
                        Layout.fillHeight: true
                        Layout.preferredWidth: isSound ? 190 : 100
                        Layout.maximumWidth: isSound ? 190 : 140
                        opacity: off ? 0.45 : 1
                        SlantBox {
                            anchors.fill: parent
                            round: 14
                            metal: false
                            color: tile.lit ? Theme.glow : tile.isSound ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, tm.pressed ? 0.26 : tm.containsMouse ? 0.20 : 0.11)
                        }

                        Column {
                            visible: !tile.isSound
                            anchors.centerIn: parent
                            width: parent.width - 12
                            spacing: 4
                            Icon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                names: tile.modelData.icons
                                facet: tile.modelData.facet
                                size: 20
                                tint: tile.lit ? "#04202c" : Theme.plateText
                            }
                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: tile.modelData.label
                                color: tile.lit ? "#04202c" : Theme.plateText
                                font.family: Theme.font
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                            }
                            Text {
                                width: parent.width
                                visible: tile.sub !== ""
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: tile.sub
                                color: tile.lit ? "#0b4253" : Theme.plateDim
                                font.family: Theme.font
                                font.pixelSize: 11
                            }
                        }
                        // Sound: volume slider in the tile
                        ColumnLayout {
                            visible: tile.isSound
                            anchors.fill: parent
                            anchors.margins: 10
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            spacing: 4
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Icon {
                                    facet: !Audio.ready || Audio.muted || Audio.volume <= 0.001 ? "vol-muted" : Audio.volume < 0.34 ? "vol-0" : Audio.volume < 0.67 ? "vol-1" : "vol-2"
                                    name: Audio.icon
                                    names: ["audio-volume-high"]
                                    size: 16
                                    tint: Audio.muted ? Theme.bad : Theme.plateText
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: "Sound"
                                    color: Theme.plateText
                                    font.family: Theme.font
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                Text {
                                    text: Audio.ready ? Math.round(Audio.volume * 100) + "%" : "–"
                                    color: Theme.plateDim
                                    font.family: Theme.font
                                    font.pixelSize: 12
                                }
                            }
                            FSlider {
                                Layout.fillWidth: true
                                value: Audio.volume
                                onMoved: v => Audio.setVolume(v)
                            }
                        }
                        MouseArea {
                            id: tm
                            anchors.fill: parent
                            hoverEnabled: true
                            visible: !tile.isSound
                            enabled: !tile.off
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var a = tile.modelData.id;
                                if (a === "clip") gb.saveClip();
                                else if (a === "overlay") gb.toggleOverlay();
                                else if (a === "dnd") gb.toggleDnd();
                                else if (a === "quit") gb.confirmQuit = true;
                            }
                        }
                    }
                }
            }

            // Quit? (in place of the buttons)
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: gb.confirmQuit
                spacing: 10
                Text {
                    Layout.fillWidth: true
                    text: "Quit " + (gb.gameName !== "" ? gb.gameName : "the game") + "? Anything not saved in the game may be lost."
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: Theme.plateText
                    font.family: Theme.font
                    font.pixelSize: 16
                }
                FButton {
                    danger: true
                    text: "Quit game"
                    onClicked: gb.quitGame()
                }
                FButton {
                    text: "Cancel"
                    onClicked: gb.confirmQuit = false
                }
            }
        }
    }
}
