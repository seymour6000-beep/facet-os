import QtQuick
import QtQuick.Layouts

// One tappable line in the control deck: icon, label, value and a "›".
Rectangle {
    id: row
    property var icons: []
    property string facet: ""
    property color iconTint: Theme.text
    property string label: ""
    property string value: ""
    property color valueColor: Theme.dim
    signal clicked()

    implicitHeight: 48
    radius: Theme.cornerR(14, 4)
    color: m.pressed ? Theme.pressed : (m.containsMouse ? Qt.rgba(1, 1, 1, 0.1) : Theme.field)
    Behavior on color { ColorAnimation { duration: Theme.anim } }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 12
        Icon {
            names: row.icons
            facet: row.facet
            size: 20
            tint: row.iconTint
        }
        Text {
            text: row.label
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 14
            font.weight: Font.DemiBold
        }
        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            text: row.value
            color: row.valueColor
            font.family: Theme.font
            font.pixelSize: 13
            elide: Text.ElideRight
        }
        Text {
            text: "›"
            transform: Translate { x: m.containsMouse ? 3 : 0; Behavior on x { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } } }
            color: m.containsMouse ? Theme.accentLight : Theme.dim
            font.family: Theme.font
            font.pixelSize: 20
        }
    }

    MouseArea {
        id: m
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.clicked()
    }
}
