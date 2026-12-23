import QtQuick
import QtQuick.Layouts

// 4.0: Settings > Sound: a speaker or microphone you can pick.
Rectangle {
    id: dr
    function label(n) { return n ? (n.description || n.nickname || n.name || "Unknown device") : ""; }
    property var node: null
    property bool current: false
    property string facetIcon: "sound"
    signal picked()
    Layout.fillWidth: true
    implicitHeight: 48
    radius: Theme.cornerR(12, 3)
    color: current ? Theme.acc(0.16) : (dm.containsMouse ? Theme.hover : "transparent")
    border.width: current ? 1 : 0
    border.color: Theme.lit(0.45)
    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 12
        Icon { facet: dr.facetIcon; size: 18; tint: dr.current ? Theme.accentLight : Theme.dim }
        Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: dr.label(dr.node)
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 14
            font.weight: dr.current ? Font.DemiBold : Font.Normal
            elide: Text.ElideRight
        }
        Icon { visible: dr.current; facet: "check"; size: 16; tint: Theme.accentLight }
    }
    MouseArea {
        id: dm
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: dr.current ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: if (!dr.current) dr.picked()
    }
}
