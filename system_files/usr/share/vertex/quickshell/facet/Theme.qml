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
        vertex:    { label: "Vertex", a: "#5b8cff", b: "#8b5cf6", light: "#8fb0ff", light2: "#a48dfb", mid: "#6d95ff", deep: "#2a3a8f", deep2: "#2d1b6b" },
        ocean:     { label: "Ocean", a: "#22b8cf", b: "#3b82f6", light: "#7dd3fc", light2: "#93c5fd", mid: "#38bdf8", deep: "#0e4a5c", deep2: "#1e3a8a" },
        aurora:    { label: "Aurora", a: "#2dd4a7", b: "#14b8a6", light: "#86efcb", light2: "#5eead4", mid: "#34d3b0", deep: "#0f4a3c", deep2: "#134e4a" },
        ember:     { label: "Ember", a: "#fb8c3c", b: "#ef4444", light: "#fdba74", light2: "#fca5a5", mid: "#f97350", deep: "#6b2a10", deep2: "#701c1c" },
        rose:      { label: "Rose", a: "#f472b6", b: "#a855f7", light: "#f9a8d4", light2: "#d8b4fe", mid: "#e879c9", deep: "#6d1a47", deep2: "#4c1d7a" },
        gold:      { label: "Gold", a: "#f5b942", b: "#f2853a", light: "#fde68a", light2: "#fdc58a", mid: "#f6a33e", deep: "#5e3f0f", deep2: "#6b3510" },
        graphite:  { label: "Graphite", a: "#9aa8bf", b: "#6b7a93", light: "#e2e8f0", light2: "#cbd5e1", mid: "#b4c0d3", deep: "#334155", deep2: "#1e293b" },
        sky:       { label: "Sky", a: "#38bdf8", b: "#6366f1", light: "#92dbfb", light2: "#a9abf7", mid: "#5baef7", deep: "#194969", deep2: "#272d67" },
        lagoon:    { label: "Lagoon", a: "#14b8a6", b: "#0ea5e9", light: "#7ed8ce", light2: "#7acef3", mid: "#2fbcc2", deep: "#0e474f", deep2: "#0c4164" },
        mint:      { label: "Mint", a: "#4ade80", b: "#2dd4bf", light: "#9bedb9", light2: "#8ce7dc", mid: "#58dfa0", deep: "#1f5343", deep2: "#165057" },
        forest:    { label: "Forest", a: "#22c55e", b: "#15803d", light: "#85dfa6", light2: "#7eb994", mid: "#39ba69", deep: "#124b38", deep2: "#0e352d" },
        lime:      { label: "Lime", a: "#a3e635", b: "#65a30d", light: "#ccf190", light2: "#aacc7a", mid: "#9ed743", deep: "#3c562b", deep2: "#28401e" },
        citrus:    { label: "Citrus", a: "#facc15", b: "#84cc16", light: "#fce37e", light2: "#bbe37f", mid: "#dbd231", deep: "#574e21", deep2: "#324e21" },
        sunset:    { label: "Sunset", a: "#fb923c", b: "#ec4899", light: "#fdc394", light2: "#f59ac7", mid: "#f88c6c", deep: "#583b2d", deep2: "#53234b" },
        coral:     { label: "Coral", a: "#fb7185", b: "#f97316", light: "#fdb1bc", light2: "#fcb27f", mid: "#fb8376", deep: "#583044", deep2: "#573121" },
        ruby:      { label: "Ruby", a: "#e11d48", b: "#9f1239", light: "#ee839a", light2: "#ca7d92", mid: "#d3355a", deep: "#4f1631", deep2: "#3a122c" },
        crimson:   { label: "Crimson", a: "#ef4444", b: "#b91c1c", light: "#f69898", light2: "#d88282", mid: "#e35050", deep: "#542230", deep2: "#431523" },
        cherry:    { label: "Cherry", a: "#f43f5e", b: "#c026d3", light: "#f995a6", light2: "#dc88e7", mid: "#e84f90", deep: "#562038", deep2: "#45185d" },
        magenta:   { label: "Magenta", a: "#d946ef", b: "#9333ea", light: "#ea99f6", light2: "#c48ff3", mid: "#cb57f0", deep: "#4d2366", deep2: "#371d65" },
        orchid:    { label: "Orchid", a: "#c084fc", b: "#e879f9", light: "#dcbbfd", light2: "#f2b5fc", mid: "#d290fc", deep: "#45366a", deep2: "#52336a" },
        lavender:  { label: "Lavender", a: "#a78bfa", b: "#c4b5fd", light: "#cfbffc", light2: "#dfd6fe", mid: "#b9a4fb", deep: "#3d396a", deep2: "#46466b" },
        indigo:    { label: "Indigo", a: "#6366f1", b: "#4338ca", light: "#a9abf7", light2: "#9892e2", mid: "#6d6ce8", deep: "#272d67", deep2: "#1d1e5a" },
        cobalt:    { label: "Cobalt", a: "#2563eb", b: "#1d4ed8", light: "#87a9f4", light2: "#839eea", mid: "#3d70e8", deep: "#132c65", deep2: "#11255f" },
        arctic:    { label: "Arctic", a: "#67e8f9", b: "#a5f3fc", light: "#abf2fc", light2: "#cef8fd", mid: "#8aeefb", deep: "#28566a", deep2: "#3c5a6a" },
        teal:      { label: "Teal", a: "#0d9488", b: "#0891b2", light: "#7ac4be", light2: "#77c2d5", mid: "#29a0a1", deep: "#0c3c45", deep2: "#0a3b53" },
        jade:      { label: "Jade", a: "#10b981", b: "#047857", light: "#7cd8ba", light2: "#75b5a3", mid: "#2ab085", deep: "#0d4743", deep2: "#093336" },
        copper:    { label: "Copper", a: "#d97706", b: "#b45309", light: "#eab476", light2: "#d6a078", mid: "#d47e25", deep: "#4d321c", deep2: "#41271d" },
        amber:     { label: "Amber", a: "#f59e0b", b: "#fbbf24", light: "#faca79", light2: "#fddc87", mid: "#f8b22f", deep: "#563f1d", deep2: "#584925" },
        bronze:    { label: "Bronze", a: "#c2895a", b: "#8c5a3c", light: "#ddbea4", light2: "#c0a494", mid: "#bb8b66", deep: "#463837", deep2: "#34292d" },
        sand:      { label: "Sand", a: "#e7c79a", b: "#d4a373", light: "#f2e0c7", light2: "#e7ccb2", mid: "#e5c49c", deep: "#514c4b", deep2: "#4b403f" },
        peach:     { label: "Peach", a: "#fdba74", b: "#fda4af", light: "#fed9b3", light2: "#fecdd3", mid: "#fdbc94", deep: "#58483f", deep2: "#584152" },
        bubblegum: { label: "Bubblegum", a: "#f9a8d4", b: "#a5b4fc", light: "#fccfe7", light2: "#ced6fd", mid: "#e4b6e4", deep: "#57425e", deep2: "#3c466a" },
        neon:      { label: "Neon", a: "#39ff88", b: "#00e5ff", light: "#92ffbe", light2: "#73f1ff", mid: "#42f8b6", deep: "#1a5e45", deep2: "#07566b" },
        cyber:     { label: "Cyber", a: "#ff2bd6", b: "#00f0ff", light: "#ff8ae8", light2: "#73f7ff", mid: "#bc78e6", deep: "#591a5e", deep2: "#07596b" },
        volcano:   { label: "Volcano", a: "#ff4d1a", b: "#ffb020", light: "#ff9d81", light2: "#ffd484", mid: "#ff7c37", deep: "#592522", deep2: "#594524" },
        midnight:  { label: "Midnight", a: "#4f6bd8", b: "#1e2a78", light: "#9eaeea", light2: "#838ab5", mid: "#576cc3", deep: "#212e5f", deep2: "#111a40" },
        silver:    { label: "Silver", a: "#cbd5e1", b: "#94a3b8", light: "#e2e8ee", light2: "#c4ccd8", mid: "#c3cdda", deep: "#485062", deep2: "#374055" },
        // 3.2.0 holiday themes (not in the picker; they switch on by date)
        christmas: { label: "Christmas", a: "#e5484d", b: "#2f9e6a", light: "#ffb4b7", light2: "#8fe3b8", mid: "#f2c75c", deep: "#5c1418", deep2: "#0f3d26" },
        newyear:   { label: "New Year", a: "#f6c453", b: "#a78bfa", light: "#fde68a", light2: "#ddd6fe", mid: "#fbbf24", deep: "#5e4410", deep2: "#3b2a7a" }
    })
    readonly property var accentOrder: ["vertex", "ocean", "aurora", "ember", "rose", "gold", "graphite", "sky", "lagoon", "mint", "forest", "lime", "citrus", "sunset", "coral", "ruby", "crimson", "cherry", "magenta", "orchid", "lavender", "indigo", "cobalt", "arctic", "teal", "jade", "copper", "amber", "bronze", "sand", "peach", "bubblegum", "neon", "cyber", "volcano", "midnight", "silver"]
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
    // 3.9.0: animated accents (Settings > Look & feel > Animate). The pair's two
    // colours slowly trade places, so every edge, glow and button shimmers. It
    // ticks about 15 times a second (light on the GPU), and holds still while a
    // window is maximised or full screen (games: set by Wallpaper.qml), with
    // Reduce motion on, and on the sign-in screen.
    property bool accentAnimate: false
    property bool accentHold: false
    property real accentPhase: 0
    readonly property bool accentMoving: accentAnimate && !accentHold && !reduceMotion && accentOverride === ""
    readonly property real accentWave: accentAnimate && accentOverride === "" ? 0.5 - 0.5 * Math.cos(accentPhase * 2 * Math.PI) : 0
    property Timer accentTicker: Timer {
        interval: 66
        repeat: true
        running: accentMoving
        onTriggered: accentPhase = (accentPhase + interval / 9000) % 1
    }
    function hexMix(x, y, t) {
        var p = Qt.rgba(parseInt(x.substr(1, 2), 16) / 255, parseInt(x.substr(3, 2), 16) / 255, parseInt(x.substr(5, 2), 16) / 255, 1);
        var q = Qt.rgba(parseInt(y.substr(1, 2), 16) / 255, parseInt(y.substr(3, 2), 16) / 255, parseInt(y.substr(5, 2), 16) / 255, 1);
        return Qt.rgba(p.r + (q.r - p.r) * t, p.g + (q.g - p.g) * t, p.b + (q.b - p.b) * t, 1);
    }
    readonly property color accent: hexMix(pal.a, pal.b, accentWave)
    readonly property color accent2: hexMix(pal.b, pal.a, accentWave)
    readonly property color accentLight: hexMix(pal.light, pal.light2, accentWave)
    readonly property color accentLight2: hexMix(pal.light2, pal.light, accentWave)
    readonly property color accentMid: hexMix(pal.mid, pal.light, accentWave * 0.5)
    readonly property color accentDeep: hexMix(pal.deep, pal.deep2, accentWave)
    readonly property color accentDeep2: hexMix(pal.deep2, pal.deep, accentWave)
    // the light accent with see-through-ness `a` (edges, glows, outlines)
    function lit(a) { return Qt.rgba(accentLight.r, accentLight.g, accentLight.b, a); }
    // 3.9.0: the second light accent (the bottom-right cut's edge, etc.)
    function lit2(a) { return Qt.rgba(accentLight2.r, accentLight2.g, accentLight2.b, a); }
    // 4.0: the accent itself (and its second colour) with see-through-ness `a`:
    // selected rows, switches, focus rings. These were fixed Vertex blue before,
    // so they ignored the accent colour you picked.
    function acc(a) { return Qt.rgba(accent.r, accent.g, accent.b, a); }
    function acc2(a) { return Qt.rgba(accent2.r, accent2.g, accent2.b, a); }
    property FileView accentAnimFile: FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/facet/accent-animated"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: accentAnimate = true
        onLoadFailed: accentAnimate = false
    }

    // 3.10.0: taskbar style (Settings > Look & feel > Taskbar). Kept in
    // ~/.local/state/facet/taskbar-style (one word); "vertex" if missing.
    readonly property var taskbarStyles: [
        { id: "vertex",   label: "Vertex",   blurb: "Edge to edge with the crystal texture" },
        { id: "floating", label: "Floating", blurb: "One bar lifted off the screen edges" },
        { id: "islands",  label: "Islands",  blurb: "Three separate floating pieces" },
        { id: "clear",    label: "Clear",    blurb: "See-through glass, no texture" },
        { id: "solid",    label: "Solid",    blurb: "Deep and plain with an accent line" }
    ]
    function validTaskbar(s) {
        for (var i = 0; i < taskbarStyles.length; i++) if (taskbarStyles[i].id === s) return true;
        return false;
    }
    property string taskbarStyle: "vertex"
    property FileView taskbarFile: FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/facet/taskbar-style"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            var n = text().trim();
            taskbarStyle = validTaskbar(n) ? n : "vertex";
        }
        onLoadFailed: taskbarStyle = "vertex"
    }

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
        // 3.9.1: trucking scenes
        { id: "redrock", label: "Red Rock Sunset", dir: "VertexRedRock" },
        { id: "rockies", label: "Rocky Mountain Morning", dir: "VertexRockies" },
        { id: "coasthwy", label: "Coast Highway", dir: "VertexCoastHighway" },
        { id: "motherroad", label: "Mother Road Night", dir: "VertexMotherRoad" }
    ]
    readonly property var wallpaperSizes: [
        [3440, 1440], [5120, 1440], [2560, 1080], [3840, 2160], [2560, 1600],
        [2048, 1536], [1440, 2560], [2160, 3840]
    ]
    // 4.0: your own picture (facet-wallpaper picture FILE; "" = none kept)
    property string ownPicture: ""
    property FileView ownFile: FileView {
        path: stateDir + "/own-picture"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: ownPicture = text().trim().charAt(0) === "/" ? "file://" + encodeURI(text().trim()).replace(/#/g, "%23").replace(/\?/g, "%3F") : ""
        onLoadFailed: ownPicture = ""
    }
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
        { id: "leaf",  label: "Leaf",    blurb: "Top-left and bottom-right rounded" },
        // 3.9.0
        { id: "notch", label: "Notch",   blurb: "Just the top-left corner cut" },
        { id: "mirror", label: "Mirror", blurb: "Top-right and bottom-left cut" },
        { id: "bubble", label: "Bubble", blurb: "Extra round, soft and bubbly" }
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
    function isRounded(s) { return s === "round" || s === "soft" || s === "leaf" || s === "bubble"; }
    // panel cut size and button/tile cut size for the cut family
    function cutFor(s, small) {
        if (s === "cut" || s === "notch" || s === "mirror") return small ? 10 : 22;
        return s === "gem" ? (small ? 7 : 15) : 0;
    }
    readonly property int cut: cutFor(cornerStyle, false)
    readonly property int cutSmall: cutFor(cornerStyle, true)
    // cut sizes per corner, clockwise from the top left
    function cutsFor(s, c) {
        if (s === "gem") return [c, c, c, c];
        if (s === "cut") return [c, 0, c, 0];
        if (s === "notch") return [c, 0, 0, 0];
        if (s === "mirror") return [0, c, 0, c];
        return [0, 0, 0, 0];
    }
    // outline of a cut-family shape (closed polyline)
    function cutOutline(s, c, w, h) {
        var k = cutsFor(s, c);
        return [Qt.point(k[0], 0), Qt.point(w - k[1], 0), Qt.point(w, k[1]), Qt.point(w, h - k[2]),
                Qt.point(w - k[2], h), Qt.point(k[3], h), Qt.point(0, h - k[3]), Qt.point(0, k[0]), Qt.point(k[0], 0)];
    }
    // 3.9.2: the lit edges follow the corner style, so a corner that isn't cut
    // (Mirror's top left, Notch's bottom right…) gets a straight lit corner, not
    // a diagonal over a square corner (which looked like a shadow in the corner).
    function litTL(s, c, w, h) {
        var k = cutsFor(s, c)[0];
        return [Qt.point(0, k + h * 0.25), Qt.point(0, k), Qt.point(k, 0), Qt.point(k + w * 0.2, 0)];
    }
    function litBR(s, c, w, h) {
        var k = cutsFor(s, c)[2];
        return [Qt.point(w, h - k - h * 0.25), Qt.point(w, h - k), Qt.point(w - k, h), Qt.point(w - k - w * 0.2, h)];
    }
    // radius of one corner ("tl", "tr", "br", "bl") for the rounded family;
    // `r` is what Rounded uses there.
    function radiusFor(s, r, corner) {
        if (s === "round") return r;
        if (s === "soft") return Math.round(r * 0.4);
        if (s === "bubble") return Math.round(r * 1.7);
        if (s === "leaf") return (corner === "tl" || corner === "br") ? Math.round(r * 1.2) : Math.min(3, r);
        return 0;
    }
    // A single radius for small things (buttons, tiles, chips): `round` is the
    // Rounded value, `cut` the value the cut family used.
    function cornerR(round, cutValue) {
        var s = cornerStyle;
        if (s === "round") return round;
        if (s === "soft") return Math.round(round * 0.45);
        if (s === "bubble") return Math.round(round * 1.5);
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
