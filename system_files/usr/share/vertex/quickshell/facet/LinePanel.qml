import QtQuick
import QtQuick.Shapes

// A panel the taskbar's line of light goes around (quick controls, Settings): up one side, over
// the top and down the other. `y` 0 is the line; the panel stands `tall` above it, from `x0` to
// `x1`. enter() lifts it out of the line (`up` 0 to 1).
Item {
    id: panel
    property real x0: 0
    property real x1: 0
    property real tall: 0
    property real corner: 30
    property color fill: Theme.glassSheet
    property color fill2: Theme.glassSheet2
    property real up: 1
    readonly property real rise: tall * up
    NumberAnimation { id: come; target: panel; property: "up"; from: Theme.reduceMotion ? 1 : 0; to: 1; duration: Theme.reduceMotion ? 0 : 300; easing.type: Easing.OutQuint }
    function enter() { come.restart(); }

    Repeater {      // a soft shadow around it
        model: 5
        Rectangle {
            required property int index
            readonly property real o: (index + 1) * 7
            x: panel.x0 - o
            y: -panel.rise - o
            width: panel.x1 - panel.x0 + 2 * o
            height: panel.rise + o
            radius: (panel.corner + o) * (Theme.cutCorners ? 1.5 : 1)
            color: "transparent"
            border.width: 7
            border.color: Qt.rgba(0, 0.02, 0.04, (0.13 - index * 0.024) * (Theme.light ? 0.4 : 1))
        }
    }
    Shape {
        width: parent.width
        height: 1
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillGradient: LinearGradient {
                y1: -panel.rise
                y2: 0
                GradientStop { position: 0; color: panel.fill }
                GradientStop { position: 1; color: panel.fill2 }
            }
            PathSvg { path: light.loop ? light.ring(0, false) : "M0 0" + light.over(0, false) + "Z" }
        }
    }
    LightLine { id: light; width: parent.width; x0: panel.x0; x1: panel.x1; rise: panel.rise; corner: panel.corner; loop: !Theme.barJoined }
    MouseArea { x: panel.x0; y: -panel.rise; width: panel.x1 - panel.x0; height: panel.rise; acceptedButtons: Qt.AllButtons }      // clicks on it don't close it
}
