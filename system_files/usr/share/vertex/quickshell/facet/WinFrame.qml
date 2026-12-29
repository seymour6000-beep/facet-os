import QtQuick
import QtQuick.Shapes
import Quickshell

// Alloy's window: its name on a dark slanted tab at the top left with the close plate
// beside it, no bar across the top, and the bottom right corner cut. Used for the
// shell's own windows (Settings, Updates, the phone…). App windows get the same from
// vertexdeco (KDE apps) and AppFrame.qml (Alloy's apps).
Item {
    id: frame
    property string title: ""
    property string facet: ""
    property bool revealed: true
    property bool closable: true
    property color paper: Theme.glassPage
    readonly property alias glassArea: area        // for the window's BackgroundEffect.blurRegion
    Region { id: area; item: holder; topRightRadius: 12; bottomLeftRadius: 12; bottomRightRadius: 30 }
    property bool metal: true              // the page is brushed too (lightly: you read on it)
    readonly property int tabH: 46
    readonly property int cutCorner: 34
    default property alias content: holder.data
    property alias body: holder
    signal closed()

    onRevealedChanged: if (revealed) { come.restart(); }
    property real drop: 0
    ParallelAnimation {
        id: come
        NumberAnimation { target: frame; property: "opacity"; from: Theme.reduceMotion ? 1 : 0; to: 1; duration: Theme.motionFast }
        NumberAnimation { target: frame; property: "drop"; from: Theme.reduceMotion ? 0 : 26; to: 0; duration: Theme.motionNormal; easing.type: Easing.OutCubic }
    }
    transform: Translate { y: frame.drop }

    Repeater {      // a soft shadow
        model: 9
        Rectangle {
            required property int index
            readonly property int d: 2 + index * 5
            x: -d; y: frame.tabH - d
            width: frame.width + d * 2; height: frame.height - frame.tabH + d * 2
            radius: d
            color: "transparent"                 // only around it: the window is glass
            border.width: d
            border.color: Qt.rgba(0.05, 0.09, 0.12, 0.024)
        }
    }
    SlantBox {
        id: tab
        width: name.x + name.implicitWidth + 28 + slant
        height: frame.tabH
        flatLeft: true
        color: Theme.plateTop
        color2: Theme.plateBottom
        Icon { x: 20; anchors.verticalCenter: parent.verticalCenter; facet: frame.facet; size: 22; ownInk: Theme.plateText; visible: frame.facet !== "" }
        Text { id: name; x: frame.facet !== "" ? 54 : 22; anchors.verticalCenter: parent.verticalCenter; text: frame.title; textFormat: Text.PlainText; color: Theme.plateText; font.family: Theme.font; font.pixelSize: 19; font.weight: Font.DemiBold }
    }
    SlantBox {
        visible: frame.closable
        x: tab.width - slant + 4
        width: 48 + slant
        height: frame.tabH
        color: closeHit.containsMouse ? "#a63a2b" : Theme.bandTab
        Icon { anchors.centerIn: parent; facet: "close"; size: 15; tint: closeHit.containsMouse ? "#ffffff" : Theme.text }
        MouseArea { id: closeHit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: frame.closed() }
    }
    Shape {
        y: frame.tabH
        width: frame.width
        height: frame.height - frame.tabH
        antialiasing: true
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: Theme.glass ? 2 : 0
            strokeColor: Theme.glass ? Theme.glint : "transparent"
            fillColor: frame.paper
            PathSvg {      // 2.0: softened corners, and the cut one
                readonly property real w: frame.width
                readonly property real h: frame.height - frame.tabH
                readonly property real c: frame.cutCorner
                path: "M0 0H" + (w - 12) + "Q" + w + " 0 " + w + " 12V" + (h - c - 6) + "Q" + w + " " + (h - c) + " " + (w - 3) + " " + (h - c + 6) + "L" + (w - c * 0.55 + 4) + " " + (h - 7) + "Q" + (w - c * 0.55) + " " + h + " " + (w - c * 0.55 - 9) + " " + h + "H12Q0 " + h + " 0 " + (h - 12) + "Z"
            }
        }
    }
    Grain { visible: false && frame.metal; y: frame.tabH; width: frame.width; height: frame.height - frame.tabH; corner: frame.cutCorner; strength: Theme.grainOn(frame.paper) * 0.36; sheen: 0 }
    Item { id: holder; y: frame.tabH; width: frame.width; height: frame.height - frame.tabH }
}
