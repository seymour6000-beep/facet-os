import QtQuick
import QtQuick.Shapes

// The browser's own pages (history, bookmarks, passwords, downloads, settings)
// share the Vertex Settings layout: a picture header with a small eyebrow,
// a big title and a line under it, then the page.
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
                height: 190
                CutRect { anchors.fill: parent; cut: 22; fill: "#111833"; stroke: Theme.edge; lit: true; litAlpha: 0.55 }
                // faceted ridges, like the Settings headers
                Shape {
                    anchors.fill: parent
                    opacity: 0.85
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeWidth: -1
                        fillGradient: LinearGradient { x1: 0; y1: 0; x2: hero.width; y2: 0; GradientStop { position: 0; color: Qt.rgba(0.22, 0.32, 0.62, 0.35) } GradientStop { position: 1; color: Qt.rgba(0.45, 0.28, 0.75, 0.45) } }
                        PathPolyline { path: [Qt.point(hero.width * 0.35, hero.height), Qt.point(hero.width * 0.45, hero.height * 0.42), Qt.point(hero.width * 0.52, hero.height * 0.62),
                                              Qt.point(hero.width * 0.63, hero.height * 0.22), Qt.point(hero.width * 0.72, hero.height * 0.5), Qt.point(hero.width * 0.82, hero.height * 0.3),
                                              Qt.point(hero.width, hero.height * 0.55), Qt.point(hero.width, hero.height - 22), Qt.point(hero.width - 22, hero.height), Qt.point(hero.width * 0.35, hero.height)] }
                    }
                    ShapePath {
                        strokeWidth: -1
                        fillColor: Qt.rgba(0.36, 0.55, 1, 0.10)
                        PathPolyline { path: [Qt.point(hero.width * 0.52, hero.height), Qt.point(hero.width * 0.63, hero.height * 0.22), Qt.point(hero.width * 0.68, hero.height), Qt.point(hero.width * 0.52, hero.height)] }
                    }
                    ShapePath {
                        strokeWidth: -1
                        fillColor: Qt.rgba(0.64, 0.55, 0.98, 0.12)
                        PathPolyline { path: [Qt.point(hero.width * 0.82, hero.height * 0.3), Qt.point(hero.width * 0.9, hero.height), Qt.point(hero.width * 0.74, hero.height), Qt.point(hero.width * 0.82, hero.height * 0.3)] }
                    }
                }
                Column {
                    x: 34; y: 40
                    spacing: 6
                    Text { text: ps.eyebrow.toUpperCase(); color: Theme.dim; font.family: Theme.font; font.pixelSize: 11; font.weight: Font.DemiBold; font.letterSpacing: 1.6 }
                    Text { text: ps.heading; color: Theme.text; font.family: Theme.font; font.pixelSize: 34; font.weight: Font.Bold }
                    Text { text: ps.sub; color: Theme.dim; font.family: Theme.font; font.pixelSize: 14 }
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
