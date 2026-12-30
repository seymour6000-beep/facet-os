import QtQuick

// The Alloy mark, flat: "Fold" (2.5). One blade folded over another into an A, with a short third
// blade inside. The metal one (steel, petrol, copper) is mark.png (tools/renders/logo.py). In
// `ink`, the short blade in `tip`. `progress` 0..1 brings it in. (The file keeps its old name so
// nothing that uses it has to change.)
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
        var s = Math.min(width / 26.2, height / 19), ox = (width - 26.2 * s) / 2, oy = (height - 19 * s) / 2;
        [[[0, 19], [9.8, 0.74], [12.7, 6.15], [5.8, 19]], [[10.2, 0], [16, 0], [26.2, 19], [20.4, 19]], [[8.3, 19], [12.75, 10.64], [15.25, 15.29], [13.25, 19]]].forEach(function (p, n) {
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
