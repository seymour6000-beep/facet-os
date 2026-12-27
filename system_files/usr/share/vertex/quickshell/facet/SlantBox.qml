import QtQuick
import QtQuick.Shapes

// Alloy: a flat plate with its sides on the taskbar's slant. Everything that can be
// picked is one of these. `flatLeft` / `flatRight` keep a side straight (the first
// and last in a row).
Item {
    id: box
    property color color: Theme.card
    property color color2: color             // the bottom, for a metal plate
    property real slant: Math.round(height * 0.55)
    property bool flatLeft: false
    property bool flatRight: false
    property color edge: "transparent"
    property bool metal: color.a > 0.9 && color2.a > 0.9 && !Qt.colorEqual(color, color2)      // brushed
    property real brushing: 1                // how much of it
    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
    // Without a graphics card Qt draws a Shape even where it's scrolled out of sight, so
    // there it's a picture of the same plate.
    readonly property bool soft: GraphicsInfo.api === GraphicsInfo.Software
    function rgb(c) { return "rgb(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + ")"; }
    Image {
        anchors.fill: parent
        visible: box.soft
        sourceSize: Qt.size(Math.ceil(box.width), Math.ceil(box.height))
        source: !box.soft || box.width < 1 || box.height < 1 ? "" : "data:image/svg+xml;utf8," + encodeURIComponent(
            '<svg xmlns="http://www.w3.org/2000/svg" width="' + box.width + '" height="' + box.height + '"><defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1">'
            + '<stop offset="0" stop-color="' + box.rgb(box.color) + '" stop-opacity="' + box.color.a + '"/><stop offset="1" stop-color="' + box.rgb(box.color2) + '" stop-opacity="' + box.color2.a + '"/></linearGradient></defs>'
            + '<polygon fill="url(#g)"' + (box.edge.a > 0 ? ' stroke="' + box.rgb(box.edge) + '" stroke-opacity="' + box.edge.a + '"' : '') + ' points="' + (box.flatLeft ? 0 : box.slant) + ',0 ' + box.width + ',0 ' + (box.width - (box.flatRight ? 0 : box.slant)) + ',' + box.height + ' 0,' + box.height + '"/></svg>')
    }
    Shape {
        visible: !box.soft
        anchors.fill: parent
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: box.edge.a > 0 ? 1 : 0
            strokeColor: box.edge.a > 0 ? box.edge : "transparent"
            fillGradient: LinearGradient {
                y1: 0
                y2: box.height
                GradientStop { position: 0; color: box.color }
                GradientStop { position: 1; color: Qt.colorEqual(box.color2, box.color) ? box.color : box.color2 }
            }
            PathPolyline {
                path: [Qt.point(box.flatLeft ? 0 : box.slant, 0), Qt.point(box.width, 0),
                       Qt.point(box.width - (box.flatRight ? 0 : box.slant), box.height), Qt.point(0, box.height),
                       Qt.point(box.flatLeft ? 0 : box.slant, 0)]
            }
        }
    }
    Loader {
        anchors.fill: parent
        active: box.metal && !box.soft && box.height >= 12
        sourceComponent: Grain { strength: Theme.grainOn(box.color) * box.brushing; sheen: Theme.sheenOn(box.color) * box.brushing; slantLeft: box.flatLeft ? 0 : box.slant; slantRight: box.flatRight ? 0 : box.slant }
    }
}
