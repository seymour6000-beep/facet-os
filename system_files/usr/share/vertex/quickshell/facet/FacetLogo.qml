import QtQuick

// The Alloy mark, flat: two blades leaning together into an A, over a peak (1.3). The metal
// one is mark.png (tools/renders/logo.py). In `ink`, the peak in `tip`.
// `progress` 0..1 brings it in. (The file keeps its old name so nothing that uses it
// has to change.)
Canvas {
    id: logo
    property real progress: 1
    property color ink: Theme.text
    property color tip: ink
    onTipChanged: requestPaint()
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
        var s = Math.min(width / 26.35, height / 18), ox = (width - 26.35 * s) / 2, oy = (height - 18 * s) / 2;
        [[[0, 18], [10, 0], [16, 0], [6, 18]], [[17.3, 1.75], [26.35, 18], [19.75, 18], [14, 7.7]], [[9.4, 18], [12.9, 11.7], [16.4, 18]]].forEach(function (p, n) {
            var t = Math.max(0, Math.min(1, logo.progress * 3 - n));
            if (t <= 0) return;
            ctx.globalAlpha = t;
            ctx.fillStyle = n === 2 ? logo.tip : logo.ink;
            ctx.beginPath();
            p.forEach(function (q, k) { if (k) ctx.lineTo(ox + q[0] * s, oy + q[1] * s); else ctx.moveTo(ox + q[0] * s, oy + q[1] * s); });
            ctx.closePath();
            ctx.fill();
        });
        ctx.globalAlpha = 1;
    }
}
