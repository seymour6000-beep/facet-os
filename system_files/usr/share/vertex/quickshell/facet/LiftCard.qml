import QtQuick
import QtQuick.Shapes

// 5.0 "Halo": a panel that is lifted out of the taskbar's line of light. The line
// runs along the taskbar, climbs up one side of the panel, over the top and down
// the other side, and carries on: start menu, control deck, calendar, weather…
// With another taskbar style or corner style it is the plain Glass panel, `gap`
// above the taskbar, as before 5.0.
//   Put its bottom at `barTop` (LiftCard knows the gap), inside a window as wide as
//   the screen, so the line's colours match up.
Item {
    id: card
    property bool strong: true
    property bool revealed: true
    property int revealOrigin: Item.Bottom
    property real radius: Theme.radius
    property int standoff: Theme.gap            // the gap above the taskbar when it isn't lifted
    property bool liftable: true                // false: always a separate panel (a menu at the pointer)
    readonly property bool lifted: Theme.lifts && liftable
    readonly property int gap: lifted ? 0 : standoff
    default property alias content: holder.data

    // the shape: `foot` is where the line starts to climb, `topCut` the cut top corners
    readonly property real foot: Math.min(20, width / 8)
    readonly property real topCut: Math.min(20, height / 4)
    readonly property real screenW: parent ? parent.width : 3440
    // the panel rises out of the line, then what's in it fades in
    property real rise: 1
    readonly property real peak: Math.round((height - foot - 2) * (1 - rise))
    function lineT(px) { return Math.max(0, Math.min(1, (card.x + px) / Math.max(1, screenW))); }

    onRevealedChanged: if (revealed) { if (lifted) riseAnim.restart(); else fadeAnim.restart(); }
    NumberAnimation { id: fadeAnim; target: holder; property: "opacity"; from: Theme.reduceMotion ? 1 : 0; to: 1; duration: Theme.motionFast; easing.type: Easing.OutCubic }
    ParallelAnimation {
        id: riseAnim
        NumberAnimation { target: card; property: "rise"; from: Theme.reduceMotion ? 1 : 0.15; to: 1; duration: Theme.reduceMotion ? 0 : 280; easing.type: Easing.OutQuint }
        SequentialAnimation {
            PropertyAction { target: holder; property: "opacity"; value: Theme.reduceMotion ? 1 : 0 }
            PauseAnimation { duration: Theme.reduceMotion ? 0 : 70 }
            NumberAnimation { target: holder; property: "opacity"; to: 1; duration: Theme.motionNormal; easing.type: Easing.OutCubic }
        }
    }

    Glass {
        anchors.fill: parent
        visible: !card.lifted
        strong: card.strong
        revealed: card.revealed
        revealOrigin: card.revealOrigin
        radius: card.radius
    }

    Item {
        id: lift
        visible: card.lifted
        anchors.fill: parent
        readonly property real w: width
        readonly property real h: height
        readonly property real y0: card.peak

        Shape {
            anchors.fill: parent
            antialiasing: true
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: 0
                strokeColor: "transparent"
                fillColor: card.strong ? Theme.panelStrong : Theme.panel
                PathPolyline {
                    path: [Qt.point(-card.foot, lift.h), Qt.point(0, lift.h - card.foot), Qt.point(0, lift.y0 + card.topCut), Qt.point(card.topCut, lift.y0),
                           Qt.point(lift.w - card.topCut, lift.y0), Qt.point(lift.w, lift.y0 + card.topCut), Qt.point(lift.w, lift.h - card.foot), Qt.point(lift.w + card.foot, lift.h), Qt.point(-card.foot, lift.h)]
                }
            }
        }
        // the taskbar's own line stops at the panel's feet: cover the piece between them
        Rectangle {
            x: -card.foot + 1
            y: lift.h
            width: lift.w + card.foot * 2 - 2
            height: 5
            // (the glass under the line, as BarGlass.qml draws it there)
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Theme.glassTop(card.lineT(-card.foot)) }
                GradientStop { position: 0.5; color: Theme.glassTop(card.lineT(card.width / 2)) }
                GradientStop { position: 1; color: Theme.glassTop(card.lineT(card.width + card.foot)) }
            }
        }
        HaloStroke { x1: -card.foot; y1: lift.h + 1; x2: 0; y2: lift.h - card.foot; t: card.lineT(0) }
        HaloStroke { x1: 0; y1: lift.h - card.foot; x2: 0; y2: lift.y0 + card.topCut; t: card.lineT(0) }
        HaloStroke { x1: 0; y1: lift.y0 + card.topCut; x2: card.topCut; y2: lift.y0 + 1; t: card.lineT(0) }
        HaloLine {
            x: card.topCut
            y: lift.y0
            width: lift.w - card.topCut * 2
            t0: card.lineT(card.topCut)
            t1: card.lineT(lift.w - card.topCut)
        }
        HaloStroke { x1: lift.w - card.topCut; y1: lift.y0 + 1; x2: lift.w; y2: lift.y0 + card.topCut; t: card.lineT(lift.w) }
        HaloStroke { x1: lift.w; y1: lift.y0 + card.topCut; x2: lift.w; y2: lift.h - card.foot; t: card.lineT(lift.w) }
        HaloStroke { x1: lift.w; y1: lift.h - card.foot; x2: lift.w + card.foot; y2: lift.h + 1; t: card.lineT(lift.w) }
    }

    Item { id: holder; anchors.fill: parent }
}
