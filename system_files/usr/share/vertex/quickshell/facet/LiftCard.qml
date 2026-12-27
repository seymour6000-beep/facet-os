import QtQuick
import QtQuick.Shapes

// Alloy: a flat panel that slides up out of the taskbar: start menu, control deck,
// calendar, weather…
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

        // Alloy: a flat plate that slides up out of the taskbar, with a soft shadow
        Repeater {
            model: 5
            Rectangle {
                required property int index
                readonly property int d: 3 + index * 4
                x: -d
                y: lift.y0 - d
                width: lift.w + d * 2
                height: lift.h - lift.y0 + d
                radius: d
                color: Qt.rgba(0.08, 0.12, 0.15, 0.035)
            }
        }
        Rectangle {
            y: lift.y0
            width: lift.w
            height: lift.h - lift.y0
            color: card.strong ? Theme.panelStrong : Theme.panel
            Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, Theme.light ? 0.9 : 0.12) }
        }
    }

    Item { id: holder; anchors.fill: parent }
}
