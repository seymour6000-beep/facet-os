import QtQuick

// A frosted-glass panel: translucent navy, soft edge, light sheen at the top.
Rectangle {
    id: glass
    property bool strong: false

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
}
