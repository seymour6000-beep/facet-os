import QtQuick

// A frosted-glass panel: translucent navy, soft edge, light sheen at the top.
Rectangle {
    id: glass
    property bool strong: false
    // Facet reveal (1.2.0): when `revealed` turns on, the panel springs in from
    // slightly smaller and a band of light sweeps across the glass.
    property bool revealed: true
    property int revealOrigin: Item.Center
    property real sweepX: -1

    transformOrigin: revealOrigin
    clip: true
    onRevealedChanged: if (revealed) revealAnim.restart()

    ParallelAnimation {
        id: revealAnim
        NumberAnimation { target: glass; property: "scale"; from: 0.94; to: 1; duration: Theme.motionNormal; easing.type: Easing.OutBack; easing.overshoot: 1.3 }
        NumberAnimation { target: glass; property: "opacity"; from: 0; to: 1; duration: Theme.motionFast; easing.type: Easing.OutCubic }
        NumberAnimation { target: glass; property: "sweepX"; from: -0.4; to: 1.4; duration: Theme.motionSlow; easing.type: Easing.OutCubic }
    }

    color: strong ? Theme.panelStrong : Theme.panel
    radius: Theme.radius
    border.width: 1
    border.color: Theme.edge

    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: glass.radius - 1
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.07) }
            GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0.0) }
        }
    }

    // the light sweep
    Rectangle {
        visible: glass.sweepX > -0.4 && glass.sweepX < 1.4
        y: 1
        height: glass.height - 2
        width: glass.width * 0.32
        x: glass.width * glass.sweepX - width / 2
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.5; color: Qt.rgba(0.75, 0.82, 1, 0.10) }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }
}
