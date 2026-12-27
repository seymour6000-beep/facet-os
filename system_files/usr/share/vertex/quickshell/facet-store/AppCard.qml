import QtQuick

// 5.3: one app in a list: its picture, name, what it is, and whether you have it.
Rectangle {
    id: card
    property var app: ({ id: "", name: "", summary: "", icon: "", dev: "", verified: false })
    property bool have: false
    property var job: null                   // being installed: { step, pct }
    signal hit()
    height: 92
    radius: Theme.cornerR(14, 2)
    color: m.containsMouse ? Qt.tint(Theme.card, Theme.hover) : Theme.card
    border.width: 1
    border.color: m.containsMouse ? Theme.lit(0.4) : Theme.edge
    clip: true
    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
    StoreIcon { x: 16; anchors.verticalCenter: parent.verticalCenter; size: 56; source: card.app.icon }
    Column {
        x: 88
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - 104
        spacing: 4
        Row {
            width: parent.width
            spacing: 6
            Text { id: nm; width: Math.min(implicitWidth, parent.width - (tick.visible ? 22 : 0)); text: card.app.name; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 15; font.weight: Font.DemiBold; elide: Text.ElideRight }
            Icon { id: tick; visible: card.have; facet: "check"; size: 14; tint: Theme.good; anchors.verticalCenter: parent.verticalCenter }
        }
        Text { width: parent.width; text: card.job ? card.job.step + "… " + card.job.pct + "%" : card.app.summary; textFormat: Text.PlainText; color: card.job ? Theme.accentLight : Theme.dim; font.family: Theme.font; font.pixelSize: 13; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
    }
    Rectangle { visible: card.job !== null && card.job !== undefined; anchors.bottom: parent.bottom; height: 4; color: Theme.accent; width: card.job ? parent.width * card.job.pct / 100 : 0 }
    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: card.hit() }
}
