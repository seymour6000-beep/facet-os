import QtQuick
import QtQuick.Shapes

// Sunholm's taskbar: dark glass under one line of light (LightLine.qml) that curves up over
// the clock (BridgeBlock.qml stands in the curve). When Start opens, it takes the line with it.
Item {
    id: glass
    property real x0: 0                  // the curve over the clock, from here
    property real x1: 0                  // to here
    property real rise: 0
    property bool away: false            // Start has the line
    property alias slope: light.slope
    property alias strength: light.strength

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillGradient: LinearGradient {
                y1: -glass.rise
                y2: glass.height
                GradientStop { position: 0; color: Theme.glassDeep }
                GradientStop { position: 1; color: Theme.glassDeep2 }
            }
            PathSvg { path: "M0 0" + light.over(0, false) + "L" + glass.width + " " + glass.height + "L0 " + glass.height + "Z" }
        }
    }
    LightLine {
        id: light
        width: parent.width
        x0: glass.x0
        x1: glass.x1
        rise: glass.rise
        opacity: glass.away ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
    }
}
