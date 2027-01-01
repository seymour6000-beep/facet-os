import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Alloy 3.0 (Niri): the volume pop-up when you press the volume keys (Plasma
// showed one on KDE). A small bar above the taskbar, in the middle of the
// screen, that fades away after a moment. Not shown during the splash.
PanelWindow {
    id: osd

    property bool shown: false
    property bool armed: false        // ignore the first reading at start-up

    visible: shown
    anchors.bottom: true
    margins.bottom: Theme.barHeight2 + 40
    implicitWidth: 430
    implicitHeight: 64
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "vertex-osd"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    function poke() {
        // 4.0: not while you're moving the slider that's right in front of you
        if (!armed || Ui.deckOpen || (Ui.settingsOpen && Ui.settingsPage === "sound")) return;
        shown = true;
        hide.restart();
    }
    Connections {
        target: Audio
        function onVolumeChanged() { osd.poke(); }
        function onMutedChanged() { osd.poke(); }
    }
    Timer { interval: 3000; running: true; onTriggered: osd.armed = true }
    Timer { id: hide; interval: Quickshell.env("FACET_SMOKE") === "1" ? 8000 : 1600; onTriggered: osd.shown = false }

    // Alloy: dark glass, and the volume as a line that fills
    Item {
        id: face
        anchors.fill: parent
        opacity: osd.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
        property real drop: osd.shown || Theme.reduceMotion ? 0 : 26
        Behavior on drop { NumberAnimation { duration: 240; easing.type: Easing.OutQuint } }
        transform: Translate { y: face.drop; x: -face.drop * Theme.leanBy }
        readonly property real level: Audio.muted ? 0 : Math.min(1, Audio.volume)

        SlantBox {
            anchors.fill: parent
            round: 20
            metal: false
            color: Theme.plateTop
            color2: Theme.plateBottom
            edge: Theme.glows(0.35)
        }
        Icon {
            id: osdIcon
            x: 28
            anchors.verticalCenter: parent.verticalCenter
            facet: Audio.muted || Audio.volume <= 0.001 ? "vol-muted" : Audio.volume < 0.34 ? "vol-0" : Audio.volume < 0.67 ? "vol-1" : "vol-2"
            size: 24
            tint: Theme.plateText
        }
        Rectangle {
            id: way
            anchors.left: osdIcon.right
            anchors.leftMargin: 18
            anchors.right: parent.right
            anchors.rightMargin: 92
            anchors.verticalCenter: parent.verticalCenter
            height: 8
            radius: 4
            color: Qt.rgba(1, 1, 1, 0.16)
            Rectangle { width: face.level > 0 ? Math.max(8, parent.width * face.level) : 0; height: 8; radius: 4; color: Theme.glow; Behavior on width { NumberAnimation { duration: Theme.motionFast } } }
        }
        Text {
            anchors.right: parent.right
            anchors.rightMargin: 28
            anchors.verticalCenter: parent.verticalCenter
            text: Audio.muted ? "Off" : Math.round(Audio.volume * 100)
            color: Theme.plateText
            font.family: Theme.font
            font.pixelSize: 20
            font.weight: Font.DemiBold
        }
    }

    IpcHandler {
        target: "osd"
        function open(): void { osd.shown = true; hide.restart(); }
        function close(): void { osd.shown = false; }
    }
}
