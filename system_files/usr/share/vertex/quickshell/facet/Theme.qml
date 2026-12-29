pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Facet "glass" look: deep navy panels, soft white edges, blue-violet accent.
Singleton {
    // 4.3: themes (Settings > Look & feel > Theme), kept in ~/.local/state/facet/theme
    // (one word; "halo" if missing). `light` ones have
    // dark writing on pale glass. over() is the faint layer on top of a panel (white on
    // dark, ink on light) and shade() the darker one: use them, not fixed white or black.
    // 5.0: "halo", nearly black with a touch of blue, is Alloy's look now. "dark" is 4.x's navy.
    // Alloy 0.0.1: "alloy" (light brushed metal) and "night" (dark metal) are Alloy's own.
    readonly property var themes: ({
        alloy: { label: "Alloy", blurb: "Light brushed metal", light: true, panel: [0.914, 0.929, 0.937, 1], strong: [0.945, 0.953, 0.961, 1], win: "#f4f6f7", win2: "#e3e7ea", solid: "#e9edef", text: "#1c2328", dim: "#4f5c64", faint: "#6a777f" },
        night: { label: "Night", blurb: "Dark metal, easier in the evening", light: false, panel: [0.149, 0.192, 0.220, 1], strong: [0.129, 0.165, 0.188, 1], win: "#263138", win2: "#1c2328", solid: "#1c2328", text: "#eef1f3", dim: "#b3bec4", faint: "#87949b" },
        // 1.1: copper and steel. A theme can bring its own metal (`wall` is its background)
        copper: { label: "Copper", blurb: "Warm brushed copper", light: true, panel: [0.949, 0.871, 0.820, 1], strong: [0.965, 0.902, 0.859, 1], win: "#faf0e9", win2: "#f0dccf", solid: "#f3e0d3", text: "#2b160c", dim: "#5f3d2b", faint: "#84614d",
                  wall: "alloycopper", ink: "#4a1d08", metalTop: "#f3c9ab", metalBottom: "#b67650", plateTop: "#5c3420", plateBottom: "#2a160c", plateDim: "#e6cdbf", plateLight: "#f0cdb4", plateLight2: "#cb9270", plateHover: "#f9dfcc",
                  paper: "#fcf5f0", band: "#edd3c3", bandTab: "#f8e7dc", picked: "#f0d3c0", seam: "#8a5132", sheetTop: "#fdf0e7", sheetBottom: "#e6c5b0", deepTop: "#57301d", deepBottom: "#28140b" },
        steel: { label: "Steel", blurb: "Blue-grey brushed steel", light: false, panel: [0.227, 0.263, 0.294, 1], strong: [0.200, 0.235, 0.265, 1], win: "#343d44", win2: "#2b333a", solid: "#29313a", text: "#f3f6f8", dim: "#d2dbe1", faint: "#b1bdc6",
                  wall: "alloysteel", metalTop: "#74838e", metalBottom: "#4a5761", plateTop: "#20282f", plateBottom: "#0d1114", plateLight: "#66747f", plateLight2: "#414c55", plateHover: "#71808b",
                  paper: "#2b333a", band: "#3f4a53", bandTab: "#4c5862", picked: "#4a5a66", seam: "#1b2126", sheetTop: "#4a5660", sheetBottom: "#2b343b", deepTop: "#273038", deepBottom: "#10151a" },
        dark:  { label: "Navy",  blurb: "Deep navy", light: false, panel: [0.07, 0.09, 0.16, 0.80], strong: [0.05, 0.07, 0.12, 0.94], win: "#0d1222", win2: "#080a14", solid: "#06080d", text: "#eef2ff", dim: "#9aa6c4", faint: "#64708f" },
        black: { label: "Black", blurb: "Pure black, easiest at night", light: false, panel: [0.0, 0.0, 0.0, 0.82], strong: [0.012, 0.012, 0.016, 0.96], win: "#050506", win2: "#000000", solid: "#000000", text: "#f4f5f7", dim: "#a2a6b0", faint: "#6c707a" },
        slate: { label: "Slate", blurb: "Neutral grey, no blue in it", light: false, panel: [0.14, 0.15, 0.165, 0.84], strong: [0.115, 0.122, 0.135, 0.95], win: "#202227", win2: "#17181c", solid: "#121316", text: "#f1f2f4", dim: "#abb0ba", faint: "#7a808c" },
        plum:  { label: "Plum",  blurb: "Warm, dark purple", light: false, panel: [0.13, 0.07, 0.16, 0.82], strong: [0.10, 0.05, 0.125, 0.95], win: "#20112a", win2: "#130919", solid: "#0f0714", text: "#f8efff", dim: "#bda6cb", faint: "#866f95" },
        pine:  { label: "Pine",  blurb: "Deep forest green", light: false, panel: [0.045, 0.12, 0.105, 0.82], strong: [0.03, 0.085, 0.075, 0.95], win: "#0d211d", win2: "#071411", solid: "#050f0d", text: "#ecfaf4", dim: "#9abdb1", faint: "#66877c" },
        cocoa: { label: "Cocoa", blurb: "Dark chocolate brown", light: false, panel: [0.15, 0.11, 0.085, 0.84], strong: [0.115, 0.082, 0.062, 0.95], win: "#251b14", win2: "#17100b", solid: "#120c08", text: "#fdf4ec", dim: "#c8b3a3", faint: "#907c6d" },
        light: { label: "Light", blurb: "Bright frosted glass", light: true, panel: [0.955, 0.965, 0.99, 0.94], strong: [0.95, 0.96, 0.985, 0.97], win: "#f4f6fc", win2: "#e6eaf5", solid: "#ffffff", text: "#141a2c", dim: "#48526e", faint: "#737d98" },
        cream: { label: "Cream", blurb: "Bright and warm, like paper", light: true, panel: [0.98, 0.955, 0.915, 0.95], strong: [0.975, 0.95, 0.905, 0.97], win: "#fbf6ec", win2: "#f0e6d5", solid: "#fffaf0", text: "#2b2118", dim: "#64543f", faint: "#8d7b66" }
    })
    readonly property var themeOrder: ["alloy", "night", "copper", "steel", "dark", "black", "slate", "plum", "pine", "cocoa", "light", "cream"]
    property string themeName: "alloy"
    // pictures fill these whole screens (lock, sign-in, Big screen, photos, videos), so the
    // writing on them stays white whatever theme you picked
    property bool onPicture: false
    readonly property var look: themes[onPicture ? "night" : themeName] || themes.alloy
    readonly property bool light: look.light
    property FileView themeFile: FileView {
        path: stateDir + "/theme"
        blockLoading: true           // the first thing drawn is already in your theme
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { var n = text().trim(); themeName = themeOrder.indexOf(n) >= 0 ? n : "alloy"; }
        onLoadFailed: themeName = "alloy"
    }
    function four(c) { return Qt.rgba(c[0], c[1], c[2], c[3]); }
    function over(a) { return light ? Qt.rgba(0.11, 0.17, 0.21, a) : Qt.rgba(1, 1, 1, a); }
    function shade(a) { return light ? Qt.rgba(0.10, 0.14, 0.30, a * 0.22) : Qt.rgba(0, 0, 0, a); }
    readonly property color panel: four(look.panel)
    readonly property color panelStrong: four(look.strong)
    readonly property color win: look.win               // an app's window, top and bottom
    readonly property color win2: look.win2
    readonly property color room: themeName === "dark" ? "#0a0d17" : look.win2     // a plain app window
    readonly property color solid: look.solid
    readonly property color edge: over(light ? 0.19 : 0.11)
    readonly property color hover: over(0.08)
    readonly property color pressed: over(0.14)
    readonly property color field: over(0.06)
    readonly property color card: light ? "#ffffff" : over(0.07)      // Alloy: a card in an app's window
    readonly property color text: look.text
    readonly property color dim: look.dim
    readonly property color faint: look.faint
    // 3.1.0: accent colour (Settings > Look & feel > Accent colour). Each choice
    // is a matched pair (like Alloy's blue and violet) plus their lighter and
    // deeper shades, so every edge, glow, switch and button follows along.
    // Kept in ~/.local/state/facet/accent (one word); "vertex" if missing.
    property string accentName: "petrol"
    // 3.6.0: the sign-in screen shows the accent of the account it's signing in to
    property string accentOverride: ""
    readonly property var accents: ({
        petrol:    { label: "Petrol", a: "#0b6878", b: "#0b6878", light: "#8fcbd7", light2: "#8fcbd7", mid: "#3a93a3", deep: "#0a4a56", deep2: "#0a4a56" },
        vertex:    { label: "Violet", a: "#5b8cff", b: "#8b5cf6", light: "#8fb0ff", light2: "#a48dfb", mid: "#6d95ff", deep: "#2a3a8f", deep2: "#2d1b6b" },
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
        candycane: { label: "Candy Cane", a: "#ef233c", b: "#f8fafc", light: "#f68694", light2: "#fbfcfd", mid: "#f37686", deep: "#54172d", deep2: "#575c6a" },
        evergreen: { label: "Evergreen", a: "#1f8a5b", b: "#c8a24a", light: "#84bfa5", light2: "#e1cc9b", mid: "#669e6a", deep: "#113837", deep2: "#474032" },
        holly:     { label: "Holly", a: "#16a34a", b: "#dc2626", light: "#7fcc9b", light2: "#ec8888", mid: "#668d56", deep: "#0f4032", deep2: "#4e1826" },
        frost:     { label: "Frost", a: "#a5d8ff", b: "#e0f2fe", light: "#ceeaff", light2: "#eef8fe", mid: "#bfe4ff", deep: "#3c516b", deep2: "#4f5a6b" },
        aqua:      { label: "Aqua", a: "#06d6d6", b: "#22d3ee", light: "#76e8e8", light2: "#85e7f6", mid: "#2bdae1", deep: "#09515e", deep2: "#125066" },
        seafoam:   { label: "Seafoam", a: "#8de4c1", b: "#6ec6d8", light: "#c0f0dd", light2: "#afe0ea", mid: "#92dfcf", deep: "#355558", deep2: "#2b4c5f" },
        pistachio: { label: "Pistachio", a: "#b5d99c", b: "#7fb685", light: "#d6eac9", light2: "#b9d7bc", mid: "#b0d4a2", deep: "#41524c", deep2: "#304644" },
        olive:     { label: "Olive", a: "#a3a847", b: "#6b7a2e", light: "#cccf9a", light2: "#aeb68c", mid: "#9fa656", deep: "#3c4231", deep2: "#2a3329" },
        mustard:   { label: "Mustard", a: "#e3b23c", b: "#b0802a", light: "#f0d594", light2: "#d4b98a", mid: "#d9ae4f", deep: "#50452d", deep2: "#403527" },
        honey:     { label: "Honey", a: "#ffc145", b: "#ff8a3d", light: "#ffdd99", light2: "#ffbf94", mid: "#ffba59", deep: "#594a30", deep2: "#59382d" },
        tangerine: { label: "Tangerine", a: "#ff7a00", b: "#ffb703", light: "#ffb673", light2: "#ffd774", mid: "#ff9a1f", deep: "#59331a", deep2: "#59471b" },
        rust:      { label: "Rust", a: "#c2512a", b: "#7c2d12", light: "#dd9f8a", light2: "#b78c7d", mid: "#b75c3d", deep: "#462627", deep2: "#2f1b20" },
        maple:     { label: "Maple", a: "#d1361f", b: "#f59e0b", light: "#e69084", light2: "#faca79", mid: "#e06a35", deep: "#4a1e24", deep2: "#563f1d" },
        wine:      { label: "Wine", a: "#9b1c4a", b: "#5b1035", light: "#c8829b", light2: "#a57c90", mid: "#96345a", deep: "#391532", deep2: "#25112b" },
        plum:      { label: "Plum", a: "#8e4585", b: "#5e2a84", light: "#c199bc", light2: "#a68abb", mid: "#8f5493", deep: "#352244", deep2: "#261a44" },
        grape:     { label: "Grape", a: "#7c3aed", b: "#c026d3", light: "#b793f5", light2: "#dc88e7", mid: "#9e4ce8", deep: "#2f1f66", deep2: "#45185d" },
        flamingo:  { label: "Flamingo", a: "#ff6f91", b: "#ff9671", light: "#ffb0c2", light2: "#ffc5b1", mid: "#ff8b96", deep: "#593048", deep2: "#593c3e" },
        cotton:    { label: "Cotton Candy", a: "#ff9ecf", b: "#8ecbff", light: "#ffcae5", light2: "#c1e2ff", mid: "#e1b6e1", deep: "#593f5c", deep2: "#354d6b" },
        denim:     { label: "Denim", a: "#4f7cac", b: "#2f4b6e", light: "#9eb7d1", light2: "#8d9caf", mid: "#5c7fa6", deep: "#213451", deep2: "#17243d" },
        steel:     { label: "Steel", a: "#7d93ad", b: "#4b5d73", light: "#b8c4d2", light2: "#9ca6b2", mid: "#7f92a8", deep: "#2f3b51", deep2: "#1f2a3f" }
    })
    readonly property var accentOrder: ["petrol", "vertex", "ocean", "aurora", "ember", "rose", "gold", "graphite", "sky", "lagoon", "mint", "forest", "lime", "citrus", "sunset", "coral", "ruby", "crimson", "cherry", "magenta", "orchid", "lavender", "indigo", "cobalt", "arctic", "teal", "jade", "copper", "amber", "bronze", "sand", "peach", "bubblegum", "neon", "cyber", "volcano", "midnight", "silver", "candycane", "evergreen", "holly", "frost", "aqua", "seafoam", "pistachio", "olive", "mustard", "honey", "tangerine", "rust", "maple", "wine", "plum", "grape", "flamingo", "cotton", "denim", "steel"]
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/facet"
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
    // 6.3: a touch screen, and tablet mode (tablet.py; Settings > Touch & tablet). `touch`
    // shows what otherwise waits for the pointer; `tablet` also makes things bigger.
    property bool touch: false
    property bool tablet: false
    property bool touchKeys: false                  // the on-screen keyboard comes up by itself
    property bool touchSwipe: false                 // swiping in from the screen's edges
    function readTablet(t) {
        var v = {};
        try { v = JSON.parse(t) || {}; } catch (e) {}
        touch = v.touch === true || v.tablet === true;
        tablet = v.tablet === true;
        touchKeys = v.keys === true;
        touchSwipe = v.swipe === true;
    }
    property FileView tabletFile: FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/vertex-tablet.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: readTablet(text())
        onLoadFailed: readTablet("")
    }
    readonly property var pal: (accents[accentOverride || accentName] || accents.petrol)
    // 3.9.0: animated accents (Settings > Look & feel > Animate). The pair's two
    // colours slowly trade places, so every edge, glow and button shimmers. It
    // ticks about 15 times a second (light on the GPU), and holds still while a
    // window is maximised or full screen (games: set by Wallpaper.qml), with
    // Reduce motion on, and on the sign-in screen.
    readonly property bool accentAnimate: false      // Alloy: no accent lighting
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
    // (on a light theme the "light" shades are the deeper ones: they're for writing and thin lines)
    readonly property color accentLight: light ? inked(hexMix(pal.a, pal.b, accentWave)) : hexMix(pal.light, pal.light2, accentWave)
    readonly property color accentLight2: light ? inked(hexMix(pal.b, pal.a, accentWave)) : hexMix(pal.light2, pal.light, accentWave)
    function inked(c) {      // dark enough to read on pale glass, whatever the colour
        var y = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b, k = y > 0.36 ? 0.36 / y : 1;
        return Qt.rgba(c.r * k, c.g * k, c.b * k, 1);
    }
    readonly property color accentMid: hexMix(pal.mid, pal.light, accentWave * 0.5)
    readonly property color accentDeep: hexMix(pal.deep, pal.deep2, accentWave)
    readonly property color accentDeep2: hexMix(pal.deep2, pal.deep, accentWave)
    // the light accent with see-through-ness `a` (edges, glows, outlines)
    function lit(a) { return Qt.rgba(accentLight.r, accentLight.g, accentLight.b, a); }
    // 3.9.0: the second light accent (the bottom-right cut's edge, etc.)
    function lit2(a) { return Qt.rgba(accentLight2.r, accentLight2.g, accentLight2.b, a); }
    // 4.0: the accent itself (and its second colour) with see-through-ness `a`:
    // selected rows, switches, focus rings. These were fixed Alloy blue before,
    // so they ignored the accent colour you picked.
    function acc(a) { return Qt.rgba(accent.r, accent.g, accent.b, a); }
    function acc2(a) { return Qt.rgba(accent2.r, accent2.g, accent2.b, a); }
    // 5.0 "Halo": the colour of the line of light at `t` (0 = left edge of the screen,
    // 1 = right): your accent, brightest a third of the way in, then its second colour.
    function haloAt(t, a) { var e = edge; return Qt.rgba(e.r, e.g, e.b, e.a * (a === undefined ? 1 : a)); }     // Alloy: a plain metal edge, no light
    readonly property bool halo: cornerStyle === "halo"
    // panels rise out of the taskbar's line of light (LiftCard.qml)
    readonly property bool lifts: halo && taskbarStyle === "halo"
    // the Halo taskbar itself: solid, so the panels above it join on without a seam
    readonly property color barInk: solid
    // 5.4 "Glass": the line's light falls down into the taskbar. Its colour just under the
    // line at `t` (0..1 across the screen), solid, so panels can join on without a seam.
    readonly property real glassLight: 0
    function glassTop(t) { return barInk; }
    // Alloy: dark metal ends, and what's written on them (the same on every theme)
    readonly property color plateTop: look.plateTop || (light ? "#36424a" : "#12181c")
    readonly property color plateBottom: look.plateBottom || (light ? "#161c20" : "#080b0d")
    readonly property color plateText: "#f4f6f7"
    readonly property color plateDim: look.plateDim || ("#c0cbd1")
    readonly property color metalTop: look.metalTop || (themeName === "alloy" ? "#f1f4f5" : themeName === "night" ? "#3a474f" : Qt.lighter(solid, light ? 1.02 : 1.7))
    readonly property color metalBottom: look.metalBottom || (themeName === "alloy" ? "#bac3c9" : themeName === "night" ? "#232d33" : solid)
    // your accent as a solid plate on the dark metal: a touch lighter so it stands out
    readonly property color accentOnDark: { var y = 0.299 * accent.r + 0.587 * accent.g + 0.114 * accent.b; return y < 0.30 ? Qt.lighter(accent, 1.3) : y > 0.5 ? Qt.darker(accent, y / 0.5) : accent; }
    // a sheet that comes up (light), and Start's (dark), top to bottom
    readonly property color sheetTop: look.sheetTop || (light ? "#f7f9fa" : "#2b363c")
    readonly property color sheetBottom: look.sheetBottom || (light ? "#d0d8dc" : "#1d252a")
    readonly property color deepTop: look.deepTop || (light ? "#323e45" : "#1b2328")
    readonly property color deepBottom: look.deepBottom || (light ? "#1a2126" : "#0b0f12")
    readonly property color deepMid: Qt.rgba((deepTop.r + deepBottom.r) / 2, (deepTop.g + deepBottom.g) / 2, (deepTop.b + deepBottom.b) / 2, 1)
    readonly property color metalMid: Qt.rgba((metalTop.r + metalBottom.r) / 2, (metalTop.g + metalBottom.g) / 2, (metalTop.b + metalBottom.b) / 2, 1)
    // 2.3 "Glass": the big sheets (Start, Quick controls, the taskbar's middle, windows) let a
    // little of the blurred background through; keys, frames and edges stay metal. Niri does the
    // blurring, only where a window asks (BackgroundEffect.blurRegion, GlassShape.qml).
    // Settings > Look > See-through glass; kept in ~/.local/state/facet/glass ("off", or missing).
    property bool glass: true
    property FileView glassFile: FileView {
        path: stateDir + "/glass"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: glass = text().trim() !== "off"
        onLoadFailed: glass = true
    }
    function solidOf(c) { return Qt.rgba(c.r, c.g, c.b, 1); }
    function thin(c, a) { return Qt.rgba(c.r, c.g, c.b, glass ? a : 1); }
    readonly property color glassDeep: thin(light ? Qt.darker(deepTop, 1.55) : deepTop, 0.87)          // dark glass, top and bottom
    readonly property color glassDeep2: thin(light ? Qt.darker(deepBottom, 1.35) : deepBottom, 0.89)
    readonly property color glassSheet: thin(light ? Qt.lighter(sheetTop, 1.02) : sheetTop, 0.84)       // light glass
    readonly property color glassSheet2: thin(light ? Qt.lighter(sheetBottom, 1.06) : sheetBottom, light ? 0.78 : 0.88)
    readonly property color glassPage: thin(page, 0.84)                 // a window you work in
    readonly property color glassRoom: thin(room, 0.86)
    readonly property color glassPaper: thin(paper, 0.88)
    readonly property color glassKey: light ? Qt.rgba(1, 1, 1, glass ? 0.80 : 1) : glass ? Qt.rgba(1, 1, 1, 0.10) : plateLight
    readonly property color rail: light ? "#fbfcfd" : "#8f9da5"         // a polished metal edge
    readonly property color rail2: light ? "#93a0a7" : "#3a464d"
    readonly property color glint: Qt.rgba(1, 1, 1, light ? 0.95 : 0.30)
    readonly property real gloss: !glass ? 0 : light ? 0.20 : 0.10      // soft bands of light across a sheet
    // 1.1: how strongly the metal is brushed (Grain.qml) and its bands of light, for a plate
    // of this colour: the darker it is, the less it takes
    function shine(c) { return 0.3 * c.r + 0.59 * c.g + 0.11 * c.b; }
    function grainOn(c) { return 0.028 + 0.062 * shine(c); }      // 2.0: satin: finer than 1.x, so words sit on it easily
    function sheenOn(c) { var y = shine(c); return 0.05 + 0.5 * y * (1 - y); }      // (nearly white metal can't get any lighter)
    readonly property color grainInk: look.ink || "#0a1216"
    readonly property real grain: grainOn(metalMid)
    readonly property real sheen: sheenOn(metalMid)
    readonly property color plateLight: look.plateLight || (light ? "#e6ebed" : "#46545c")          // a plate on the metal, and under the pointer
    readonly property color plateLight2: look.plateLight2 || (light ? "#b7c1c6" : "#323e45")
    readonly property color plateHover: look.plateHover || (light ? "#f7f9fa" : "#56656e")
    readonly property color paper: look.paper || (light ? "#f7f9fa" : "#20292e")               // what you read and work on
    readonly property color page: Qt.darker(paper, light ? 1.045 : 1.2)          // 2.0: behind the cards in Settings
    readonly property color rule: over(light ? 0.13 : 0.12)                     // the line under a setting
    readonly property color band: look.band || (light ? "#dfe5e8" : "#2b363c")                // the strip of tabs above it
    readonly property color bandTab: look.bandTab || (light ? "#eef2f3" : "#36434a")
    readonly property color picked: look.picked || (light ? "#d5e2e5" : "#3a4a52")
    readonly property color seam: look.seam || (light ? "#8d9aa1" : "#0f1518")
    // 5.0: app icons as bare lines (like the rest of Halo), or 4.x's crystal tiles.
    // Kept in ~/.local/state/facet/icon-style (one word); "lines" if missing.
    property string iconStyle: "lines"
    property FileView iconFile: FileView {
        path: stateDir + "/icon-style"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: iconStyle = text().trim() === "crystal" ? "crystal" : "lines"
        onLoadFailed: iconStyle = "lines"
    }
    // { icon name: its folder } for every line icon (written by tools/make_icons.py)
    property var lineIcons: ({})
    property FileView lineFile: FileView {
        path: "/usr/share/icons/Halo/names"
        blockLoading: true
        printErrors: false
        onLoaded: {
            var o = {};
            text().split("\n").forEach(function (l) { var i = l.indexOf("/"); if (i > 0) o[l.substring(i + 1)] = l.substring(0, i); });
            lineIcons = o;
        }
        onLoadFailed: lineIcons = ({})
    }

    // 3.10.0: taskbar style (Settings > Look & feel > Taskbar). Kept in
    // ~/.local/state/facet/taskbar-style (one word); "halo" if missing (5.0).
    readonly property var taskbarStyles: [
        { id: "halo",     label: "Bridge",   blurb: "Dark glass, the clock on a block of metal" },
        { id: "vertex",   label: "Crystal",  blurb: "Edge to edge with the crystal texture" },
        { id: "floating", label: "Floating", blurb: "One bar lifted off the screen edges" },
        { id: "islands",  label: "Islands",  blurb: "Three separate floating pieces" },
        { id: "clear",    label: "Clear",    blurb: "See-through glass, no texture" },
        { id: "solid",    label: "Solid",    blurb: "Deep and plain with an accent line" },
        // 4.3
        { id: "tinted",   label: "Tinted",   blurb: "Glass washed in your accent colour" },
        { id: "dock",     label: "Dock",     blurb: "Your apps in a floating dock in the middle" }
    ]
    // 4.3: more taskbar choices (facet-look bar KEY VALUE), one "key=value" a line in
    // ~/.local/state/facet/taskbar-options. Anything missing or odd is the first one.
    readonly property var barChoices: ({
        size: ["normal", "small", "large"], apps: ["left", "center", "right"], clock: ["center", "left", "right"], stand: ["on", "off"], song: ["on", "off"], volume: ["slider", "number"], corner: ["on", "off"], names: ["on", "off"], search: ["box", "icon", "off"],
        date: ["on", "off"], weather: ["full", "short"], desktops: ["on", "off"], overview: ["on", "off"]
    })
    property var barOptions: ({})
    function barOption(key) {
        var v = barOptions[key];
        return barChoices[key].indexOf(v) >= 0 ? v : barChoices[key][0];
    }
    property FileView barFile: FileView {
        path: stateDir + "/taskbar-options"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            var o = {};
            text().split("\n").forEach(function (l) { var i = l.indexOf("="); if (i > 0) o[l.substring(0, i)] = l.substring(i + 1).trim(); });
            barOptions = o;
        }
        onLoadFailed: barOptions = ({})
    }
    function validTaskbar(s) {
        for (var i = 0; i < taskbarStyles.length; i++) if (taskbarStyles[i].id === s) return true;
        return false;
    }
    property string taskbarStyle: "halo"
    property FileView taskbarFile: FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/facet/taskbar-style"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            var n = text().trim();
            taskbarStyle = validTaskbar(n) ? n : "halo";
        }
        onLoadFailed: taskbarStyle = "halo"
    }

    property FileView accentFile: FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/facet/accent"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            var n = text().trim();
            accentName = accentOrder.indexOf(n) >= 0 ? n : "petrol";
        }
        onLoadFailed: accentName = "petrol"
    }
    // 1.3: the backgrounds, every one a real 3D render (tools/renders; facet-wallpaper NAME).
    // "sizes" are the shapes each one comes in; the closest shape to the screen is used.
    readonly property var wallpapers: [
        { id: "alloy", label: "Match my theme", dir: "AlloyMetal" },        // the metal that goes with the theme (metalWall)
        { id: "blades", label: "Blades", dir: "AlloyBlades" },              // 2.0
        { id: "bladesnight", label: "Blades Night", dir: "AlloyBladesNight" },
        { id: "aluminium", label: "Alloy", dir: "AlloyMetal" },              // 1.3.1: always the light one
        { id: "alloynight", label: "Alloy Night", dir: "AlloyNight" },
        { id: "alloycopper", label: "Alloy Copper", dir: "AlloyCopper" },
        { id: "alloysteel", label: "Alloy Steel", dir: "AlloySteel" },
        { id: "nighthaul", label: "Night Haul", dir: "AlloyNightHaul" },
        { id: "firstlight", label: "First Light", dir: "AlloyFirstLight" },
        { id: "aurora", label: "Northern Lights", dir: "AlloyAurora" },
        { id: "redrock", label: "Red Rock", dir: "AlloyRedRock" },
        { id: "dunes", label: "Golden Dunes", dir: "AlloyDunes" },
        { id: "ocean", label: "Open Ocean", dir: "AlloyOcean" },
        { id: "liquid", label: "Liquid Metal", dir: "AlloyLiquid" },
        { id: "heat", label: "Heat Tint", dir: "AlloyHeat" },
        { id: "turned", label: "Turned Metal", dir: "AlloyTurned" }
    ]
    // what someone who had one of the old drawn ones gets instead (facet-wallpaper has the same)
    readonly property var oldWallpapers: ({ rockies: "firstlight", peaks: "firstlight", shore: "aurora", halo: "aurora", halorise: "aurora", motherroad: "nighthaul", coasthwy: "nighthaul", waves: "liquid" })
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
    readonly property string signInWallpaper: metalWall
    // the metal background that goes with the theme
    readonly property string metalWall: (themes[themeName] || themes.alloy).wall || (light ? "blades" : "bladesnight")
    function wallpaperDir(id) {
        for (var i = 0; i < wallpapers.length; i++)
            if (wallpapers[i].id === id) return wallpapers[i].dir;
        return "";
    }
    function wallpaperFile(id, w, h) {
        var dir = wallpaperDir(id) || "AlloyMetal";
        var r = w > 0 && h > 0 ? w / h : 16 / 9;
        var best = wallpaperSizes[0], bestDiff = 1e9;
        for (var i = 0; i < wallpaperSizes.length; i++) {
            var d = Math.abs(Math.log((wallpaperSizes[i][0] / wallpaperSizes[i][1]) / r));
            if (d < bestDiff - 1e-6) { bestDiff = d; best = wallpaperSizes[i]; }
        }
        return "file:///usr/share/wallpapers/" + dir + "/contents/images/" + best[0] + "x" + best[1] + ".jpg";
    }
    // a small one, for picking: "Match my theme" shows what it is right now
    function wallpaperThumb(id) {
        return "file:///usr/share/wallpapers/" + (wallpaperDir(id === "alloy" ? metalWall : id) || "AlloyMetal") + "/contents/screenshot.jpg";
    }

    readonly property color good: light ? "#0b7a55" : "#34d399"
    readonly property color warn: light ? "#a15c07" : "#fbbf24"
    readonly property color bad: light ? "#c81e2b" : "#f87171"

    readonly property string font: "Barlow"
    readonly property string mono: "JetBrains Mono"

    // Alloy 2 (2.0.0, design branch): cut corners at the logo's angle instead of
    // rounded ones. `cut` is the panel corner, `cutSmall` buttons and tiles.
    // Settings > Look & feel > Corner style can switch back to rounded (1.x).
    // 3.8.0: six corner styles. The "cut" family (cut, gem, sharp) draws panels as
    // straight-edged shapes; the "rounded" family (round, soft, leaf) uses curves.
    readonly property var cornerStyles: [
        { id: "halo",  label: "Metal",   blurb: "Straight and nearly square, like machined metal" },
        { id: "cut",   label: "Cut",     blurb: "Two corners cut at the logo's angle (Alloy 2)" },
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
        return Quickshell.env("VERTEX_ROUND_CORNERS") === "1" ? "round" : "halo";
    }
    // 5.0: follows the file too (facet-look whole and upgrade change it from outside)
    property FileView cornerFile: FileView {
        path: stateDir + "/corner-style"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { var n = text().trim(); if (validCorner(n)) cornerStyle = n; }
    }
    readonly property bool roundCorners: isRounded(cornerStyle)
    function isRounded(s) { return s === "round" || s === "soft" || s === "leaf" || s === "bubble"; }
    // panel cut size and button/tile cut size for the cut family
    function cutFor(s, small) {
        if (s === "cut" || s === "notch" || s === "mirror") return small ? 10 : 22;
        if (s === "halo") return 0;
        return s === "gem" ? (small ? 7 : 15) : 0;
    }
    readonly property int cut: cutFor(cornerStyle, false)
    readonly property int cutSmall: cutFor(cornerStyle, true)
    // cut sizes per corner, clockwise from the top left
    function cutsFor(s, c) {
        if (s === "halo") return [c, c, 0, 0];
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
    // Halo's top is a HaloLine; these are its two slanted ends.
    function litTL(s, c, w, h) {
        if (s === "halo") return [Qt.point(0, c), Qt.point(c, 0)];
        var k = cutsFor(s, c)[0];
        return [Qt.point(0, k + h * 0.25), Qt.point(0, k), Qt.point(k, 0), Qt.point(k + w * 0.2, 0)];
    }
    function litBR(s, c, w, h) {
        if (s === "halo") return [Qt.point(w - c, 0), Qt.point(w, c)];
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
        if (s === "halo") return Math.min(8, round);          // 2.0: softly rounded
        return cutValue;
    }
    readonly property color ink: "#05070f"          // deepest navy (sign-in, game mode)
    readonly property color edgeLit: lit(0.55)
    readonly property int islandGap: 16             // space between the taskbar's three islands
    readonly property int barHeight2: 28 + barHeight

    readonly property int radius: 18
    readonly property int smallRadius: 12
    readonly property int gap: 10
    readonly property int railWidth: 60
    readonly property int barHeight: tablet ? 64 : barOption("size") === "small" ? 42 : barOption("size") === "large" ? 64 : 52      // 4.3
    readonly property int anim: reduceMotion ? 0 : 160

    // Facet's motion (1.2.0): one set of timings for everything. Opening is a
    // touch slower than closing; "Reduce motion" in Settings turns it all off.
    property bool reduceMotion: Quickshell.env("FACET_REDUCE_MOTION") === "1"
    readonly property int motionFast: reduceMotion ? 0 : 120
    readonly property int motionNormal: reduceMotion ? 0 : 220
    readonly property int motionSlow: reduceMotion ? 0 : 460
    // Alloy: everything arrives along the taskbar's slant. How far something `d` pixels
    // below its place is to the side of it (0.55 across for each one down).
    readonly property real leanBy: 0.55
}
