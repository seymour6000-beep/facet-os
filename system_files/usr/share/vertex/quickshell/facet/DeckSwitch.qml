import QtQuick
import QtQuick.Shapes

// Vertex 2 control deck switch (2.0.0): a wide tile with a cut corner, icon,
// label and a status line. Clicking the tile flips it (`clicked`); the "›" on
// the right opens its details (`more`) when `hasMore` is set.
Item {
    id: sw
    property string label: ""
    property string sub: ""
    property var icons: []
    property string facet: ""
    property bool active: false
    property bool hasMore: true
    property bool badge: false
    signal clicked()
    signal more()

    implicitWidth: 190
    implicitHeight: 64

    readonly property int cutSize: Theme.roundCorners ? 0 : Theme.cutSmall
    readonly property color fillColor: tm.pressed ? Theme.pressed
        : sw.active ? (tm.containsMouse ? Qt.rgba(0.36, 0.48, 1, 0.42) : Qt.rgba(0.36, 0.48, 1, 0.30))
        : (tm.containsMouse ? Qt.rgba(1, 1, 1, 0.11) : Theme.field)

    Shape {
        anchors.fill: parent
        antialiasing: true
        visible: sw.cutSize > 0
        ShapePath {
            strokeWidth: 1
            strokeColor: sw.active ? Qt.rgba(0.56, 0.69, 1, 0.55) : Theme.edge
            fillColor: sw.fillColor
            PathPolyline {
                path: [Qt.point(sw.cutSize, 0), Qt.point(sw.width, 0), Qt.point(sw.width, sw.height - sw.cutSize),
                       Qt.point(sw.width - sw.cutSize, sw.height), Qt.point(0, sw.height), Qt.point(0, sw.cutSize),
                       Qt.point(sw.cutSize, 0)]
            }
        }
    }
    Rectangle {
        anchors.fill: parent
        visible: sw.cutSize === 0
        radius: 16
        color: sw.fillColor
        border.width: 1
        border.color: sw.active ? Qt.rgba(0.56, 0.69, 1, 0.55) : Theme.edge
    }

    MouseArea {
        id: tm
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: sw.clicked()
    }

    Row {
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.right: moreBtn.visible ? moreBtn.left : parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            names: sw.icons
            facet: sw.facet
            size: 20
            tint: Theme.text
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 32
            spacing: 2
            Text {
                width: parent.width
                text: sw.label
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 14
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                visible: sw.sub !== ""
                text: sw.sub
                color: sw.active ? Theme.text : Theme.dim
                opacity: sw.active ? 0.8 : 1
                font.family: Theme.font
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }
    }

    Rectangle {
        visible: sw.badge
        width: 8
        height: 8
        radius: 4
        color: Theme.good
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 8
    }

    Rectangle {
        id: moreBtn
        visible: sw.hasMore
        width: 30
        height: parent.height - 16
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        radius: 8
        color: mm.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
        Text {
            anchors.centerIn: parent
            text: "›"
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 20
        }
        MouseArea {
            id: mm
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: sw.more()
        }
    }
}
