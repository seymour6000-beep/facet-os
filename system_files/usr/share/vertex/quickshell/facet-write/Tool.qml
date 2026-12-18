import QtQuick

// A toolbar button for Vertex Write: an icon, or a letter (B, I, U, S), with a
// small label that appears when you hover.
Rectangle {
    id: t
    property string facet: ""
    property string letter: ""
    property bool bold: false
    property bool italic: false
    property bool underline: false
    property bool strike: false
    property bool active: false
    property string tip: ""
    signal clicked()

    implicitWidth: 36
    implicitHeight: 36
    radius: 10
    color: m.pressed ? Theme.pressed : (active ? Qt.rgba(0.36, 0.55, 1, 0.26) : (m.containsMouse ? Theme.hover : "transparent"))
    border.width: active ? 1 : 0
    border.color: Qt.rgba(0.36, 0.55, 1, 0.5)
    Behavior on color { ColorAnimation { duration: Theme.anim } }

    Icon {
        anchors.centerIn: parent
        visible: t.facet !== ""
        facet: t.facet
        size: 18
        tint: Theme.text
    }
    Text {
        anchors.centerIn: parent
        visible: t.letter !== ""
        text: t.letter
        color: Theme.text
        font.family: "Noto Serif"
        font.pixelSize: 17
        font.bold: t.bold
        font.italic: t.italic
        font.underline: t.underline
        font.strikeout: t.strike
    }
    MouseArea {
        id: m
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: t.clicked()
    }
    Rectangle {
        visible: m.containsMouse && t.tip !== ""
        y: t.height + 8
        x: (t.width - width) / 2
        z: 10
        width: tipText.implicitWidth + 18
        height: 26
        radius: 8
        color: Theme.panelStrong
        border.width: 1
        border.color: Theme.edge
        Text {
            id: tipText
            anchors.centerIn: parent
            text: t.tip
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 11
        }
    }
}
