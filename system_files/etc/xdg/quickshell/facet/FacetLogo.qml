import QtQuick

// The Facet hexagon: six triangular facets. `progress` 0..1 builds it facet by facet.
Canvas {
    id: logo
    property real progress: 1
    implicitWidth: 28
    implicitHeight: 28
    antialiasing: true

    onProgressChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        var ctx = getContext("2d");
        ctx.reset();
        var cx = width / 2, cy = height / 2;
        var r = Math.min(width, height) / 2 * 0.94;
        var cols = ["#8fb0ff", "#6d95ff", "#5b8cff", "#7c6cf6", "#8b5cf6", "#a48dfb"];
        for (var i = 0; i < 6; i++) {
            var t = Math.max(0, Math.min(1, progress * 6 - i));
            if (t <= 0) continue;
            var a0 = Math.PI / 180 * (60 * i - 90);
            var a1 = Math.PI / 180 * (60 * (i + 1) - 90);
            ctx.globalAlpha = t;
            ctx.beginPath();
            ctx.moveTo(cx, cy);
            ctx.lineTo(cx + r * Math.cos(a0), cy + r * Math.sin(a0));
            ctx.lineTo(cx + r * Math.cos(a1), cy + r * Math.sin(a1));
            ctx.closePath();
            ctx.fillStyle = cols[i];
            ctx.fill();
        }
        ctx.globalAlpha = 1;
    }
}
