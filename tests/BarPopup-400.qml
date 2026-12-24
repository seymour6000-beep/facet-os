import QtQuick
import Quickshell
import Quickshell.Wayland

// 4.0: a small surface that floats just above the taskbar, centred on a point
// (a hover card, the window previews). Before 4.0 the hover cards were drawn
// inside the taskbar's own window, above its top edge, where the compositor
// cut them off, so they never showed. This is its own layer, takes no keyboard
// and never reserves space; it only takes the pointer where it is drawn.
//   want:    show it (it fades and rises in, and fades out when false)
//   centerX: the point on the taskbar (in the taskbar's coordinates) to sit over
//   lift:    the gap between the taskbar and the card
PanelWindow {
    id: pop

    property bool want: false
    property real centerX: 0
    property int lift: 10
    property int barHeight: Theme.barHeight + Theme.gap
    readonly property bool hovered: popHover.hovered
    default property alias content: holder.data

    anchors {
        bottom: true
        left: true
    }
    margins {
        bottom: pop.barHeight + pop.lift - 6
        left: Math.max(6, Math.min((pop.screen ? pop.screen.width : 3440) - implicitWidth - 6,
                                   Math.round(pop.centerX - implicitWidth / 2)))
    }
    implicitWidth: Math.max(1, holder.childrenRect.width)
    implicitHeight: Math.max(1, holder.childrenRect.height + 6)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "vertex-barpopup"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // stays mapped for the fade-out, then goes
    visible: want || fade.running || holder.opacity > 0.01

    Item {
        id: holder
        width: holder.childrenRect.width
        height: holder.childrenRect.height
        opacity: pop.want ? 1 : 0
        y: pop.want || Theme.reduceMotion ? 0 : 6
        Behavior on opacity { NumberAnimation { id: fade; duration: Theme.motionFast; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: Theme.motionFast + 40; easing.type: Easing.OutCubic } }
        HoverHandler { id: popHover }
    }
}
