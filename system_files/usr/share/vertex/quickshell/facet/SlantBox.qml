import QtQuick
import QtQuick.Shapes

// Alloy: a flat plate with its sides on the taskbar's slant. Everything that can be
// picked is one of these. `flatLeft` / `flatRight` keep a side straight (the first
// and last in a row).
Item {
    id: box
    property color color: Theme.card
    property color color2: color             // the bottom, for a metal plate
    property real slant: Math.round(height * Theme.leanBy)
    readonly property real lean: Theme.leanBy > 0 ? slant : 0        // Sunholm: every plate stands upright, whatever it asks for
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
    // 2.0: the corners are softened a little. A straight side stays square (it's against the
    // edge of something) unless the plate is `loose`.
    property bool loose: false
    property bool feet: false                // its bottom stands on something: only the top is softened
    property real round: height > 220 ? (Theme.leanBy > 0 ? 0 : 14) : Theme.leanBy > 0 ? Math.min(8, height * 0.16) : Math.min(12, height * 0.24)
    readonly property bool upright: Theme.leanBy === 0      // Sunholm: every corner is round, unless round is 0
    readonly property string outline: {
        var l = flatLeft ? 0 : lean, r = width - (flatRight ? 0 : lean), h = height;
        var p = [[l, 0, flatLeft && !loose && !upright], [width, 0, flatRight && !loose && !upright], [r, h, flatRight && !loose && !upright], [0, h, flatLeft && !loose && !upright]], out = "";
        for (var i = 0; i < 4; i++) {
            var a = p[(i + 3) % 4], c = p[i], b = p[(i + 1) % 4];
            var la = Math.hypot(a[0] - c[0], a[1] - c[1]) || 1, lb = Math.hypot(b[0] - c[0], b[1] - c[1]) || 1;
            var k = c[2] || (feet && i > 1) ? 0 : Math.min(round, la / 2, lb / 2);
            if (Theme.cutCorners && k > 0) {        // the top left and bottom right cut off, the others nearly square
                if (i % 2 === 0) k = Math.min(k, height * 0.34);
                else k = Math.min(k, 2);
            }
            out += (i ? "L" : "M") + (c[0] + (a[0] - c[0]) * k / la).toFixed(2) + " " + (c[1] + (a[1] - c[1]) * k / la).toFixed(2);
            if (k > 0 && Theme.cutCorners && i % 2 === 0) out += "L" + (c[0] + (b[0] - c[0]) * k / lb).toFixed(2) + " " + (c[1] + (b[1] - c[1]) * k / lb).toFixed(2);
            else if (k > 0) out += "Q" + c[0].toFixed(2) + " " + c[1].toFixed(2) + " " + (c[0] + (b[0] - c[0]) * k / lb).toFixed(2) + " " + (c[1] + (b[1] - c[1]) * k / lb).toFixed(2);
        }
        return out + "Z";
    }
    Image {
        anchors.fill: parent
        visible: box.soft
        sourceSize: Qt.size(Math.ceil(box.width), Math.ceil(box.height))
        source: !box.soft || box.width < 1 || box.height < 1 ? "" : "data:image/svg+xml;utf8," + encodeURIComponent(
            '<svg xmlns="http://www.w3.org/2000/svg" width="' + box.width + '" height="' + box.height + '"><defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1">'
            + '<stop offset="0" stop-color="' + box.rgb(box.color) + '" stop-opacity="' + box.color.a + '"/><stop offset="1" stop-color="' + box.rgb(box.color2) + '" stop-opacity="' + box.color2.a + '"/></linearGradient></defs>'
            + '<path fill="url(#g)"' + (box.edge.a > 0 ? ' stroke="' + box.rgb(box.edge) + '" stroke-opacity="' + box.edge.a + '"' : '') + ' d="' + box.outline + '"/></svg>')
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
            PathSvg { path: box.outline }
        }
    }
    Loader {
        anchors.fill: parent
        active: box.metal && !box.soft && box.height >= 220
        sourceComponent: Grain { strength: Theme.grainOn(box.color) * box.brushing; sheen: Theme.sheenOn(box.color) * box.brushing; slantLeft: box.flatLeft ? 0 : box.lean; slantRight: box.flatRight ? 0 : box.lean }
    }
}
