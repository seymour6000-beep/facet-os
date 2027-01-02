import QtQuick
import Quickshell

// The shell's own windows (Updates, your reports…): one rounded sheet, with its icon and name at
// the top left and × at the right. App windows get the same from vertexdeco.cpp.
Item {
    id: frame
    property string title: ""
    property string facet: ""
    property bool revealed: true
    property bool closable: true
    property color paper: Theme.glassPage
    readonly property alias glassArea: area        // for the window's BackgroundEffect.blurRegion
    Region { id: area; x: frame.x; y: frame.y; width: frame.width; height: frame.height; topLeftRadius: Theme.cutCorners ? 42 : 16; topRightRadius: Theme.cutCorners ? 2 : 16; bottomLeftRadius: Theme.cutCorners ? 2 : 16; bottomRightRadius: Theme.cutCorners ? 42 : 16 }
    property bool metal: true              // the page is brushed too (lightly: you read on it)
    readonly property int tabH: 54
    readonly property int round: 18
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
        model: 8
        Rectangle {
            required property int index
            readonly property int d: 3 + index * 5
            x: -d; y: 8 - d
            width: frame.width + d * 2; height: frame.height + d * 2
            radius: frame.round + d
            color: "transparent"                 // only around it: the window is glass
            border.width: d
            border.color: Qt.rgba(0, 0.03, 0.05, 0.030)
        }
    }
    Rectangle { visible: !Theme.cutCorners; anchors.fill: parent; radius: frame.round; color: frame.paper; border.width: 1; border.color: Theme.light ? Qt.rgba(1, 1, 1, 0.9) : Theme.lit(0.26) }
    SlantBox { visible: Theme.cutCorners; anchors.fill: parent; anchors.margins: 0.5; round: 24; metal: false; color: frame.paper; edge: Theme.light ? Qt.rgba(1, 1, 1, 0.9) : Theme.lit(0.26) }
    Item {
        width: parent.width
        height: frame.tabH
        Icon { x: 22; anchors.verticalCenter: parent.verticalCenter; facet: frame.facet; size: 21; visible: frame.facet !== "" }
        Text { x: frame.facet !== "" ? 56 : 24; anchors.verticalCenter: parent.verticalCenter; text: frame.title; textFormat: Text.PlainText; color: Theme.text; font.family: Theme.font; font.pixelSize: 18; font.weight: Font.DemiBold }
        Item {
            visible: frame.closable
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 44
            height: 36
            Rectangle { anchors.fill: parent; radius: Theme.soft(10); color: "#c0392b"; visible: closeHit.containsMouse }
            Icon { anchors.centerIn: parent; facet: "close"; size: 14; tint: closeHit.containsMouse ? "#ffffff" : Theme.dim }
            MouseArea { id: closeHit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: frame.closed() }
        }
    }
    Item { id: holder; y: frame.tabH; width: frame.width; height: frame.height - frame.tabH }
}
