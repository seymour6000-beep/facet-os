import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Vertex 3.0 (Niri): the volume pop-up when you press the volume keys (Plasma
// showed one on KDE). A small Prism bar above the taskbar, in the middle of the
// screen, that fades away after a moment. Not shown during the splash.
PanelWindow {
    id: osd

    property bool shown: false
    property bool armed: false        // ignore the first reading at start-up

    visible: shown && Ui.splashDone
    anchors.bottom: true
    margins.bottom: Theme.barHeight2 + 40
    implicitWidth: 380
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

    Prism {
        anchors.fill: parent
        strong: true
        cut: Theme.cutSmall
        revealed: osd.shown
        revealOrigin: Item.Bottom

        Row {
            anchors.centerIn: parent
            spacing: 16
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                facet: Audio.muted || Audio.volume <= 0.001 ? "vol-muted" : Audio.volume < 0.34 ? "vol-0" : Audio.volume < 0.67 ? "vol-1" : "vol-2"
                size: 22
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 240
                height: 6
                radius: Theme.cornerR(3, 1)
                color: Qt.rgba(1, 1, 1, 0.1)
                Rectangle {
                    width: parent.width * (Audio.muted ? 0 : Math.min(1, Audio.volume))
                    height: parent.height
                    radius: parent.radius
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: Theme.accent }
                        GradientStop { position: 1; color: Theme.accent2 }
                    }
                    Behavior on width { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: 40
                text: Audio.muted ? "Off" : Math.round(Audio.volume * 100)
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 15
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignRight
            }
        }
    }

    IpcHandler {
        target: "osd"
        function open(): void { osd.shown = true; hide.restart(); }
        function close(): void { osd.shown = false; }
    }
}
