import QtQuick
import QtQuick.Shapes

// What's behind the taskbar when it isn't the line of light (BarBridge.qml): Vertex's other
// taskbars (Settings > Taskbar > Style). Edge to edge: crystal, clear, solid, tinted, glow.
// In pieces that float: floating (one), islands and dock (`plates`, [{ x, w }]).
// With `mini` it's the small picture of itself in Settings.
Item {
    id: back
    property string look: "crystal"
    property var plates: []
    property bool away: false            // a panel has the line of light
    property bool mini: false
    readonly property bool pieces: Theme.barFloats(look)
    readonly property int gap: mini ? 2 : 4

    Rectangle {
        visible: !back.pieces
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: back.look === "clear" ? Theme.thin(Theme.glassDeep, 0.30) : back.look === "solid" ? Theme.solidOf(Theme.deepTop) : back.look === "tinted" ? Theme.thin(Theme.mixed(Theme.solidOf(Theme.deepTop), Theme.accent, 0.42, 1), 0.88)
                : back.look === "glow" ? Theme.mixed(Theme.solidOf(Theme.deepBottom), Theme.accentMid, 0.46, 1) : Theme.glassDeep }
            GradientStop { position: back.look === "glow" ? 0.72 : 1; color: back.look === "clear" ? Theme.thin(Theme.glassDeep2, 0.42) : back.look === "solid" || back.look === "glow" ? Theme.solidOf(Theme.deepBottom) : back.look === "tinted" ? Theme.thin(Theme.mixed(Theme.solidOf(Theme.deepBottom), Theme.accent, 0.24, 1), 0.90) : Theme.glassDeep2 }
        }
        Shape {      // the crystal: big facets that catch the light
            id: facets
            visible: back.look === "crystal" || back.look === "tinted"
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            component Facet: ShapePath { strokeWidth: -1; strokeColor: "transparent" }
            function tri(a, b, c, d) { var w = facets.width, h = facets.height; return "M" + w * a + " 0L" + w * b + " 0L" + (w * c) + " " + h + "L" + (w * d) + " " + h + "Z"; }
            Facet { fillColor: Theme.glows(0.050); PathSvg { path: facets.tri(0, 0.17, 0.13, 0) } }
            Facet { fillColor: Theme.glows(0.025); PathSvg { path: facets.tri(0.17, 0.40, 0.43, 0.13) } }
            Facet { fillColor: Theme.glows(0.060); PathSvg { path: facets.tri(0.40, 0.40, 0.59, 0.43) } }
            Facet { fillColor: Theme.glows(0.020); PathSvg { path: facets.tri(0.62, 0.84, 0.88, 0.59) } }
            Facet { fillColor: Theme.glows(0.055); PathSvg { path: facets.tri(0.84, 1, 1, 0.88) } }
        }
        Rectangle {      // the edge along the top: bright at the ends, or all the way across
            readonly property bool strong: back.look === "solid" || back.look === "glow"
            width: parent.width
            height: back.mini ? 1 : strong ? 2.5 : 1.5
            opacity: back.away ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Theme.lineAt(0.8, 1, 0) }
                GradientStop { position: 0.3; color: Theme.lineAt(0.8, back.look === "solid" || back.look === "glow" ? 1 : 0.28, 0.3) }
                GradientStop { position: 0.7; color: Theme.lineAt(0.8, back.look === "solid" || back.look === "glow" ? 1 : 0.28, 0.7) }
                GradientStop { position: 1; color: Theme.lineAt(0.8, 1, 1) }
            }
        }
    }
    Repeater {
        model: back.pieces ? back.plates.length : 0
        delegate: Item {
            id: piece
            required property int index
            readonly property var at: back.plates[index] || { x: 0, w: 0 }
            x: at.x
            width: at.w
            y: back.gap
            height: back.height - back.gap * 2
            SlantBox { anchors.fill: parent; round: back.mini ? 4 : 18; metal: false; color: Theme.glassDeep; color2: Theme.glassDeep2; edge: Theme.glows(0.34) }
            Rectangle {      // the light along its top
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.max(0, parent.width - (back.mini ? 8 : 44))
                height: back.mini ? 1 : 1.5
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Theme.lineAt(0.8, 0, 0) }
                    GradientStop { position: 0.5; color: Theme.lineAt(1, 1, 0.5) }
                    GradientStop { position: 1; color: Theme.lineAt(0.8, 0, 1) }
                }
            }
        }
    }
}
