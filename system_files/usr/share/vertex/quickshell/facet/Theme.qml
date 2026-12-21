pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Facet "glass" look: deep navy panels, soft white edges, blue-violet accent.
Singleton {
    readonly property color panel: Qt.rgba(0.07, 0.09, 0.16, 0.80)
    readonly property color panelStrong: Qt.rgba(0.05, 0.07, 0.12, 0.94)
    readonly property color edge: Qt.rgba(1, 1, 1, 0.11)
    readonly property color hover: Qt.rgba(1, 1, 1, 0.08)
    readonly property color pressed: Qt.rgba(1, 1, 1, 0.14)
    readonly property color field: Qt.rgba(1, 1, 1, 0.06)
    readonly property color text: "#eef2ff"
    readonly property color dim: "#9aa6c4"
    readonly property color faint: "#64708f"
    // 3.1.0: accent colour (Settings > Look & feel > Accent colour). Each choice
    // is a matched pair (like Vertex's blue and violet) plus their lighter and
    // deeper shades, so every edge, glow, switch and button follows along.
    // Kept in ~/.local/state/facet/accent (one word); "vertex" if missing.
    property string accentName: "vertex"
    // 3.6.0: the sign-in screen shows the accent of the account it's signing in to
    property string accentOverride: ""
    readonly property var accents: ({
        vertex:   { label: "Vertex",   a: "#5b8cff", b: "#8b5cf6", light: "#8fb0ff", light2: "#a48dfb", mid: "#6d95ff", deep: "#2a3a8f", deep2: "#2d1b6b" },
        ocean:    { label: "Ocean",    a: "#22b8cf", b: "#3b82f6", light: "#7dd3fc", light2: "#93c5fd", mid: "#38bdf8", deep: "#0e4a5c", deep2: "#1e3a8a" },
        aurora:   { label: "Aurora",   a: "#2dd4a7", b: "#14b8a6", light: "#86efcb", light2: "#5eead4", mid: "#34d3b0", deep: "#0f4a3c", deep2: "#134e4a" },
        ember:    { label: "Ember",    a: "#fb8c3c", b: "#ef4444", light: "#fdba74", light2: "#fca5a5", mid: "#f97350", deep: "#6b2a10", deep2: "#701c1c" },
        rose:     { label: "Rose",     a: "#f472b6", b: "#a855f7", light: "#f9a8d4", light2: "#d8b4fe", mid: "#e879c9", deep: "#6d1a47", deep2: "#4c1d7a" },
        gold:     { label: "Gold",     a: "#f5b942", b: "#f2853a", light: "#fde68a", light2: "#fdc58a", mid: "#f6a33e", deep: "#5e3f0f", deep2: "#6b3510" },
        graphite: { label: "Graphite", a: "#9aa8bf", b: "#6b7a93", light: "#e2e8f0", light2: "#cbd5e1", mid: "#b4c0d3", deep: "#334155", deep2: "#1e293b" },
        // 3.2.0 holiday themes (not in the picker; they switch on by date)
        christmas: { label: "Christmas", a: "#e5484d", b: "#2f9e6a", light: "#ffb4b7", light2: "#8fe3b8", mid: "#f2c75c", deep: "#5c1418", deep2: "#0f3d26" },
        newyear:   { label: "New Year",  a: "#f6c453", b: "#a78bfa", light: "#fde68a", light2: "#ddd6fe", mid: "#fbbf24", deep: "#5e4410", deep2: "#3b2a7a" }
    })
    readonly property var accentOrder: ["vertex", "ocean", "aurora", "ember", "rose", "gold", "graphite"]
    // 3.2.0: holiday themes. Christmas (Dec 24-26) and New Year (Dec 30 - Jan 2)
    // switch on by themselves and step aside afterwards, putting your own accent
    // back. Settings > Look & feel > Holiday themes turns them off, or tries one
    // now ("preview", kept in ~/.local/state/facet/season-preview).
    property SystemClock seasonClock: SystemClock { precision: SystemClock.Minutes }
    readonly property string seasonByDate: {
        var d = seasonClock.date, m = d.getMonth() + 1, day = d.getDate();
        if (m === 12 && day >= 24 && day <= 26) return "christmas";
        if ((m === 12 && day >= 30) || (m === 1 && day <= 2)) return "newyear";
        return "";
    }
    property bool holidaysOn: true
    property string seasonPreview: ""
    readonly property string season: seasonPreview !== "" ? seasonPreview : (holidaysOn ? seasonByDate : "")
    readonly property string seasonGreeting: season === "christmas" ? "Merry Christmas"
        : season === "newyear" ? ("Happy New Year" + (seasonClock.date.getMonth() === 11 ? " " + (seasonClock.date.getFullYear() + 1) : " " + seasonClock.date.getFullYear()))
        : ""
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/facet"
    property FileView holidaysFile: FileView {
        path: stateDir + "/holidays-off"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: holidaysOn = false
        onLoadFailed: holidaysOn = true
    }
    // 3.5.0: Settings > Date & time > 24-hour clock
    property bool clock24: false
    readonly property string timeFormat: clock24 ? "H:mm" : "h:mm AP"
    property FileView clockFile: FileView {
        path: stateDir + "/clock24"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: clock24 = true
        onLoadFailed: clock24 = false
    }
    property FileView previewFile: FileView {
        path: stateDir + "/season-preview"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            var n = text().trim();
            seasonPreview = (n === "christmas" || n === "newyear") ? n : "";
        }
        onLoadFailed: seasonPreview = ""
    }
    readonly property var pal: season !== "" ? accents[season] : (accents[accentOverride || accentName] || accents.vertex)
    readonly property color accent: pal.a
    readonly property color accent2: pal.b
    readonly property color accentLight: pal.light
    readonly property color accentLight2: pal.light2
    readonly property color accentMid: pal.mid
    readonly property color accentDeep: pal.deep
    readonly property color accentDeep2: pal.deep2
    // the light accent with see-through-ness `a` (edges, glows, outlines)
    function lit(a) { return Qt.rgba(accentLight.r, accentLight.g, accentLight.b, a); }

    property FileView accentFile: FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/facet/accent"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            var n = text().trim();
            accentName = (n in accents) ? n : "vertex";
        }
        onLoadFailed: accentName = "vertex"
    }
    // 3.7.0: the Vertex wallpaper set (facet-wallpaper NAME). "sizes" are the
    // shapes each one is drawn in; the closest shape to the screen is used.
    readonly property var wallpapers: [
        { id: "prism",   label: "Vertex Prism",   dir: "VertexPrism" },
        { id: "lattice", label: "Vertex Lattice", dir: "VertexLattice" },
        { id: "horizon", label: "Vertex Horizon", dir: "VertexHorizon" },
        { id: "shards",  label: "Crystal Shards", dir: "VertexShards" },
        { id: "shore",   label: "Northern Shore", dir: "VertexShore" },
        { id: "glow",    label: "Vertex Glow",    dir: "VertexGlow" },
        { id: "constellation", label: "Vertex Constellation", dir: "VertexConstellation" },
        { id: "neon",    label: "Vertex Neon",    dir: "VertexNeon" },
        { id: "eclipse", label: "Eclipse",        dir: "VertexEclipse" },
        { id: "peaks",   label: "Violet Peaks",   dir: "VertexPeaks" },
        { id: "waves",   label: "Silk Waves",     dir: "VertexWaves" },
        { id: "dunes",   label: "Moonlit Dunes",  dir: "VertexDunes" },
        // 3.9.0: Nova Scotia and Amherst (drawn scenes)
        { id: "peggys", label: "Peggy's Cove", dir: "VertexPeggysCove" },
        { id: "cabot", label: "Cabot Trail", dir: "VertexCabotTrail" },
        { id: "capesplit", label: "Cape Split", dir: "VertexCapeSplit" },
        { id: "lunenburg", label: "Lunenburg", dir: "VertexLunenburg" },
        { id: "amherst", label: "Downtown Amherst", dir: "VertexAmherstDowntown" },
        { id: "amherstwinter", label: "Amherst in Winter", dir: "VertexAmherstWinter" },
        { id: "tantramar", label: "Tantramar Marsh", dir: "VertexTantramar" },
        { id: "sanctuary", label: "Amherst Point Sanctuary", dir: "VertexBirdSanctuary" }
    ]
    readonly property var wallpaperSizes: [
        [3440, 1440], [5120, 1440], [2560, 1080], [3840, 2160], [2560, 1600],
        [2048, 1536], [1440, 2560], [2160, 3840]
    ]
    // the sign-in and lock screens' picture
    readonly property string signInWallpaper: "shore"
    function wallpaperDir(id) {
        for (var i = 0; i < wallpapers.length; i++)
            if (wallpapers[i].id === id) return wallpapers[i].dir;
        return "";
    }
    function wallpaperFile(id, w, h) {
        var dir = wallpaperDir(id) || "VertexPrism";
        var r = w > 0 && h > 0 ? w / h : 16 / 9;
        var best = wallpaperSizes[0], bestDiff = 1e9;
        for (var i = 0; i < wallpaperSizes.length; i++) {
            var d = Math.abs(Math.log((wallpaperSizes[i][0] / wallpaperSizes[i][1]) / r));
            if (d < bestDiff - 1e-6) { bestDiff = d; best = wallpaperSizes[i]; }
        }
        return "file:///usr/share/wallpapers/" + dir + "/contents/images/" + best[0] + "x" + best[1] + ".jpg";
    }
    function wallpaperThumb(id) {
        return "file:///usr/share/wallpapers/" + (wallpaperDir(id) || "VertexPrism") + "/contents/screenshot.jpg";
    }

    readonly property color good: "#34d399"
    readonly property color warn: "#fbbf24"
    readonly property color bad: "#f87171"

    readonly property string font: "Inter"
    readonly property string mono: "JetBrains Mono"

    // Vertex 2 (2.0.0, design branch): cut corners at the logo's angle instead of
    // rounded ones. `cut` is the panel corner, `cutSmall` buttons and tiles.
    // Settings > Look & feel > Corner style can switch back to rounded (1.x).
    // 3.8.0: six corner styles. The "cut" family (cut, gem, sharp) draws panels as
    // straight-edged shapes; the "rounded" family (round, soft, leaf) uses curves.
    readonly property var cornerStyles: [
        { id: "cut",   label: "Cut",     blurb: "Two corners cut at the logo's angle (Vertex 2)" },
        { id: "gem",   label: "Gem",     blurb: "All four corners cut" },
        { id: "sharp", label: "Sharp",   blurb: "Square corners" },
        { id: "round", label: "Rounded", blurb: "Smooth rounded corners (1.x)" },
        { id: "soft",  label: "Soft",    blurb: "Gently rounded corners" },
        { id: "leaf",  label: "Leaf",    blurb: "Top-left and bottom-right rounded" }
    ]
    function validCorner(s) {
        for (var i = 0; i < cornerStyles.length; i++) if (cornerStyles[i].id === s) return true;
        return false;
    }
    property string cornerStyle: {
        var s = Quickshell.env("VERTEX_CORNER_STYLE") || "";
        if (validCorner(s)) return s;
        return Quickshell.env("VERTEX_ROUND_CORNERS") === "1" ? "round" : "cut";
    }
    readonly property bool roundCorners: isRounded(cornerStyle)
    function isRounded(s) { return s === "round" || s === "soft" || s === "leaf"; }
    // panel cut size and button/tile cut size for the cut family
    function cutFor(s, small) { return s === "cut" ? (small ? 10 : 22) : (s === "gem" ? (small ? 7 : 15) : 0); }
    readonly property int cut: cutFor(cornerStyle, false)
    readonly property int cutSmall: cutFor(cornerStyle, true)
    // cut sizes per corner, clockwise from the top left
    function cutsFor(s, c) {
        if (s === "gem") return [c, c, c, c];
        if (s === "cut") return [c, 0, c, 0];
        return [0, 0, 0, 0];
    }
    // outline of a cut-family shape (closed polyline)
    function cutOutline(s, c, w, h) {
        var k = cutsFor(s, c);
        return [Qt.point(k[0], 0), Qt.point(w - k[1], 0), Qt.point(w, k[1]), Qt.point(w, h - k[2]),
                Qt.point(w - k[2], h), Qt.point(k[3], h), Qt.point(0, h - k[3]), Qt.point(0, k[0]), Qt.point(k[0], 0)];
    }
    // radius of one corner ("tl", "tr", "br", "bl") for the rounded family;
    // `r` is what Rounded uses there.
    function radiusFor(s, r, corner) {
        if (s === "round") return r;
        if (s === "soft") return Math.round(r * 0.4);
        if (s === "leaf") return (corner === "tl" || corner === "br") ? Math.round(r * 1.2) : Math.min(3, r);
        return 0;
    }
    // A single radius for small things (buttons, tiles, chips): `round` is the
    // Rounded value, `cut` the value the cut family used.
    function cornerR(round, cutValue) {
        var s = cornerStyle;
        if (s === "round") return round;
        if (s === "soft") return Math.round(round * 0.45);
        if (s === "leaf") return Math.round(round * 0.8);
        if (s === "sharp") return 0;
        return cutValue;
    }
    readonly property color ink: "#070a16"          // deepest navy (sign-in, game mode)
    readonly property color edgeLit: lit(0.55)
    readonly property int islandGap: 16             // space between the taskbar's three islands
    readonly property int barHeight2: 80

    readonly property int radius: 18
    readonly property int smallRadius: 12
    readonly property int gap: 10
    readonly property int railWidth: 60
    readonly property int barHeight: 52
    readonly property int anim: reduceMotion ? 0 : 160

    // Facet's motion (1.2.0): one set of timings for everything. Opening is a
    // touch slower than closing; "Reduce motion" in Settings turns it all off.
    property bool reduceMotion: Quickshell.env("FACET_REDUCE_MOTION") === "1"
    readonly property int motionFast: reduceMotion ? 0 : 120
    readonly property int motionNormal: reduceMotion ? 0 : 220
    readonly property int motionSlow: reduceMotion ? 0 : 460
}
