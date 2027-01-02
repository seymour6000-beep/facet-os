import QtQuick
import Quickshell

// Where Niri blurs what's behind a slanted sheet of glass (2.3). Blurred areas are made of
// rectangles, so a slant is a stack of thin ones, kept just inside the sheet's edge.
// Same measurements as the SlantBox it goes with. Give it to BackgroundEffect.blurRegion.
Region {
    id: shape
    property bool on: true
    property real left: 0
    property real top: 0
    property real w: 0
    property real h: 0
    property real slant: 0
    property real cut: 0                 // the top corners cut off this far (Theme.cutCorners)
    property bool flatLeft: false
    property bool flatRight: false
    property Component piece: Component { Region {} }
    readonly property string key: [on, left, top, w, h, slant, flatLeft, flatRight, cut].join()
    onKeyChanged: Qt.callLater(rebuild)
    Component.onCompleted: rebuild()
    function rows() {
        if (!on || w < 1 || h < 1) return [];
        if (cut > 0 && h > cut) {
            var rowsUp = Math.ceil(cut / 4);
            var steps = [];
            for (var j = 0; j < rowsUp; j++) {
                var at = Math.round(cut * j / rowsUp), to = Math.round(cut * (j + 1) / rowsUp), inn = Math.ceil(cut - at);
                steps.push({ x: Math.round(left) + inn, y: Math.round(top) + at, width: Math.floor(w) - 2 * inn, height: to - at });
            }
            steps.push({ x: Math.round(left), y: Math.round(top) + Math.round(cut), width: Math.floor(w), height: Math.floor(h - Math.round(cut)) });
            return steps;
        }
        var n = flatLeft && flatRight || slant === 0 ? 1 : Math.max(1, Math.ceil(slant / 5)), out = [];
        for (var i = 0; i < n; i++) {
            var y0 = Math.round(h * i / n), y1 = Math.round(h * (i + 1) / n);
            var l = Math.ceil(left + (flatLeft ? 0 : slant * (1 - y0 / h))), r = Math.floor(left + w - (flatRight ? 0 : slant * y1 / h));
            if (r > l && y1 > y0) out.push({ x: l, y: Math.round(top) + y0, width: r - l, height: y1 - y0 });
        }
        return out;
    }
    function rebuild() {
        var old = [], made = rows().map(r => piece.createObject(shape, r));
        for (var i = 0; i < shape.regions.length; i++) old.push(shape.regions[i]);
        shape.regions = made;
        old.forEach(o => o.destroy());
    }
}
