import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Start-up splash, shown once per login while the desktop settles: the Vertex
// mark building itself and "Welcome, <your name>" (no progress bar, 1.6.0).
// When it has faded away, the start-up sound plays. Click or press any key to skip.
PanelWindow {
    id: splash

    property real progress: 0
    property string name: ""
    visible: !Ui.splashDone

    // Your name as the account shows it (first word), or the account name.
    Process {
        running: true
        command: ["sh", "-c", "n=$(getent passwd \"$(id -un)\" | cut -d: -f5 | cut -d, -f1); n=${n%% *}; echo \"${n:-$(id -un)}\""]
        stdout: StdioCollector {
            onStreamFinished: { var n = this.text.trim(); splash.name = n.charAt(0).toUpperCase() + n.slice(1); }
        }
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "facet-splash"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function finish() {
        if (!fade.running && bg.opacity > 0) fade.start();
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: "#070a14" }
            GradientStop { position: 1; color: "#0b1024" }
        }

        Column {
            anchors.centerIn: parent
            spacing: 22

            FacetLogo {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 96
                height: 96
                progress: Math.min(1, splash.progress * 1.6)
                scale: 0.9 + 0.1 * Math.min(1, splash.progress * 1.6)
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: splash.name !== "" ? "Welcome, " + splash.name : "Welcome"
                color: Theme.text
                opacity: Math.min(1, splash.progress * 2)
                font.family: Theme.font
                font.pixelSize: 34
                font.weight: Font.DemiBold
                font.letterSpacing: 0.5
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: splash.finish()
        }
        focus: true
        Keys.onPressed: splash.finish()
    }

    NumberAnimation on progress {
        from: 0
        to: 1
        duration: 2600
        easing.type: Easing.InOutQuad
        running: splash.visible
        onFinished: splash.finish()
    }

    NumberAnimation {
        id: fade
        target: bg
        property: "opacity"
        to: 0
        duration: 450
        easing.type: Easing.OutCubic
        onFinished: {
            Ui.splashDone = true;
            // the start-up sound, once the splash is gone
            Quickshell.execDetached(["sh", "-c", "pw-play /usr/share/facet/sounds/startup.oga 2>/dev/null || paplay /usr/share/facet/sounds/startup.oga 2>/dev/null"]);
        }
    }
}
