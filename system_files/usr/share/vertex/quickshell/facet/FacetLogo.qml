import QtQuick

// The Vertex mark (6.4): the split chevron, cut like a gem, with a small gem above it.
// In your accent colours. `progress` 0..1 builds it facet by facet. (File keeps its old
// name so nothing that uses it has to change.) Same shape as MARK in tools/make_assets.py.
Canvas {
    id: logo
    property real progress: 1
    implicitWidth: 28
    implicitHeight: 28
    antialiasing: true

    onProgressChanged: requestPaint()
    onFacetsChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    readonly property color violet: Theme.accent2
    readonly property color blue: Theme.accent
    function down(c, n) { return Qt.darker(c, n); }
    function pale(c, k) { return Qt.rgba(c.r + (1 - c.r) * k, c.g + (1 - c.g) * k, c.b + (1 - c.b) * k, 1); }
    // viewBox 64: { corners, colour at the start, at the end, from x, y, to x, y } in build order
    readonly property var facets: [
        { p: [3, 9, 10.5, 9, 30.9, 47.5, 30.9, 59], a: pale(violet, 0.48), b: down(violet, 1.04), g: [5, 9, 30, 58] },
        { p: [10.5, 9, 19, 9, 30.9, 34.5, 30.9, 47.5], a: pale(violet, 0.05), b: down(violet, 1.36), g: [14, 9, 30, 47] },
        { p: [61, 9, 53.5, 9, 33.1, 47.5, 33.1, 59], a: pale(blue, 0.24), b: down(blue, 1.10), g: [59, 9, 34, 58] },
        { p: [53.5, 9, 45, 9, 33.1, 34.5, 33.1, 47.5], a: pale(blue, 0.64), b: pale(blue, 0.24), g: [50, 9, 34, 47] },
        { p: [32, 5, 25.5, 13.5, 32, 13.5], a: pale(violet, 0.62), b: pale(violet, 0.62), g: [32, 5, 32, 14] },
        { p: [32, 5, 38.5, 13.5, 32, 13.5], a: pale(blue, 0.87), b: pale(blue, 0.87), g: [32, 5, 32, 14] },
        { p: [25.5, 13.5, 32, 13.5, 32, 26], a: violet, b: violet, g: [32, 13, 32, 26] },
        { p: [38.5, 13.5, 32, 13.5, 32, 26], a: pale(blue, 0.12), b: pale(blue, 0.12), g: [32, 13, 32, 26] }
    ]

    onPaint: {
        var ctx = getContext("2d");
        ctx.reset();
        var s = Math.min(width, height) / 64;
        var ox = (width - 64 * s) / 2, oy = (height - 64 * s) / 2;
        var n = facets.length;
        for (var i = 0; i < n; i++) {
            var t = Math.max(0, Math.min(1, progress * n - i));
            if (t <= 0) continue;
            var f = facets[i];
            var fill = ctx.createLinearGradient(ox + f.g[0] * s, oy + f.g[1] * s, ox + f.g[2] * s, oy + f.g[3] * s);
            fill.addColorStop(0, f.a);
            fill.addColorStop(1, f.b);
            ctx.globalAlpha = t;
            ctx.beginPath();
            ctx.moveTo(ox + f.p[0] * s, oy + f.p[1] * s);
            for (var j = 2; j < f.p.length; j += 2) ctx.lineTo(ox + f.p[j] * s, oy + f.p[j + 1] * s);
            ctx.closePath();
            ctx.fillStyle = fill;
            ctx.fill();
        }
        ctx.globalAlpha = 1;
    }
}
