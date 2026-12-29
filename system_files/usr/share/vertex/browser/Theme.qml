pragma Singleton

import QtQuick

// Alloy 2 look for Alloy Browser: the shell's Theme tokens without Quickshell
// (the browser runs on its own Qt WebEngine host, see build_files/vertex-browser).
QtObject {
    // 4.3: names the shell's glass uses. The browser itself stays dark on every theme.
    readonly property bool light: false
    readonly property string themeName: "dark"
    readonly property color win: "#263138"
    function over(a) { return Qt.rgba(1, 1, 1, a); }
    function shade(a) { return Qt.rgba(0, 0, 0, a); }
    readonly property color panel: Qt.rgba(0.149, 0.192, 0.220, 1)
    readonly property color panelStrong: Qt.rgba(0.129, 0.165, 0.188, 1)
    readonly property color edge: Qt.rgba(1, 1, 1, 0.11)
    readonly property color hover: Qt.rgba(1, 1, 1, 0.08)
    readonly property color pressed: Qt.rgba(1, 1, 1, 0.14)
    readonly property color field: Qt.rgba(1, 1, 1, 0.06)
    readonly property color text: "#eef1f3"
    readonly property color dim: "#b3bec4"
    readonly property color faint: "#87949b"
    readonly property color good: "#34d399"
    readonly property color warn: "#fbbf24"
    readonly property color bad: "#f87171"
    readonly property color ink: "#0c1114"
    // 3.1.0: accent colour from Settings > Look & feel (vertex-browser passes it
    // in VERTEX_ACCENT when the browser opens). Same names as the shell's Theme.
    readonly property var accents: ({
        petrol:    { a: "#0b6878", b: "#0b6878", light: "#8fcbd7", light2: "#8fcbd7", mid: "#3a93a3", deep: "#0a4a56", deep2: "#0a4a56" },
        vertex:    { a: "#5b8cff", b: "#8b5cf6", light: "#8fb0ff", light2: "#a48dfb", mid: "#6d95ff", deep: "#2a3a8f", deep2: "#2d1b6b" },
        ocean:     { a: "#22b8cf", b: "#3b82f6", light: "#7dd3fc", light2: "#93c5fd", mid: "#38bdf8", deep: "#0e4a5c", deep2: "#1e3a8a" },
        aurora:    { a: "#2dd4a7", b: "#14b8a6", light: "#86efcb", light2: "#5eead4", mid: "#34d3b0", deep: "#0f4a3c", deep2: "#134e4a" },
        ember:     { a: "#fb8c3c", b: "#ef4444", light: "#fdba74", light2: "#fca5a5", mid: "#f97350", deep: "#6b2a10", deep2: "#701c1c" },
        rose:      { a: "#f472b6", b: "#a855f7", light: "#f9a8d4", light2: "#d8b4fe", mid: "#e879c9", deep: "#6d1a47", deep2: "#4c1d7a" },
        gold:      { a: "#f5b942", b: "#f2853a", light: "#fde68a", light2: "#fdc58a", mid: "#f6a33e", deep: "#5e3f0f", deep2: "#6b3510" },
        graphite:  { a: "#9aa8bf", b: "#6b7a93", light: "#e2e8f0", light2: "#cbd5e1", mid: "#b4c0d3", deep: "#334155", deep2: "#1e293b" },
        sky:       { a: "#38bdf8", b: "#6366f1", light: "#92dbfb", light2: "#a9abf7", mid: "#5baef7", deep: "#194969", deep2: "#272d67" },
        lagoon:    { a: "#14b8a6", b: "#0ea5e9", light: "#7ed8ce", light2: "#7acef3", mid: "#2fbcc2", deep: "#0e474f", deep2: "#0c4164" },
        mint:      { a: "#4ade80", b: "#2dd4bf", light: "#9bedb9", light2: "#8ce7dc", mid: "#58dfa0", deep: "#1f5343", deep2: "#165057" },
        forest:    { a: "#22c55e", b: "#15803d", light: "#85dfa6", light2: "#7eb994", mid: "#39ba69", deep: "#124b38", deep2: "#0e352d" },
        lime:      { a: "#a3e635", b: "#65a30d", light: "#ccf190", light2: "#aacc7a", mid: "#9ed743", deep: "#3c562b", deep2: "#28401e" },
        citrus:    { a: "#facc15", b: "#84cc16", light: "#fce37e", light2: "#bbe37f", mid: "#dbd231", deep: "#574e21", deep2: "#324e21" },
        sunset:    { a: "#fb923c", b: "#ec4899", light: "#fdc394", light2: "#f59ac7", mid: "#f88c6c", deep: "#583b2d", deep2: "#53234b" },
        coral:     { a: "#fb7185", b: "#f97316", light: "#fdb1bc", light2: "#fcb27f", mid: "#fb8376", deep: "#583044", deep2: "#573121" },
        ruby:      { a: "#e11d48", b: "#9f1239", light: "#ee839a", light2: "#ca7d92", mid: "#d3355a", deep: "#4f1631", deep2: "#3a122c" },
        crimson:   { a: "#ef4444", b: "#b91c1c", light: "#f69898", light2: "#d88282", mid: "#e35050", deep: "#542230", deep2: "#431523" },
        cherry:    { a: "#f43f5e", b: "#c026d3", light: "#f995a6", light2: "#dc88e7", mid: "#e84f90", deep: "#562038", deep2: "#45185d" },
        magenta:   { a: "#d946ef", b: "#9333ea", light: "#ea99f6", light2: "#c48ff3", mid: "#cb57f0", deep: "#4d2366", deep2: "#371d65" },
        orchid:    { a: "#c084fc", b: "#e879f9", light: "#dcbbfd", light2: "#f2b5fc", mid: "#d290fc", deep: "#45366a", deep2: "#52336a" },
        lavender:  { a: "#a78bfa", b: "#c4b5fd", light: "#cfbffc", light2: "#dfd6fe", mid: "#b9a4fb", deep: "#3d396a", deep2: "#46466b" },
        indigo:    { a: "#6366f1", b: "#4338ca", light: "#a9abf7", light2: "#9892e2", mid: "#6d6ce8", deep: "#272d67", deep2: "#1d1e5a" },
        cobalt:    { a: "#2563eb", b: "#1d4ed8", light: "#87a9f4", light2: "#839eea", mid: "#3d70e8", deep: "#132c65", deep2: "#11255f" },
        arctic:    { a: "#67e8f9", b: "#a5f3fc", light: "#abf2fc", light2: "#cef8fd", mid: "#8aeefb", deep: "#28566a", deep2: "#3c5a6a" },
        teal:      { a: "#0d9488", b: "#0891b2", light: "#7ac4be", light2: "#77c2d5", mid: "#29a0a1", deep: "#0c3c45", deep2: "#0a3b53" },
        jade:      { a: "#10b981", b: "#047857", light: "#7cd8ba", light2: "#75b5a3", mid: "#2ab085", deep: "#0d4743", deep2: "#093336" },
        copper:    { a: "#d97706", b: "#b45309", light: "#eab476", light2: "#d6a078", mid: "#d47e25", deep: "#4d321c", deep2: "#41271d" },
        amber:     { a: "#f59e0b", b: "#fbbf24", light: "#faca79", light2: "#fddc87", mid: "#f8b22f", deep: "#563f1d", deep2: "#584925" },
        bronze:    { a: "#c2895a", b: "#8c5a3c", light: "#ddbea4", light2: "#c0a494", mid: "#bb8b66", deep: "#463837", deep2: "#34292d" },
        sand:      { a: "#e7c79a", b: "#d4a373", light: "#f2e0c7", light2: "#e7ccb2", mid: "#e5c49c", deep: "#514c4b", deep2: "#4b403f" },
        peach:     { a: "#fdba74", b: "#fda4af", light: "#fed9b3", light2: "#fecdd3", mid: "#fdbc94", deep: "#58483f", deep2: "#584152" },
        bubblegum: { a: "#f9a8d4", b: "#a5b4fc", light: "#fccfe7", light2: "#ced6fd", mid: "#e4b6e4", deep: "#57425e", deep2: "#3c466a" },
        neon:      { a: "#39ff88", b: "#00e5ff", light: "#92ffbe", light2: "#73f1ff", mid: "#42f8b6", deep: "#1a5e45", deep2: "#07566b" },
        cyber:     { a: "#ff2bd6", b: "#00f0ff", light: "#ff8ae8", light2: "#73f7ff", mid: "#bc78e6", deep: "#591a5e", deep2: "#07596b" },
        volcano:   { a: "#ff4d1a", b: "#ffb020", light: "#ff9d81", light2: "#ffd484", mid: "#ff7c37", deep: "#592522", deep2: "#594524" },
        midnight:  { a: "#4f6bd8", b: "#1e2a78", light: "#9eaeea", light2: "#838ab5", mid: "#576cc3", deep: "#212e5f", deep2: "#111a40" },
        silver:    { a: "#cbd5e1", b: "#94a3b8", light: "#e2e8ee", light2: "#c4ccd8", mid: "#c3cdda", deep: "#485062", deep2: "#374055" },
        candycane: { a: "#ef233c", b: "#f8fafc", light: "#f68694", light2: "#fbfcfd", mid: "#f37686", deep: "#54172d", deep2: "#575c6a" },
        evergreen: { a: "#1f8a5b", b: "#c8a24a", light: "#84bfa5", light2: "#e1cc9b", mid: "#669e6a", deep: "#113837", deep2: "#474032" },
        holly:     { a: "#16a34a", b: "#dc2626", light: "#7fcc9b", light2: "#ec8888", mid: "#668d56", deep: "#0f4032", deep2: "#4e1826" },
        frost:     { a: "#a5d8ff", b: "#e0f2fe", light: "#ceeaff", light2: "#eef8fe", mid: "#bfe4ff", deep: "#3c516b", deep2: "#4f5a6b" },
        aqua:      { a: "#06d6d6", b: "#22d3ee", light: "#76e8e8", light2: "#85e7f6", mid: "#2bdae1", deep: "#09515e", deep2: "#125066" },
        seafoam:   { a: "#8de4c1", b: "#6ec6d8", light: "#c0f0dd", light2: "#afe0ea", mid: "#92dfcf", deep: "#355558", deep2: "#2b4c5f" },
        pistachio: { a: "#b5d99c", b: "#7fb685", light: "#d6eac9", light2: "#b9d7bc", mid: "#b0d4a2", deep: "#41524c", deep2: "#304644" },
        olive:     { a: "#a3a847", b: "#6b7a2e", light: "#cccf9a", light2: "#aeb68c", mid: "#9fa656", deep: "#3c4231", deep2: "#2a3329" },
        mustard:   { a: "#e3b23c", b: "#b0802a", light: "#f0d594", light2: "#d4b98a", mid: "#d9ae4f", deep: "#50452d", deep2: "#403527" },
        honey:     { a: "#ffc145", b: "#ff8a3d", light: "#ffdd99", light2: "#ffbf94", mid: "#ffba59", deep: "#594a30", deep2: "#59382d" },
        tangerine: { a: "#ff7a00", b: "#ffb703", light: "#ffb673", light2: "#ffd774", mid: "#ff9a1f", deep: "#59331a", deep2: "#59471b" },
        rust:      { a: "#c2512a", b: "#7c2d12", light: "#dd9f8a", light2: "#b78c7d", mid: "#b75c3d", deep: "#462627", deep2: "#2f1b20" },
        maple:     { a: "#d1361f", b: "#f59e0b", light: "#e69084", light2: "#faca79", mid: "#e06a35", deep: "#4a1e24", deep2: "#563f1d" },
        wine:      { a: "#9b1c4a", b: "#5b1035", light: "#c8829b", light2: "#a57c90", mid: "#96345a", deep: "#391532", deep2: "#25112b" },
        plum:      { a: "#8e4585", b: "#5e2a84", light: "#c199bc", light2: "#a68abb", mid: "#8f5493", deep: "#352244", deep2: "#261a44" },
        grape:     { a: "#7c3aed", b: "#c026d3", light: "#b793f5", light2: "#dc88e7", mid: "#9e4ce8", deep: "#2f1f66", deep2: "#45185d" },
        flamingo:  { a: "#ff6f91", b: "#ff9671", light: "#ffb0c2", light2: "#ffc5b1", mid: "#ff8b96", deep: "#593048", deep2: "#593c3e" },
        cotton:    { a: "#ff9ecf", b: "#8ecbff", light: "#ffcae5", light2: "#c1e2ff", mid: "#e1b6e1", deep: "#593f5c", deep2: "#354d6b" },
        denim:     { a: "#4f7cac", b: "#2f4b6e", light: "#9eb7d1", light2: "#8d9caf", mid: "#5c7fa6", deep: "#213451", deep2: "#17243d" },
        steel:     { a: "#7d93ad", b: "#4b5d73", light: "#b8c4d2", light2: "#9ca6b2", mid: "#7f92a8", deep: "#2f3b51", deep2: "#1f2a3f" }
    })
    readonly property string accentName: (Host.env("VERTEX_ACCENT") in accents) ? Host.env("VERTEX_ACCENT") : "petrol"
    readonly property var pal: accents[accentName]
    readonly property color accent: pal.a
    readonly property color accent2: pal.b
    readonly property color accentLight: pal.light
    readonly property color accentLight2: pal.light2
    readonly property color accentMid: pal.mid
    readonly property color accentDeep: pal.deep
    readonly property color accentDeep2: pal.deep2
    function lit(a) { return Qt.rgba(accentLight.r, accentLight.g, accentLight.b, a); }
    function lit2(a) { return Qt.rgba(accentLight2.r, accentLight2.g, accentLight2.b, a); }
    function acc(a) { return Qt.rgba(accent.r, accent.g, accent.b, a); }
    function acc2(a) { return Qt.rgba(accent2.r, accent2.g, accent2.b, a); }
    readonly property color edgeLit: lit(0.55)

    // Browser surfaces: the tab strip sits on ink, the toolbar and active tab share one navy.
    readonly property color frame: "#161c20"
    readonly property color bar: "#263138"
    readonly property color barPrivate: "#1a1233"
    readonly property color card: Qt.rgba(1, 1, 1, 0.07)       // (SlantBox, from the shell)
    readonly property color page: "#1c2328"

    readonly property string font: "Barlow"
    readonly property string mono: "JetBrains Mono"

    // Settings > Look & feel > Corner style, as in the shell's Theme (Prism.qml is
    // the shell's own and draws with cutOutline, litTL and litBR). The browser has no
    // separate rounded cards, so here the rounded styles are outlines with curves.
    readonly property string cornerStyle: {
        var s = Host.env("VERTEX_CORNER_STYLE");
        if (["halo", "cut", "gem", "sharp", "round", "soft", "leaf", "notch", "mirror", "bubble"].indexOf(s) >= 0) return s;
        return Host.env("VERTEX_ROUND_CORNERS") === "1" ? "round" : "halo";
    }
    readonly property bool roundCorners: ["round", "soft", "leaf", "bubble"].indexOf(cornerStyle) >= 0
    readonly property int cut: 22
    readonly property int cutSmall: 10
    // how much of each corner is cut (or curved), clockwise from the top left
    function cutsFor(s, c) {
        switch (s) {
        case "halo": return [c * 0.75, c * 0.75, 0, 0];
        case "cut": return [c, 0, c, 0];
        case "gem": return [c * 0.7, c * 0.7, c * 0.7, c * 0.7];
        case "notch": return [c, 0, 0, 0];
        case "mirror": return [0, c, 0, c];
        case "round": return [c, c, c, c];
        case "soft": return [c * 0.45, c * 0.45, c * 0.45, c * 0.45];
        case "bubble": return [c * 1.5, c * 1.5, c * 1.5, c * 1.5];
        case "leaf": return [c * 1.2, Math.min(3, c), c * 1.2, Math.min(3, c)];
        }
        return [0, 0, 0, 0];
    }
    // the points along corner i (0 top left … 3 bottom left), going clockwise
    function corner(s, k, i, w, h) {
        k = Math.max(0, Math.min(k, w / 2, h / 2));
        var x = i === 0 || i === 3 ? 0 : w, y = i < 2 ? 0 : h;
        if (k === 0) return [Qt.point(x, y)];
        var cx = x === 0 ? k : w - k, cy = y === 0 ? k : h - k, n = roundCorners ? 8 : 1, out = [];
        for (var j = 0; j <= n; j++) {
            var a = Math.PI * (1 + i / 2 + j / n / 2);
            out.push(Qt.point(cx + k * Math.cos(a), cy + k * Math.sin(a)));
        }
        return out;
    }
    function outline(s, c, w, h, bottom) {
        var k = cutsFor(s, c), p = [];
        for (var i = 0; i < 4; i++) p = p.concat(corner(s, i < 2 || bottom ? k[i] : 0, i, w, h));
        return p.concat([p[0]]);
    }
    function cutOutline(s, c, w, h) { return outline(s, c, w, h, true); }
    // the lit edges: around the top left corner, and around the bottom right one
    function litStart(s, c, w, h, down, along) {
        var p = corner(s, cutsFor(s, c)[0], 0, w, h);
        return [Qt.point(0, Math.min(h, p[0].y + down))].concat(p, [Qt.point(Math.min(w, p[p.length - 1].x + along), 0)]);
    }
    function litEnd(s, c, w, h, up, along) {
        var p = corner(s, cutsFor(s, c)[2], 2, w, h);
        return [Qt.point(w, Math.max(0, p[0].y - up))].concat(p, [Qt.point(Math.max(0, p[p.length - 1].x - along), h)]);
    }
    // 5.0 Halo (Prism.qml, HaloLine.qml): the same line of light as the shell's
    readonly property bool halo: cornerStyle === "halo"
    function haloAt(t, a) {
        var stops = [[0, accent], [0.35, Qt.lighter(accentLight, 1.12)], [0.7, accent2], [1, Qt.darker(accent2, 1.35)]];
        t = Math.max(0, Math.min(1, t));
        for (var i = 1; i < stops.length; i++) {
            if (t <= stops[i][0]) {
                var k = (t - stops[i - 1][0]) / (stops[i][0] - stops[i - 1][0]), p = stops[i - 1][1], q = stops[i][1];
                return Qt.rgba(p.r + (q.r - p.r) * k, p.g + (q.g - p.g) * k, p.b + (q.b - p.b) * k, a === undefined ? 1 : a);
            }
        }
        return Qt.rgba(accent2.r, accent2.g, accent2.b, a === undefined ? 1 : a);
    }
    function litTL(s, c, w, h) { return s === "halo" ? corner(s, cutsFor(s, c)[0], 0, w, h) : litStart(s, c, w, h, h * 0.25, w * 0.2); }
    function litBR(s, c, w, h) { return s === "halo" ? corner(s, cutsFor(s, c)[1], 1, w, h) : litEnd(s, c, w, h, h * 0.25, w * 0.2); }
    readonly property int radius: 18
    readonly property int smallRadius: 12

    property bool reduceMotion: Host.env("FACET_REDUCE_MOTION") === "1"
    readonly property int anim: reduceMotion ? 0 : 160
    readonly property real grain: 0.10        // SlantBox and Grain, from the shell
    readonly property real sheen: 0.08
    readonly property color grainInk: "#0a1216"
    function grainOn(c) { return 0.055 + 0.17 * (0.3 * c.r + 0.59 * c.g + 0.11 * c.b); }
    function sheenOn(c) { return 0.075 + 0.24 * (0.3 * c.r + 0.59 * c.g + 0.11 * c.b); }
    readonly property real leanBy: 0.55      // Prism, from the shell
    readonly property int motionFast: reduceMotion ? 0 : 120
    readonly property int motionNormal: reduceMotion ? 0 : 220
    readonly property int motionSlow: reduceMotion ? 0 : 460

    readonly property string iconDir: Host.env("VERTEX_ICON_DIR") || "/usr/share/facet/icons"
    readonly property string wallpaper: Host.env("VERTEX_RIDGELINE") || "/usr/share/wallpapers/AlloyBladesNight/contents/images/3440x1440.jpg"
    function icon(name) { return "file://" + iconDir + "/" + name + ".svg"; }
}
