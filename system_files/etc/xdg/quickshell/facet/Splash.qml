import QtQuick
import Quickshell
import Quickshell.Wayland

// Facet start-up splash, shown once per login while the desktop settles.
// Click or press any key to skip.
PanelWindow {
    id: splash

    property real progress: 0
    visible: !Ui.splashDone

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
                text: "Facet OS"
                color: Theme.text
                opacity: Math.min(1, splash.progress * 2)
                font.family: Theme.font
                font.pixelSize: 30
                font.weight: Font.DemiBold
                font.letterSpacing: 1
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 180
                height: 4
                radius: 2
                color: Qt.rgba(1, 1, 1, 0.10)
                Rectangle {
                    width: parent.width * splash.progress
                    height: parent.height
                    radius: 2
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: Theme.accent }
                        GradientStop { position: 1; color: Theme.accent2 }
                    }
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: splash.progress < 0.35 ? "Starting up" : (splash.progress < 0.7 ? "Connecting" : "Almost ready")
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 13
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
        onFinished: Ui.splashDone = true
    }
}
