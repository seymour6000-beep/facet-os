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
        : sw.active ? (tm.containsMouse ? Theme.acc(0.42) : Theme.acc(0.30))
        : (tm.containsMouse ? Qt.rgba(1, 1, 1, 0.11) : Theme.field)

    Shape {
        anchors.fill: parent
        antialiasing: true
        visible: sw.cutSize > 0
        ShapePath {
            strokeWidth: 1
            strokeColor: sw.active ? Theme.lit(0.55) : Theme.edge
            fillColor: sw.fillColor
            PathPolyline {
                path: Theme.cutOutline(Theme.cornerStyle, sw.cutSize, sw.width, sw.height)
            }
        }
    }
    Rectangle {
        anchors.fill: parent
        visible: sw.cutSize === 0
        radius: Theme.cornerR(16, 2)
        color: sw.fillColor
        border.width: 1
        border.color: sw.active ? Theme.lit(0.55) : Theme.edge
    }

    // 4.0: on: your accent flows across the tile, with a lit line along the bottom
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: Theme.roundCorners ? Theme.cornerR(16, 2) + 2 : 12
        anchors.rightMargin: Theme.roundCorners ? Theme.cornerR(16, 2) + 2 : 12
        height: 2
        opacity: sw.active ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.motionNormal } }
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Theme.lit(0.95) }
            GradientStop { position: 1; color: Theme.lit2(0.35) }
        }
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
        anchors.leftMargin: 13
        anchors.right: moreBtn.visible ? moreBtn.left : parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 34
            height: 34
            radius: Theme.cornerR(10, 4)
            color: sw.active ? Theme.accent : Qt.rgba(1, 1, 1, 0.06)
            Behavior on color { ColorAnimation { duration: Theme.motionNormal } }
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                opacity: sw.active ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.motionNormal } }
                gradient: Gradient {
                    GradientStop { position: 0; color: Theme.accent }
                    GradientStop { position: 1; color: Theme.accent2 }
                }
            }
            Icon {
                anchors.centerIn: parent
                names: sw.icons
                facet: sw.facet
                size: 19
                tint: sw.active ? "#ffffff" : Theme.text
            }
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 46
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
        radius: Theme.cornerR(8, 3)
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
