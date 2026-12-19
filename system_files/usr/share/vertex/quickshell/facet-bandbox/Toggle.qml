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
    radius: 10
    color: checked ? Qt.rgba(0.36, 0.55, 1, 0.20) : (m.containsMouse ? Qt.rgba(1, 1, 1, 0.10) : Theme.field)
    border.width: 1
    border.color: checked ? Qt.rgba(0.36, 0.55, 1, 0.5) : Theme.edge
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
