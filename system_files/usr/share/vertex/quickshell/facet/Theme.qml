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
    readonly property var accents: ({
        vertex:   { label: "Vertex",   a: "#5b8cff", b: "#8b5cf6", light: "#8fb0ff", light2: "#a48dfb", mid: "#6d95ff", deep: "#2a3a8f", deep2: "#2d1b6b" },
        ocean:    { label: "Ocean",    a: "#22b8cf", b: "#3b82f6", light: "#7dd3fc", light2: "#93c5fd", mid: "#38bdf8", deep: "#0e4a5c", deep2: "#1e3a8a" },
        aurora:   { label: "Aurora",   a: "#2dd4a7", b: "#14b8a6", light: "#86efcb", light2: "#5eead4", mid: "#34d3b0", deep: "#0f4a3c", deep2: "#134e4a" },
        ember:    { label: "Ember",    a: "#fb8c3c", b: "#ef4444", light: "#fdba74", light2: "#fca5a5", mid: "#f97350", deep: "#6b2a10", deep2: "#701c1c" },
        rose:     { label: "Rose",     a: "#f472b6", b: "#a855f7", light: "#f9a8d4", light2: "#d8b4fe", mid: "#e879c9", deep: "#6d1a47", deep2: "#4c1d7a" },
        gold:     { label: "Gold",     a: "#f5b942", b: "#f2853a", light: "#fde68a", light2: "#fdc58a", mid: "#f6a33e", deep: "#5e3f0f", deep2: "#6b3510" },
        graphite: { label: "Graphite", a: "#9aa8bf", b: "#6b7a93", light: "#e2e8f0", light2: "#cbd5e1", mid: "#b4c0d3", deep: "#334155", deep2: "#1e293b" }
    })
    readonly property var accentOrder: ["vertex", "ocean", "aurora", "ember", "rose", "gold", "graphite"]
    readonly property var pal: accents[accentName] || accents.vertex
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
    readonly property color good: "#34d399"
    readonly property color warn: "#fbbf24"
    readonly property color bad: "#f87171"

    readonly property string font: "Inter"
    readonly property string mono: "JetBrains Mono"

    // Vertex 2 (2.0.0, design branch): cut corners at the logo's angle instead of
    // rounded ones. `cut` is the panel corner, `cutSmall` buttons and tiles.
    // Settings > Look & feel > Corner style can switch back to rounded (1.x).
    property bool roundCorners: Quickshell.env("VERTEX_ROUND_CORNERS") === "1"
    readonly property int cut: roundCorners ? 0 : 22
    readonly property int cutSmall: roundCorners ? 0 : 10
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
