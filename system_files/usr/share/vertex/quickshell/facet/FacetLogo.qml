import QtQuick

// The Alloy mark: a slanted bar leaning on a peak, in one flat colour.
// `progress` 0..1 brings it in. (The file keeps its old name so nothing that uses it
// has to change.)
Canvas {
    id: logo
    property real progress: 1
    property color ink: Theme.text
    implicitWidth: 28
    implicitHeight: 28
    antialiasing: true
    onProgressChanged: requestPaint()
    onInkChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onPaint: {
        var ctx = getContext("2d");
        ctx.reset();
        var s = Math.min(width / 26, height / 18), ox = (width - 26 * s) / 2, oy = (height - 18 * s) / 2;
        [[[0, 18], [10, 0], [16, 0], [6, 18]], [[11, 18], [18, 5], [26, 18]]].forEach(function (p, n) {
            var t = Math.max(0, Math.min(1, logo.progress * 2 - n));
            if (t <= 0) return;
            ctx.globalAlpha = t;
            ctx.fillStyle = logo.ink;
            ctx.beginPath();
            p.forEach(function (q, k) { if (k) ctx.lineTo(ox + q[0] * s, oy + q[1] * s); else ctx.moveTo(ox + q[0] * s, oy + q[1] * s); });
            ctx.closePath();
            ctx.fill();
        });
        ctx.globalAlpha = 1;
    }
}
