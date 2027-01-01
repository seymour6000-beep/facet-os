import QtQuick
import QtQuick.Shapes

// One tab in the strip at the top: icon (or a spinning facet while loading),
// title and ×. The tab you're on is in your accent colour.
Item {
    id: chip
    property var tab
    property var win
    property bool active: false
    property int tabIndex: 0
    readonly property bool compact: tab && tab.pinned
    readonly property bool internal: !!tab && (tab.lazyUrl !== "" ? tab.lazyUrl.indexOf("vertex:") === 0 : tab.page !== "")
    signal dragMoved(real dx)
    signal dragEnded()

    height: 38
    Behavior on x { enabled: !dragArea.moved; NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }

    // every tab is a small plate; the one you're on is lit along the bottom
    SlantBox {
        id: plate
        width: parent.width - 5
        round: 11
        metal: false
        height: parent.height
        color: chip.active ? (chip.win.isPrivate ? Theme.barPrivate : "#17495a") : (dragArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.07))
    }

    Rectangle { visible: chip.active; x: 14; y: parent.height - 3; width: plate.width - 28; height: 2; radius: 1; color: Theme.accentMid }

    Item {
        id: iconBox
        width: 16; height: 16
        x: chip.compact ? (plate.width - 16) / 2 : 14
        anchors.verticalCenter: parent.verticalCenter
        Favicon {
            anchors.fill: parent
            visible: !chip.tab.loading && !chip.internal
            source: chip.tab.icon
            url: chip.tab.url
            title: chip.tab.title
        }
        Image {
            anchors.fill: parent
            visible: !chip.tab.loading && chip.internal
            source: Qt.resolvedUrl("logo.svg")
            sourceSize: Qt.size(32, 32)
        }
        // loading: a facet chasing round the chevron's angle
        Shape {
            anchors.fill: parent
            visible: chip.tab.loading
            preferredRendererType: Shape.CurveRenderer
            RotationAnimation on rotation { from: 0; to: 360; duration: 900; loops: Animation.Infinite; running: chip.tab.loading }
            ShapePath {
                strokeWidth: 2
                strokeColor: chip.active ? "#ffffff" : Theme.accentLight
                fillColor: "transparent"
                capStyle: ShapePath.FlatCap
                PathAngleArc { centerX: 8; centerY: 8; radiusX: 6.5; radiusY: 6.5; startAngle: 0; sweepAngle: 250 }
            }
        }
    }
    Text {
        visible: !chip.compact
        anchors.left: iconBox.right
        anchors.leftMargin: 10
        anchors.right: audioBtn.visible ? audioBtn.left : closeBtn.left
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        text: chip.tab.title
        textFormat: Text.PlainText
        color: chip.active ? "#ffffff" : Theme.dim
        font.family: Theme.font
        font.pixelSize: 14
        elide: Text.ElideRight
    }
    IconBtn {
        id: audioBtn
        visible: !chip.compact && (chip.tab.audible || chip.tab.muted)
        anchors.right: closeBtn.left
        anchors.verticalCenter: parent.verticalCenter
        width: 24; height: 24
        icon: chip.tab.muted ? "vol-muted" : "vol-2"
        iconSize: 14
        tip: chip.tab.muted ? "Unmute this tab" : "Mute this tab"
        onClicked: if (chip.tab.view) chip.tab.view.audioMuted = !chip.tab.view.audioMuted
    }

    MouseArea {
        id: dragArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        property real pressX: 0
        property bool moved: false
        // where the pointer is in the window: the tab itself moves along with it
        function at(m) { return mapToItem(chip.win.contentItem, m.x, 0).x; }
        onPressed: m => {
            pressX = at(m); moved = false;
            if (m.button === Qt.LeftButton) chip.win.current = chip.tabIndex;
        }
        onPositionChanged: m => {
            if (!(m.buttons & Qt.LeftButton)) return;
            if (Math.abs(at(m) - pressX) > 8) moved = true;
            if (moved) chip.dragMoved(at(m) - pressX);
        }
        onReleased: { var was = moved; moved = false; if (was) chip.dragEnded(); }
        onCanceled: { var was = moved; moved = false; if (was) chip.dragEnded(); }
        onClicked: m => {
            if (m.button === Qt.MiddleButton) chip.win.closeTab(chip.tab);
            else if (m.button === Qt.RightButton) chip.win.tabMenu(chip.tab, chip.mapToItem(chip.win.contentItem, m.x, m.y));
        }
        onDoubleClicked: {}
    }
    IconBtn {
        id: closeBtn
        visible: !chip.compact && (chip.active || dragArea.containsMouse || hovered)
        anchors.right: parent.right
        anchors.rightMargin: 9
        anchors.verticalCenter: parent.verticalCenter
        width: 24; height: 24
        icon: "close"
        iconSize: 12
        onClicked: chip.win.closeTab(chip.tab)
    }
}
