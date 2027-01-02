import QtQuick
import QtQuick.Shapes

// Sunholm's line of light: a thin bright line across the screen with a soft glow, which
// curves up over the clock. `y` 0 is the line itself; the curve goes `rise` above it, from
// `x0` to `x1`. Brightest over the clock, darker towards the ends of the screen.
// With a `corner` it goes round a panel instead: up its side, over its top and down again.
// It's bands of the same curve laid over each other: nothing is blurred, so it costs next to nothing.
Item {
    id: line
    property real x0: width / 2
    property real x1: width / 2
    property real rise: 0
    property real slope: 84               // how wide each side of the curve is
    property real corner: 0               // how round the top of the panel is
    property real strength: 1
    property bool loop: false             // all the way round the panel, by itself (the taskbar floats: Theme.barJoined)
    readonly property real mid: width > 0 ? Math.max(0, Math.min(1, (x0 + x1) / 2 / width)) : 0.5
    // (round a panel it's bright all the way across)
    readonly property real from: corner > 0 && width > 0 ? Math.max(0.01, x0 / width) : mid
    readonly property real upto: corner > 0 && width > 0 ? Math.min(0.99, x1 / width) : mid
    function f(n) { return n.toFixed(1); }
    // the curve, `d` below the line, left to right or back again
    function over(d, back) {
        if (corner > 0 && rise > 0.5) return round(-d, back);
        var b = d, t = d - rise, s = slope, a = x0, z = x1;
        if (rise < 0.5 || z - a < s * 2) return back ? "L0 " + f(b) : "L" + f(width) + " " + f(b);
        if (Theme.cutCorners) {
            var up = z >= width - 2;
            if (back) return (up ? "" : "L" + f(z) + " " + f(b) + "L" + f(z - s) + " " + f(t)) + "L" + f(a + s) + " " + f(t) + "L" + f(a) + " " + f(b) + "L0 " + f(b);
            return "L" + f(a) + " " + f(b) + "L" + f(a + s) + " " + f(t) + (up ? "L" + f(width) + " " + f(t) : "L" + f(z - s) + " " + f(t) + "L" + f(z) + " " + f(b) + "L" + f(width) + " " + f(b));
        }
        var flat = z >= width - 2;         // at the right end of the screen it stays up
        if (back) return (flat ? "" : "L" + f(z) + " " + f(b) + "C" + f(z - s * 0.5) + " " + f(b) + " " + f(z - s * 0.48) + " " + f(t) + " " + f(z - s) + " " + f(t))
            + "L" + f(a + s) + " " + f(t) + "C" + f(a + s * 0.48) + " " + f(t) + " " + f(a + s * 0.5) + " " + f(b) + " " + f(a) + " " + f(b) + "L0 " + f(b);
        return "L" + f(a) + " " + f(b) + "C" + f(a + s * 0.5) + " " + f(b) + " " + f(a + s * 0.48) + " " + f(t) + " " + f(a + s) + " " + f(t)
            + (flat ? "L" + f(width) + " " + f(t) : "L" + f(z - s) + " " + f(t) + "C" + f(z - s * 0.48) + " " + f(t) + " " + f(z - s * 0.5) + " " + f(b) + " " + f(z) + " " + f(b) + "L" + f(width) + " " + f(b));
    }
    // round the panel from x0 to x1, `e` outside its edge. Its feet run out into the line.
    function round(e, back) {
        var t = -rise, c = Math.min(corner, rise * 0.6), q = Math.min(26, rise * 0.4), a = x0 - e, z = x1 + e, i = Math.max(0.1, q - e), o = Math.max(0.1, c + e);
        if (Theme.cutCorners) {        // straight across each corner; `k` keeps the line as thick there
            var k = e * 0.414;
            var pts = [[x0 - q - k, -e], [a, -q - k], [a, t + c - k], [x0 + c - k, t - e], [x1 - c + k, t - e], [z, t + c - k], [z, -q - k], [x1 + q + k, -e]];
            if (back) pts.reverse();
            return pts.map(p => "L" + f(p[0]) + " " + f(p[1])).join("") + (back ? "L0 " : "L" + f(width) + " ") + f(-e);
        }
        function arc(r, turn, x, y) { return "A" + f(r) + " " + f(r) + " 0 0 " + turn + " " + f(x) + " " + f(y); }
        if (back) return "L" + f(x1 + q) + " " + f(-e) + arc(i, 1, z, -q) + "L" + f(z) + " " + f(t + c) + arc(o, 0, x1 - c, t - e)
            + "L" + f(x0 + c) + " " + f(t - e) + arc(o, 0, a, t + c) + "L" + f(a) + " " + f(-q) + arc(i, 1, x0 - q, -e) + "L0 " + f(-e);
        return "L" + f(x0 - q) + " " + f(-e) + arc(i, 0, a, -q) + "L" + f(a) + " " + f(t + c) + arc(o, 1, x0 + c, t - e)
            + "L" + f(x1 - c) + " " + f(t - e) + arc(o, 1, z, t + c) + "L" + f(z) + " " + f(-q) + arc(i, 0, x1 + q, -e) + "L" + f(width) + " " + f(-e);
    }
    // all the way round, `e` outside the panel's edge
    function ring(e, back) {
        var t = -rise - e, c = Math.min(corner, rise * 0.5), a = x0 - e, z = x1 + e, b = e;
        var k = Theme.cutCorners ? c + e * 0.586 : Math.max(0.1, c + e);
        var pts = [[a, t + k], [a + k, t], [z - k, t], [z, t + k], [z, b - k], [z - k, b], [a + k, b], [a, b - k]];
        if (back) pts.reverse();
        var out = "M" + f(pts[0][0]) + " " + f(pts[0][1]);
        for (var i = 1; i < 8; i++)
            out += (i % 2 === 1 && !Theme.cutCorners ? "A" + f(k) + " " + f(k) + " 0 0 " + (back ? 0 : 1) + " " : "L") + f(pts[i][0]) + " " + f(pts[i][1]);
        return out + "Z";
    }
    function band(h) {
        if (loop) return rise < 2 ? "" : ring(h / 2, false) + ring(-h / 2, true);
        var e = corner === 0 && x1 >= width - 2 && rise >= 0.5 ? -rise : 0;
        return "M0 " + f(-h / 2) + over(-h / 2, false) + "L" + f(width) + " " + f(h / 2 + e) + over(h / 2, true) + "Z";
    }
    height: 1

    Repeater {
        // [how thick, how strong]
        model: [[44, 0.030], [30, 0.045], [19, 0.07], [11, 0.13], [6, 0.30], [2.6, 1.0]]
        delegate: Shape {
            id: glow
            required property var modelData
            readonly property real a: modelData[1] * line.strength
            width: line.width
            height: 1
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                strokeColor: "transparent"
                fillGradient: LinearGradient {
                    x1: 0
                    x2: line.width
                    GradientStop { position: 0; color: Theme.lineAt(0.1, glow.a, 0) }
                    GradientStop { position: line.from * 0.62; color: Theme.lineAt(0.66, glow.a, line.from * 0.62) }
                    GradientStop { position: line.from; color: Theme.lineAt(line.corner > 0 ? 0.84 : 1, glow.a, line.from) }
                    GradientStop { position: line.upto; color: Theme.lineAt(line.corner > 0 ? 0.84 : 1, glow.a, line.upto) }
                    GradientStop { position: line.upto + (1 - line.upto) * 0.38; color: Theme.lineAt(0.66, glow.a, line.upto + (1 - line.upto) * 0.38) }
                    GradientStop { position: 1; color: Theme.lineAt(0.1, glow.a, 1) }
                }
                PathSvg { path: line.width > 0 ? line.band(glow.modelData[0]) : "" }
            }
        }
    }
}
