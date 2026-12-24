import QtQuick

// 5.0 "Halo": the line of light. A thin bright line, blue on the left turning
// violet on the right (your accent's two colours), with a soft glow around it.
//   t0, t1: which part of the screen's line this piece is (0 = left edge, 1 = right)
//   glow:   the soft light around it (off for small things)
//   fade:   dies away towards the right end (windows), instead of running on
// It is plain rectangles with gradients: nothing to blur, so it costs next to nothing.
Item {
    id: line
    property real t0: 0
    property real t1: 1
    property bool glow: true
    property bool fade: false
    property real strength: 1
    implicitHeight: 2
    height: 2

    Repeater {
        // [how thick, how strong]
        model: line.glow ? [[15, 0.05], [9, 0.09], [5, 0.20], [2, 1.0]] : [[2, 1.0]]
        delegate: Rectangle {
            required property var modelData
            width: line.width
            height: modelData[0]
            y: (line.height - height) / 2
            function at(k) { return Theme.haloAt(line.t0 + (line.t1 - line.t0) * k, modelData[1] * line.strength * (line.fade ? 1 - k * k * 0.92 : 1)); }
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: at(0.0) }
                GradientStop { position: 0.35; color: at(0.35) }
                GradientStop { position: 0.7; color: at(0.7) }
                GradientStop { position: 1.0; color: at(1.0) }
            }
        }
    }
}
