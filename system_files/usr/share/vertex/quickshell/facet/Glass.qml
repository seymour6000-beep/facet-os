import QtQuick

// A panel: a clean card with softly rounded corners that slides up along the slant when
// `revealed` turns on.
Rectangle {
    id: glass
    property bool strong: false
    property bool revealed: true
    property int revealOrigin: Item.Center
    property bool bare: false            // nothing drawn (it's on another sheet already)

    transformOrigin: revealOrigin
    clip: true
    onRevealedChanged: if (revealed) revealAnim.restart()

    // Alloy: panels slide up along the slant
    ParallelAnimation {
        id: revealAnim
        NumberAnimation { target: glass; property: "opacity"; from: 0; to: 1; duration: Theme.motionFast; easing.type: Easing.OutCubic }
        NumberAnimation { target: lift; property: "y"; from: Theme.reduceMotion ? 0 : 44; to: 0; duration: Theme.reduceMotion ? 0 : 280; easing.type: Easing.OutQuint }
    }
    transform: Translate { id: lift; y: 0; x: -y * Theme.leanBy }

    color: "transparent"
    radius: Theme.radius
    Rectangle {
        visible: !glass.bare && !Theme.cutCorners
        anchors.fill: parent
        radius: Math.min(12, height / 4)
        border.width: 1
        border.color: Theme.edge
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.light ? Theme.card : Theme.sheetTop }
            GradientStop { position: 1; color: Theme.light ? Theme.card : Theme.sheetBottom }
        }
    }
    SlantBox {
        visible: !glass.bare && Theme.cutCorners
        anchors.fill: parent
        anchors.margins: 0.5
        round: 20
        metal: false
        edge: Theme.edge
        color: Theme.light ? Theme.card : Theme.sheetTop
        color2: Theme.light ? Theme.card : Theme.sheetBottom
    }
}
