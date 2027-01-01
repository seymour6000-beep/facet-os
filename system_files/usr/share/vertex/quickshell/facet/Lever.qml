import QtQuick

// Alloy: a tall slanted slab you drag up and down (Quick controls). `value` is 0..1.
Item {
    id: lever
    property real value: 0
    property string label: ""
    property string facet: ""
    property bool off: false                // muted: the slab goes grey
    property bool canMute: false
    signal moved(real v)
    signal muteClicked()
    readonly property real k: Theme.leanBy
    readonly property int slabH: height - 62
    readonly property int slabW: 86
    width: slabW + slabH * k
    height: 360

    SlantBox {
        id: slab
        width: parent.width
        height: lever.slabH
        slant: height * lever.k
        round: 10
        color: Theme.over(0.13)
    }
    Item {
        y: lever.slabH - height
        width: parent.width
        height: Math.round(lever.slabH * Math.max(0, Math.min(1, lever.value)))
        visible: height > 1
        SlantBox {
            width: lever.slabW + slant
            height: parent.height
            slant: height * lever.k
            round: 10
            color: lever.off ? Theme.faint : Theme.accent
            color2: lever.off ? Theme.faint : Qt.darker(Theme.accent, 1.35)
        }
    }
    MouseArea {
        anchors.fill: slab
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        function put(y) { lever.moved(Math.max(0, Math.min(1, 1 - y / height))); }
        onPressed: mouse => put(mouse.y)
        onPositionChanged: mouse => { if (pressed) put(mouse.y); }
        onWheel: wheel => lever.moved(Math.max(0, Math.min(1, lever.value + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))))
    }
    Row {
        y: lever.slabH + 14
        spacing: 9
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            facet: lever.facet
            size: 22
            MouseArea { anchors.fill: parent; anchors.margins: -8; enabled: lever.canMute; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: lever.muteClicked() }
        }
        Column {
            Text { width: Math.min(implicitWidth, 120); text: lever.label; textFormat: Text.PlainText; elide: Text.ElideRight; color: Theme.text; font.family: Theme.font; font.pixelSize: 21; font.weight: Font.DemiBold }
            Text { text: lever.off ? "Muted" : Math.round(lever.value * 100) + "%"; color: Theme.dim; font.family: Theme.font; font.pixelSize: 17 }
        }
    }
}
