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
    radius: Theme.cornerR(10, 3)
    color: m.pressed ? Theme.pressed : (active ? Theme.acc(0.26) : (m.containsMouse ? Theme.hover : "transparent"))
    border.width: active ? 1 : 0
    border.color: Theme.acc(0.5)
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
        // on the window's own top layer: the toolbar's glass would cut it off
        readonly property Item over: t.Window.window ? t.Window.window.contentItem : null
        parent: over || t
        visible: m.containsMouse && t.tip !== ""
        onVisibleChanged: {
            if (!visible) return;
            var p = t.mapToItem(parent, t.width / 2, t.height + 8);
            x = Math.max(6, Math.min(p.x - width / 2, parent.width - width - 6));
            y = p.y;
        }
        z: 1000
        width: tipText.implicitWidth + 18
        height: 26
        radius: Theme.cornerR(8, 2)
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
