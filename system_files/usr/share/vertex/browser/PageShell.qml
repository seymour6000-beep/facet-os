import QtQuick

// The browser's own pages (history, bookmarks, passwords, downloads, settings)
// share one layout: a big title and a line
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
                height: 116
                // the name over a line of light that fades out to the right
                Rectangle {
                    y: parent.height - 2
                    width: parent.width
                    height: 2
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: Theme.accentLight }
                        GradientStop { position: 0.35; color: Theme.accentMid }
                        GradientStop { position: 1; color: Theme.over(0.08) }
                    }
                }
                Column {
                    id: heroText
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    Text { text: ps.heading; color: "#ffffff"; font.family: Theme.font; font.pixelSize: 34; font.weight: Font.Bold }
                    Text { text: ps.sub; color: Theme.dim; font.family: Theme.font; font.pixelSize: 16 }
                }
                Row {
                    id: toolRow
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 24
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
