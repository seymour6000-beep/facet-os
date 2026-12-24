import QtQuick
import QtQuick.Shapes

// 4.3: settled snow along the top of something (the taskbar, a window). `y` 0 is the
// edge it lies on; it piles up above that and droops a little over it. `amount` 0..1
// is how much has fallen. Always the same shape for the same `seed`.
Item {
    id: bank
    property real amount: 0
    property real deep: 18              // as high as it gets
    property int seed: 1
    property real bump: 0               // 5.0: what it lies on rises this much around bumpX (Halo's peak)
    property real bumpX: 0
    function lift(x) { return bump * Math.max(0, 1 - Math.abs(x - bumpX) / 26); }
    property bool openLeft: false       // hidden behind something there: no soft end
    property bool openRight: false
    visible: amount > 0.02 && width > 24

    // three slow waves and a fine one: soft drifts, never a pattern
    function drift(x) {
        var s = seed * 1.37;
        return 0.62 + 0.20 * Math.sin(x / 97 + s) + 0.13 * Math.sin(x / 41 + s * 2.1) + 0.07 * Math.sin(x / 17 + s * 3.7);
    }
    function ends(x) {
        var l = openLeft ? 1 : Math.min(1, x / 34), r = openRight ? 1 : Math.min(1, (width - x) / 34);
        var e = Math.max(0, Math.min(l, r));
        return Math.sqrt(e * (2 - e));
    }
    readonly property var outline: {
        var n = Math.max(8, Math.round(width / 9)), h = deep * amount, out = [Qt.point(0, 0)], i, x;
        for (i = 0; i <= n; i++) { x = width * i / n; out.push(Qt.point(x, -h * drift(x) * ends(x) - lift(x))); }
        // the underside hangs over the edge here and there
        for (i = n; i >= 0; i--) { x = width * i / n; out.push(Qt.point(x, ends(x) * Math.min(1, amount * 1.6) * (1.6 + 1.9 * Math.max(0, Math.sin(x / 23 + seed) + 0.6 * Math.sin(x / 9.5 + seed * 2)))) - lift(x)); }
        out.push(Qt.point(0, 0));
        return out;
    }
    Shape {
        width: bank.width
        height: 1
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillGradient: LinearGradient {
                x1: 0; y1: -bank.deep * bank.amount; x2: 0; y2: 5
                GradientStop { position: 0.0; color: "#ffffff" }
                GradientStop { position: 0.55; color: "#eef3ff" }
                GradientStop { position: 1.0; color: "#b9c8ee" }
            }
            PathPolyline { path: bank.outline }
        }
    }
}
