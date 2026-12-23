import QtQuick

// A labelled on/off switch for BandBox's toolbar (Count-in, Click, Intro, Ending, Loop).
Rectangle {
    id: t
    property string text: ""
    property bool checked: false
    property string tip: ""
    signal toggled(bool checked)

    implicitWidth: row.implicitWidth + 20
    implicitHeight: 34
    radius: Theme.cornerR(10, 3)
    color: checked ? Theme.acc(0.20) : (m.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Theme.field)
    border.width: 1
    border.color: checked ? Theme.acc(0.5) : Theme.edge
    Behavior on color { ColorAnimation { duration: Theme.anim } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 8
            height: 8
            radius: 4
            color: t.checked ? Theme.accent : Theme.faint
        }
        Text {
            text: t.text
            color: t.checked ? Theme.text : Theme.dim
            font.family: Theme.font
            font.pixelSize: 13
            font.weight: Font.Medium
        }
    }
    MouseArea {
        id: m
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: t.toggled(!t.checked)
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
