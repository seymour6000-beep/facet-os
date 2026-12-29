import QtQuick
import QtQuick.Shapes

// Alloy: a flat sheet that slides up out of the taskbar: calendar, weather, power,
// clipboard…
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
    property alias inside: holder
    // 2.3: the glass, for the window's BackgroundEffect.blurRegion (once it has risen)
    readonly property alias glassArea: area
    GlassShape {
        id: area
        on: card.lifted && card.visible && card.rise === 1
        left: card.x - (lift.onLeft ? 0 : lift.lean)
        top: card.y
        w: card.width + lift.lean
        h: card.height
        slant: lift.lean
        flatRight: !lift.onLeft
        flatLeft: lift.onLeft
    }

    // the shape: `foot` is where the line starts to climb, `topCut` the cut top corners
    readonly property real foot: 0
    readonly property real topCut: 0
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
            PauseAnimation { duration: Theme.reduceMotion ? 0 : 60 }
            ParallelAnimation {      // what's in it follows along the slant
                NumberAnimation { target: holder; property: "opacity"; to: 1; duration: Theme.motionFast }
                NumberAnimation { target: follow; property: "y"; from: Theme.reduceMotion ? 0 : 50; to: 0; duration: Theme.reduceMotion ? 0 : 240; easing.type: Easing.OutQuint }
            }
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

        // Alloy: a flat sheet that slides up out of the taskbar, its left side leaning
        // like the taskbar's ends
        readonly property real lean: Math.min(96, h * 0.2)
        readonly property bool onLeft: card.x < 160          // at the left end of the screen its right side leans
        Repeater {      // 2.0: a soft shadow
            model: 6
            SlantBox {
                required property int index
                readonly property int d: 3 + index * 5
                x: (lift.onLeft ? 0 : -lift.lean) - d
                y: lift.y0 - d + 8
                width: lift.w + lift.lean + d * 2
                height: lift.h - y
                slant: lift.lean
                round: 14 + d
                feet: true
                loose: true
                flatRight: !lift.onLeft
                flatLeft: lift.onLeft
                color: Qt.rgba(0.04, 0.07, 0.09, 0.03)
            }
        }
        SlantBox {
            x: lift.onLeft ? 0 : -lift.lean
            y: lift.y0
            width: lift.w + lift.lean
            height: lift.h - lift.y0
            slant: lift.lean
            flatRight: !lift.onLeft
            flatLeft: lift.onLeft
            round: 14
            feet: true
            loose: !lift.onLeft || card.x > 4
            brushing: 0                  // (you read on it)
            edge: Theme.glass ? Theme.glint : "transparent"
            color: Theme.thin(Theme.sheetTop, 0.90)
            color2: Theme.thin(Theme.light ? Qt.darker(Theme.sheetTop, 1.05) : Theme.sheetBottom, 0.90)
        }
    }

    Item { id: holder; anchors.fill: parent; transform: Translate { id: follow; x: -y * Theme.leanBy } }
}
