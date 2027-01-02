import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell

// 3.5: move and zoom a photo until it fits. What's in the bright part is what the sign-in
// screen shows; the whole square is saved (900 x 900), so the other places can use it too.
Rectangle {
    id: cutter
    property string source: ""
    property bool busy: false
    property real zoom: 1
    property real midX: 0.5              // which part of the photo is in the middle
    property real midY: 0.5
    signal cancelled()
    signal failed(string words)
    signal cut(string path)
    function open(src) { source = ""; zoom = 1; midX = 0.5; midY = 0.5; source = src; }
    function zoomTo(z) { zoom = Math.max(1, Math.min(5, z)); hold(); }
    // never past the photo's own edges
    function hold() {
        var mx = shot.width / 2 / photo.width, my = shot.height / 2 / photo.height;
        midX = Math.max(mx, Math.min(1 - mx, midX));
        midY = Math.max(my, Math.min(1 - my, midY));
    }
    function save() {
        if (busy || photo.status !== Image.Ready) return;
        var path = (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/facet/face-new.jpg";
        var went = shot.grabToImage(r => { if (r.saveToFile(path)) cutter.cut(path); else cutter.failed("Couldn't save that picture."); }, Qt.size(900, 900));
        if (!went) failed("Couldn't save that picture.");
    }

    visible: source !== ""
    implicitHeight: 404
    radius: Theme.soft(10)
    color: Theme.card
    border.width: 1
    border.color: Theme.edge

    Item {
        id: frame
        x: 16
        y: 16
        width: 372
        height: 372
        Item {
            id: shot
            anchors.fill: parent
            clip: true
            Rectangle { anchors.fill: parent; color: "#cfd6da" }        // behind a see-through picture
            Image {
                id: photo
                readonly property real shape: implicitWidth > 0 && implicitHeight > 0 ? implicitWidth / implicitHeight : 1
                width: shot.width * Math.max(1, shape) * cutter.zoom
                height: shot.height * Math.max(1, 1 / shape) * cutter.zoom
                x: shot.width / 2 - cutter.midX * width
                y: shot.height / 2 - cutter.midY * height
                source: cutter.source
                sourceSize.width: 2400
                autoTransform: true          // a phone's photo that was taken sideways
                asynchronous: true
                cache: false
                mipmap: true
                smooth: true
                onStatusChanged: {
                    if (status === Image.Error) cutter.failed("Couldn't open that picture. Try another one.");
                    else if (status === Image.Ready) { if (shape < 1) cutter.midY = 0.42; cutter.hold(); }      // faces are in the upper half
                }
            }
        }
        // what's outside the circle isn't shown
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                fillColor: Qt.rgba(0.01, 0.05, 0.075, 0.66)
                fillRule: ShapePath.OddEvenFill
                startX: 0; startY: 0
                PathLine { x: frame.width; y: 0 }
                PathLine { x: frame.width; y: frame.height }
                PathLine { x: 0; y: frame.height }
                PathLine { x: 0; y: 0 }
                PathMove { x: 0; y: frame.height / 2 }
                PathArc { x: frame.width; y: frame.height / 2; radiusX: frame.width / 2; radiusY: frame.height / 2 }
                PathArc { x: 0; y: frame.height / 2; radiusX: frame.width / 2; radiusY: frame.height / 2 }
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            property real lastX: 0
            property real lastY: 0
            preventStealing: true
            onPressed: mouse => { lastX = mouse.x; lastY = mouse.y; }
            onPositionChanged: mouse => {
                cutter.midX -= (mouse.x - lastX) / photo.width;
                cutter.midY -= (mouse.y - lastY) / photo.height;
                lastX = mouse.x;
                lastY = mouse.y;
                cutter.hold();
            }
            onWheel: wheel => cutter.zoomTo(cutter.zoom * (wheel.angleDelta.y > 0 ? 1.12 : 1 / 1.12))
        }
    }
    ColumnLayout {
        anchors.left: frame.right
        anchors.leftMargin: 22
        anchors.right: parent.right
        anchors.rightMargin: 18
        anchors.verticalCenter: frame.verticalCenter
        spacing: 12
        Text { Layout.fillWidth: true; text: "Make it fit"; color: Theme.text; font.family: Theme.font; font.pixelSize: 22; font.weight: Font.DemiBold }
        Text { Layout.fillWidth: true; text: "Drag the photo to move it. Scroll or use the slider to zoom."; wrapMode: Text.WordWrap; color: Theme.dim; font.family: Theme.font; font.pixelSize: 15 }
        FSlider { Layout.fillWidth: true; Layout.topMargin: 6; value: (cutter.zoom - 1) / 4; onMoved: v => cutter.zoomTo(1 + v * 4) }
        Flow {
            Layout.fillWidth: true
            Layout.topMargin: 10
            spacing: 8
            FButton { text: cutter.busy ? "Saving…" : "Use this"; primary: true; onClicked: cutter.save() }
            FButton { text: "Cancel"; onClicked: cutter.cancelled() }
        }
    }
}
