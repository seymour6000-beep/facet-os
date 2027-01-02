import QtQuick

// 4.0: the card behind hover hints, window previews and the like.
//   strong: the deeper one;  radius: how round it is at most
Item {
    id: card
    property bool strong: false
    property int radius: Theme.soft(10)
    property color fill: strong ? Theme.panelStrong : Theme.panel
    property color edgeColor: Theme.edge
    default property alias content: inner.data

    Rectangle {
        visible: !Theme.cutCorners
        anchors.fill: parent
        radius: Math.min(card.radius, 12, height / 4)
        color: card.fill
        border.width: 1
        border.color: card.edgeColor
    }
    SlantBox { visible: Theme.cutCorners; anchors.fill: parent; anchors.margins: 0.5; round: Math.min(card.radius, 16); metal: false; color: card.fill; edge: card.edgeColor }
    Item { id: inner; anchors.fill: parent }
}
