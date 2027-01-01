import QtQuick

// The Aphelion mark: a tilted orbit with a star inside, near one end, and the planet at the far
// end, which is what "aphelion" means. The orbit is drawn in `ink`, the star and the planet in
// `tip`; `colored` gives it its own ice blue. `progress` 0..1 draws it: the orbit goes round,
// then the star and the planet come up. (The file keeps its old name so nothing that uses it
// has to change.) tools/renders/aphelion.py makes the pictures of it.
Canvas {
    id: logo
    property real progress: 1
    property color ink: Theme.text
    property color tip: ink
    property bool colored: false
    onTipChanged: requestPaint()
    onColoredChanged: requestPaint()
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
        var s = Math.min(width, height) / 100, go = Math.max(0, Math.min(1, progress / 0.7)), up = Math.max(0, Math.min(1, (progress - 0.55) / 0.45));
        ctx.translate(width / 2 - 50 * s, height / 2 - 50 * s);
        ctx.scale(s, s);
        ctx.save();
        ctx.translate(50, 50);
        ctx.rotate(-32 * Math.PI / 180);
        ctx.translate(-50, -50);
        var g = ctx.createLinearGradient(20, 95, 75, 5);
        g.addColorStop(0, colored ? "#1f9fd0" : ink);
        g.addColorStop(0.55, colored ? "#7fe3f5" : ink);
        g.addColorStop(1, colored ? "#e8fdff" : ink);
        ctx.strokeStyle = g;
        ctx.lineWidth = 6.5;
        ctx.lineCap = "round";
        // an ellipse, open where the planet is
        ctx.beginPath();
        for (var i = 0, n = 72, m = Math.ceil(n * go); i <= m; i++) {
            var t = (22 + (316 * i / n)) * Math.PI / 180, x = 48 + 45 * Math.cos(t), y = 50 + 29 * Math.sin(t);
            if (i) ctx.lineTo(x, y); else ctx.moveTo(x, y);
        }
        if (go > 0) ctx.stroke();
        ctx.globalAlpha = up;
        ctx.fillStyle = colored ? "#ffffff" : tip;
        ctx.beginPath();
        ctx.arc(93, 50, 8, 0, 2 * Math.PI);
        ctx.fill();
        ctx.restore();
        ctx.globalAlpha = up;
        ctx.fillStyle = colored ? "#ffffff" : tip;
        ctx.translate(34, 60);
        ctx.beginPath();
        ctx.moveTo(0, -18);
        ctx.quadraticCurveTo(2, -2, 18, 0);
        ctx.quadraticCurveTo(2, 2, 0, 18);
        ctx.quadraticCurveTo(-2, 2, -18, 0);
        ctx.quadraticCurveTo(-2, -2, 0, -18);
        ctx.fill();
    }
}
