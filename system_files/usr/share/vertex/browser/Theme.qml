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
    readonly property color accent: "#5b8cff"
    readonly property color accent2: "#8b5cf6"
    readonly property color good: "#34d399"
    readonly property color warn: "#fbbf24"
    readonly property color bad: "#f87171"
    readonly property color ink: "#070a16"
    readonly property color edgeLit: Qt.rgba(0.56, 0.69, 1, 0.55)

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
