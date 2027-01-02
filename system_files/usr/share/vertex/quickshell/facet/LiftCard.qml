import QtQuick

// A panel the taskbar's line of light goes around (LinePanel.qml): calendar, weather, power,
// clipboard, menus… `liftable: false` makes it a plain Glass panel by itself.
//   Put its bottom at `barTop` (LiftCard knows the gap), inside a window as big as the screen:
//   it draws the whole line, and the taskbar lets go of its own (Taskbar.qml, `away`).
Item {
    id: card
    property bool strong: true
    property bool revealed: true
    property int revealOrigin: Item.Bottom
    property real radius: Theme.radius
    property int standoff: Theme.gap            // the gap above the taskbar when it isn't lifted
    property bool liftable: true                // false: always a separate panel (a menu at the pointer)
    readonly property bool lifted: liftable
    readonly property int gap: lifted ? 0 : standoff
    default property alias content: holder.data
    property alias inside: holder
    // 2.3: the glass, for the window's BackgroundEffect.blurRegion (once it has risen)
    readonly property alias glassArea: area
    GlassShape {
        id: area
        on: card.lifted && card.visible && card.rise === 1
        left: card.x + 6
        top: card.y + 6
        w: card.width - 12
        h: card.height - 6
        slant: 0
        cut: Theme.cutCorners ? 24 : 0
    }

    readonly property real screenW: parent ? parent.width : 3440
    // the panel rises out of the line, then what's in it fades in
    property real rise: 1

    onRevealedChanged: if (revealed) { if (lifted) riseAnim.restart(); else fadeAnim.restart(); }
    NumberAnimation { id: fadeAnim; target: holder; property: "opacity"; from: Theme.reduceMotion ? 1 : 0; to: 1; duration: Theme.motionFast; easing.type: Easing.OutCubic }
    ParallelAnimation {
        id: riseAnim
        NumberAnimation { target: card; property: "rise"; from: Theme.reduceMotion ? 1 : 0.1; to: 1; duration: Theme.reduceMotion ? 0 : 280; easing.type: Easing.OutQuint }
        SequentialAnimation {
            PropertyAction { target: holder; property: "opacity"; value: Theme.reduceMotion ? 1 : 0 }
            PauseAnimation { duration: Theme.reduceMotion ? 0 : 60 }
            ParallelAnimation {      // what's in it follows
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

    LinePanel {
        visible: card.lifted
        x: -card.x
        y: card.height
        width: card.screenW
        x0: card.x
        x1: card.x + card.width
        tall: card.height
        corner: 26
        up: card.rise
        fill: Theme.thin(Theme.sheetTop, 0.90)
        fill2: Theme.thin(Theme.light ? Qt.darker(Theme.sheetTop, 1.05) : Theme.sheetBottom, 0.92)
    }

    Item { id: holder; anchors.fill: parent; transform: Translate { id: follow; x: -y * Theme.leanBy } }
}
