pragma Singleton

import QtQuick
import Quickshell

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
    readonly property color accent: "#5b8cff"
    readonly property color accent2: "#8b5cf6"
    readonly property color good: "#34d399"
    readonly property color warn: "#fbbf24"
    readonly property color bad: "#f87171"

    readonly property string font: "Inter"
    readonly property string mono: "JetBrains Mono"

    readonly property int radius: 18
    readonly property int smallRadius: 12
    readonly property int gap: 10
    readonly property int railWidth: 60
    readonly property int barHeight: 52
    readonly property int anim: 160
}
