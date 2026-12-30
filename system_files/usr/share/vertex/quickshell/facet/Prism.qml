import QtQuick

// A plain card with softly rounded corners, for the shell's small panels and the browser's.
// `strong` is the deeper one; `soft` is how round it is at most (0: square).
Item {
    id: prism
    property bool strong: false
    property bool revealed: true
    property int revealOrigin: Item.Center
    property real soft: 12
    property color fill: strong ? Theme.panelStrong : Theme.panel
    default property alias content: inner.data

    transformOrigin: revealOrigin
    onRevealedChanged: if (revealed) revealAnim.restart()

    // Alloy: panels slide up along the slant
    ParallelAnimation {
        id: revealAnim
        NumberAnimation { target: prism; property: "opacity"; from: 0; to: 1; duration: Theme.motionFast; easing.type: Easing.OutCubic }
        NumberAnimation { target: lift; property: "y"; from: Theme.reduceMotion ? 0 : 44; to: 0; duration: Theme.reduceMotion ? 0 : 280; easing.type: Easing.OutQuint }
    }
    transform: Translate { id: lift; y: 0; x: -y * Theme.leanBy }

    Rectangle {
        anchors.fill: parent
        radius: Math.min(prism.soft, height / 4)
        color: prism.fill
        border.width: 1
        border.color: Theme.edge
    }
    Item { id: inner; anchors.fill: parent }
}
