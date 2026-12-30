import QtQuick

// A softly rounded box. `cut` is how round it is at most; `lit` gives it an edge in your
// accent. (It keeps its old names so nothing that uses it has to change.)
Rectangle {
    id: r
    property color fill: "transparent"
    property color stroke: "transparent"
    property real strokeWidth: 1
    property real cut: 10
    property bool cutBottomRight: true     // off: the bottom corners stay square (tabs, the window)
    property bool lit: false
    property real litAlpha: 0.6

    color: fill
    radius: Math.min(8, cut, height / 3)
    bottomLeftRadius: cutBottomRight ? radius : 0
    bottomRightRadius: cutBottomRight ? radius : 0
    border.width: lit ? Math.max(1, strokeWidth) : stroke.a > 0 ? strokeWidth : 0
    border.color: lit ? Theme.lit(litAlpha) : stroke
}
