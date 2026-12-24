import QtQuick
import QtQuick.Shapes

// 5.2: one thing the PC is doing (processor, graphics, memory…): its number, a line
// about it, and the last two minutes as a line of light.
Rectangle {
    id: tile
    property string label: ""
    property string value: ""
    property string unit: ""
    property string detail: ""
    property string corner: ""              // top right: the temperature
    property color cornerColor: Theme.dim
    property var points: []                 // 0..1, newest last
    property var points2: []                // a second, fainter line (upload, writing)
    property int span: 60
    property real t0: 0                     // where this tile is along the line of light
    property real t1: 1

    radius: Theme.cornerR(14, 2)
    color: Theme.field
    border.width: 1
    border.color: Theme.edge
    clip: true

    function px(i, n) { return tile.width * (1 - (n - 1 - i) / Math.max(1, tile.span - 1)); }
    function py(v) { return graph.height - 3 - Math.max(0, Math.min(1, v)) * (graph.height - 8); }
    function path(list) { var out = []; for (var i = 0; i < list.length; i++) out.push(Qt.point(px(i, list.length), py(list[i]))); return out.length > 1 ? out : [Qt.point(0, graph.height - 3), Qt.point(tile.width, graph.height - 3)]; }
    function area(list) { var p = path(list); return p.concat([Qt.point(p[p.length - 1].x, graph.height), Qt.point(p[0].x, graph.height), p[0]]); }

    Item {
        id: graph
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 62
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: 0
                strokeColor: "transparent"
                fillGradient: LinearGradient {
                    y1: 0; y2: graph.height
                    GradientStop { position: 0; color: Theme.haloAt((tile.t0 + tile.t1) / 2, 0.34) }
                    GradientStop { position: 1; color: Theme.haloAt((tile.t0 + tile.t1) / 2, 0.02) }
                }
                PathPolyline { path: tile.area(tile.points) }
            }
            ShapePath {
                strokeWidth: tile.points2.length > 1 ? 1.5 : 0
                strokeColor: tile.points2.length > 1 ? Theme.haloAt(tile.t1, 0.45) : "transparent"
                fillColor: "transparent"
                PathPolyline { path: tile.path(tile.points2) }
            }
            ShapePath {
                strokeWidth: 5
                strokeColor: Theme.haloAt((tile.t0 + tile.t1) / 2, 0.16)
                fillColor: "transparent"
                joinStyle: ShapePath.RoundJoin
                PathPolyline { path: tile.path(tile.points) }
            }
            ShapePath {
                strokeWidth: 2
                strokeColor: Theme.haloAt((tile.t0 + tile.t1) / 2, 1)
                fillColor: "transparent"
                joinStyle: ShapePath.RoundJoin
                PathPolyline { path: tile.path(tile.points) }
            }
        }
    }
    Text { x: 16; y: 12; text: tile.label; color: Theme.dim; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold }
    Text { visible: text !== ""; anchors.right: parent.right; anchors.rightMargin: 16; y: 12; text: tile.corner; color: tile.cornerColor; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold }
    Row {
        x: 15
        y: 30
        spacing: 3
        Text { id: big; text: tile.value; color: Theme.text; font.family: Theme.font; font.pixelSize: 32; font.weight: Font.Light }
        Text { text: tile.unit; color: Theme.dim; font.family: Theme.font; font.pixelSize: 15; anchors.baseline: big.baseline }
    }
    Text { x: 16; y: 72; width: parent.width - 32; text: tile.detail; textFormat: Text.PlainText; color: Theme.dim; font.family: Theme.font; font.pixelSize: 12; elide: Text.ElideRight }
}
