import QtQuick

// One slider in quick controls: a thin line of light with a round handle. Its icon mutes it.
// `more` adds an arrow at the end, for its page. `value` is 0..1.
Item {
    id: qs
    property real value: 0
    property string label: ""
    property string facet: ""
    property bool off: false                // muted: the line goes grey
    property bool canMute: false
    property bool more: false
    signal moved(real v)
    signal muteClicked()
    signal opened()
    height: 54
    readonly property real at: Math.max(0, Math.min(1, value))

    Item {
        id: mute
        width: 44
        height: 44
        anchors.verticalCenter: parent.verticalCenter
        Rectangle { anchors.fill: parent; radius: Theme.soft(10); color: Theme.over(0.10); visible: qs.canMute && muteHit.containsMouse }
        Icon { anchors.centerIn: parent; facet: qs.facet; size: 24 }
        MouseArea { id: muteHit; anchors.fill: parent; enabled: qs.canMute; hoverEnabled: true; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: qs.muteClicked() }
    }
    Text {
        id: name
        x: 54
        width: 120
        anchors.verticalCenter: parent.verticalCenter
        text: qs.label
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: 18
        font.weight: Font.Medium
    }
    Item {
        id: track
        x: 182
        width: parent.width - x - 90
        height: parent.height
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 7; radius: 3.5; color: Theme.over(0.15) }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(7, knob.x + knob.width / 2)
            height: 7
            radius: 3.5
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: qs.off ? Theme.faint : Theme.accent }
                GradientStop { position: 1; color: qs.off ? Theme.faint : Theme.accentMid }
            }
        }
        Rectangle {
            id: knob
            anchors.verticalCenter: parent.verticalCenter
            width: 22
            height: 22
            radius: 11
            x: qs.at * (track.width - width)
            color: Theme.light ? Theme.accent : "#f2fcfe"
            scale: slide.pressed ? 1.2 : slide.containsMouse ? 1.1 : 1
            Behavior on scale { NumberAnimation { duration: Theme.motionFast } }
        }
        MouseArea {
            id: slide
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            function put(x) { qs.moved(Math.max(0, Math.min(1, (x - knob.width / 2) / (width - knob.width)))); }
            onPressed: mouse => put(mouse.x)
            onPositionChanged: mouse => { if (pressed) put(mouse.x); }
            onWheel: wheel => qs.moved(Math.max(0, Math.min(1, qs.value + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))))
        }
    }
    Text {
        anchors.right: parent.right
        anchors.rightMargin: 36
        anchors.verticalCenter: parent.verticalCenter
        text: qs.off ? "Muted" : Math.round(qs.at * 100) + "%"
        color: Theme.dim
        font.family: Theme.font
        font.pixelSize: 17
        font.features: { "tnum": 1 }
    }
    Item {
        visible: qs.more
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 30
        height: 44
        Rectangle { anchors.fill: parent; radius: Theme.soft(8); color: Theme.over(0.10); visible: moreHit.containsMouse }
        Icon { anchors.centerIn: parent; facet: "chevron-right"; size: 15; tint: Theme.dim }
        MouseArea { id: moreHit; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: qs.opened() }
    }
}
