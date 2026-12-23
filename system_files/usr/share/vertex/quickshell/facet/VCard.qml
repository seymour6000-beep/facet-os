import QtQuick

// 4.0: one glass card that follows Settings > Look & feel > Corner style: the
// Prism shape (cut, gem, sharp, notch, mirror) or a rounded card with each
// corner's own radius (rounded, soft, leaf, bubble). Before 4.0 the taskbar and
// pop-ups each drew both versions by hand.
//   strong: the deeper glass;  cut / radius: the size for this card
//   sheen:  the soft light across the top half;  facets: the faint crystal lines
Item {
    id: card
    property bool strong: false
    property bool facets: false
    property bool sheen: true
    property real cut: Theme.cutSmall
    property int radius: 14
    property color fill: strong ? Theme.panelStrong : Theme.panel
    property color edgeColor: Theme.edge
    default property alias content: inner.data

    Prism {
        anchors.fill: parent
        visible: !Theme.roundCorners
        cut: card.cut
        facets: card.facets
        fill: card.fill
    }
    Rectangle {
        id: round
        anchors.fill: parent
        visible: Theme.roundCorners
        color: card.fill
        border.width: 1
        border.color: card.edgeColor
        topLeftRadius: Theme.radiusFor(Theme.cornerStyle, card.radius, "tl")
        topRightRadius: Theme.radiusFor(Theme.cornerStyle, card.radius, "tr")
        bottomRightRadius: Theme.radiusFor(Theme.cornerStyle, card.radius, "br")
        bottomLeftRadius: Theme.radiusFor(Theme.cornerStyle, card.radius, "bl")
        Rectangle {
            visible: card.sheen
            anchors.fill: parent
            anchors.margins: 1
            color: "transparent"
            topLeftRadius: Math.max(0, round.topLeftRadius - 1)
            topRightRadius: Math.max(0, round.topRightRadius - 1)
            bottomRightRadius: Math.max(0, round.bottomRightRadius - 1)
            bottomLeftRadius: Math.max(0, round.bottomLeftRadius - 1)
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.07) }
                GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0.0) }
            }
        }
    }
    Item {
        id: inner
        anchors.fill: parent
    }
}
