pragma Singleton

import QtQuick

// Vertex 2 look for Vertex Browser: the shell's Theme tokens without Quickshell
// (the browser runs on its own Qt WebEngine host, see build_files/vertex-browser).
QtObject {
    readonly property color panel: Qt.rgba(0.07, 0.09, 0.16, 0.80)
    readonly property color panelStrong: Qt.rgba(0.05, 0.07, 0.12, 0.96)
    readonly property color edge: Qt.rgba(1, 1, 1, 0.11)
    readonly property color hover: Qt.rgba(1, 1, 1, 0.08)
    readonly property color pressed: Qt.rgba(1, 1, 1, 0.14)
    readonly property color field: Qt.rgba(1, 1, 1, 0.06)
    readonly property color text: "#eef2ff"
    readonly property color dim: "#9aa6c4"
    readonly property color faint: "#64708f"
    readonly property color good: "#34d399"
    readonly property color warn: "#fbbf24"
    readonly property color bad: "#f87171"
    readonly property color ink: "#070a16"
    // 3.1.0: accent colour from Settings > Look & feel (vertex-browser passes it
    // in VERTEX_ACCENT when the browser opens). Same names as the shell's Theme.
    readonly property var accents: ({
        vertex:   { a: "#5b8cff", b: "#8b5cf6", light: "#8fb0ff", light2: "#a48dfb", mid: "#6d95ff", deep: "#2a3a8f", deep2: "#2d1b6b" },
        ocean:    { a: "#22b8cf", b: "#3b82f6", light: "#7dd3fc", light2: "#93c5fd", mid: "#38bdf8", deep: "#0e4a5c", deep2: "#1e3a8a" },
        aurora:   { a: "#2dd4a7", b: "#14b8a6", light: "#86efcb", light2: "#5eead4", mid: "#34d3b0", deep: "#0f4a3c", deep2: "#134e4a" },
        ember:    { a: "#fb8c3c", b: "#ef4444", light: "#fdba74", light2: "#fca5a5", mid: "#f97350", deep: "#6b2a10", deep2: "#701c1c" },
        rose:     { a: "#f472b6", b: "#a855f7", light: "#f9a8d4", light2: "#d8b4fe", mid: "#e879c9", deep: "#6d1a47", deep2: "#4c1d7a" },
        gold:     { a: "#f5b942", b: "#f2853a", light: "#fde68a", light2: "#fdc58a", mid: "#f6a33e", deep: "#5e3f0f", deep2: "#6b3510" },
        graphite: { a: "#9aa8bf", b: "#6b7a93", light: "#e2e8f0", light2: "#cbd5e1", mid: "#b4c0d3", deep: "#334155", deep2: "#1e293b" },
        christmas: { a: "#e5484d", b: "#2f9e6a", light: "#ffb4b7", light2: "#8fe3b8", mid: "#f2c75c", deep: "#5c1418", deep2: "#0f3d26" },
        newyear:   { a: "#f6c453", b: "#a78bfa", light: "#fde68a", light2: "#ddd6fe", mid: "#fbbf24", deep: "#5e4410", deep2: "#3b2a7a" }
    })
    readonly property string accentName: (Host.env("VERTEX_ACCENT") in accents) ? Host.env("VERTEX_ACCENT") : "vertex"
    readonly property var pal: accents[accentName]
    readonly property color accent: pal.a
    readonly property color accent2: pal.b
    readonly property color accentLight: pal.light
    readonly property color accentLight2: pal.light2
    readonly property color accentMid: pal.mid
    readonly property color accentDeep: pal.deep
    readonly property color accentDeep2: pal.deep2
    function lit(a) { return Qt.rgba(accentLight.r, accentLight.g, accentLight.b, a); }
    readonly property color edgeLit: lit(0.55)

    // Browser surfaces: the tab strip sits on ink, the toolbar and active tab share one navy.
    readonly property color frame: "#080b18"
    readonly property color bar: "#10152a"
    readonly property color barPrivate: "#1a1233"
    readonly property color page: "#0a0d17"

    readonly property string font: "Inter"
    readonly property string mono: "JetBrains Mono"

    property bool roundCorners: Host.env("VERTEX_ROUND_CORNERS") === "1"
    readonly property int cut: roundCorners ? 0 : 22
    readonly property int cutSmall: roundCorners ? 0 : 10
    readonly property int radius: 18
    readonly property int smallRadius: 12

    property bool reduceMotion: Host.env("FACET_REDUCE_MOTION") === "1"
    readonly property int anim: reduceMotion ? 0 : 160
    readonly property int motionFast: reduceMotion ? 0 : 120
    readonly property int motionNormal: reduceMotion ? 0 : 220
    readonly property int motionSlow: reduceMotion ? 0 : 460

    readonly property string iconDir: Host.env("VERTEX_ICON_DIR") || "/usr/share/facet/icons"
    readonly property string wallpaper: Host.env("VERTEX_RIDGELINE") || "/usr/share/wallpapers/VertexRidgeline/contents/images/3440x1440.jpg"
    function icon(name) { return "file://" + iconDir + "/" + name + ".svg"; }
}
