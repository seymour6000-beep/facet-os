import QtQuick
import QtQuick.Shapes

// The Bridge taskbar's metal block, for the little pictures of it (Settings, the tour).
Shape {
    id: mini
    property color crown: Theme.metalTop
    property color foot: Theme.metalBottom
    property real lean: height * 0.5
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        strokeWidth: 0
        strokeColor: "transparent"
        fillGradient: LinearGradient {
            y1: 0
            y2: mini.height
            GradientStop { position: 0; color: mini.crown }
            GradientStop { position: 1; color: mini.foot }
        }
        PathPolyline { path: [Qt.point(mini.lean, 0), Qt.point(mini.width - mini.lean, 0), Qt.point(mini.width, mini.height), Qt.point(0, mini.height), Qt.point(mini.lean, 0)] }
    }
}
