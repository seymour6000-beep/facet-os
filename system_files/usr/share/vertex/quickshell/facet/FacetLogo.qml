import QtQuick

// The Vertex mark (1.6.0): a split chevron with a small floating facet above it.
// `progress` 0..1 builds it facet by facet. (File keeps its old name so nothing
// that uses it has to change.)
Canvas {
    id: logo
    property real progress: 1
    implicitWidth: 28
    implicitHeight: 28
    antialiasing: true

    onProgressChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    // viewBox 64: [colour, x1,y1, x2,y2, x3,y3] in build order
    readonly property var facets: [
        ["#a48dfb", 4, 10, 18, 10, 32, 36],
        ["#8b5cf6", 4, 10, 32, 36, 32, 58],
        ["#8fb0ff", 60, 10, 46, 10, 32, 36],
        ["#5b8cff", 60, 10, 32, 36, 32, 58],
        ["#6d95ff", 23, 10, 41, 10, 32, 26]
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
            ctx.globalAlpha = t;
            ctx.beginPath();
            ctx.moveTo(ox + f[1] * s, oy + f[2] * s);
            ctx.lineTo(ox + f[3] * s, oy + f[4] * s);
            ctx.lineTo(ox + f[5] * s, oy + f[6] * s);
            ctx.closePath();
            ctx.fillStyle = f[0];
            ctx.fill();
        }
        ctx.globalAlpha = 1;
    }
}
