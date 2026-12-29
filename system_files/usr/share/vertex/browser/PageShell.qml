import QtQuick

// The browser's own pages (history, bookmarks, passwords, downloads, settings)
// share the Alloy Settings layout: a big title on a slanted plate and a line
// under it, then the page.
Rectangle {
    id: ps
    property var tab
    property var win
    property string eyebrow: ""
    property string heading: ""
    property string sub: ""
    property alias tools: toolRow.data
    default property alias content: body.data
    property real maxWidth: 1180
    color: Theme.page

    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: inner.height + 80
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        Item {
            id: inner
            width: Math.min(ps.maxWidth, ps.width - 80)
            x: (ps.width - width) / 2
            y: 32
            height: hero.height + 24 + body.childrenRect.height

            Item {
                id: hero
                width: parent.width
                height: 150
                // Alloy: the name on a slanted plate in your accent, the tools beside it
                SlantBox { anchors.fill: parent; slant: 80; flatLeft: true; flatRight: true; loose: true; round: 14; color: Theme.bar }
                SlantBox { width: Math.max(heroText.width + 34 + 130, parent.width * 0.58); height: parent.height; slant: 80; flatLeft: true; loose: true; round: 14; color: Theme.accent }
                Column {
                    id: heroText
                    x: 34
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    Text { text: ps.heading; color: "#ffffff"; font.family: Theme.font; font.pixelSize: 34; font.weight: Font.Bold }
                    Text { text: ps.sub; color: Qt.rgba(1, 1, 1, 0.85); font.family: Theme.font; font.pixelSize: 16 }
                }
                Row {
                    id: toolRow
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 22
                    spacing: 8
                }
            }
            Item {
                id: body
                y: hero.height + 24
                width: parent.width
                height: childrenRect.height
            }
        }
    }
}
