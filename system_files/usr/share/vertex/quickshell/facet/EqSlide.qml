import QtQuick
import QtQuick.Layouts

// 2.1: a slider that starts in the middle (Settings > Equalizer): heard while you drag it.
// Double-click puts it back in the middle.
ColumnLayout {
    id: es
    property string title: ""
    property string reading: ""
    property string low: ""
    property string high: ""
    property real value: 0                   // -1..1, from outside
    property real live: 0                    // where it's shown
    property real snap: 0.04                 // how near the middle counts as the middle
    signal moved(real value)
    spacing: 6
    onValueChanged: if (!held.running && !m.pressed) live = value
    Component.onCompleted: live = value
    Timer { id: held; interval: 700; onTriggered: es.live = Qt.binding(() => es.value) }
    function put(v) { v = Math.max(-1, Math.min(1, v)); live = Math.abs(v) < snap ? 0 : v; held.restart(); moved(live); }

    RowLayout {
        Layout.fillWidth: true
        Text { Layout.fillWidth: true; text: es.title; color: Theme.text; font.family: Theme.font; font.pixelSize: 17; font.weight: Font.DemiBold }
        Text { text: es.reading; color: Theme.dim; font.family: Theme.font; font.pixelSize: 15; font.features: { "tnum": 1 } }
    }
    Item {
        id: rail
        Layout.fillWidth: true
        implicitHeight: 28
        implicitWidth: 160
        readonly property real mid: width / 2
        readonly property real at: mid + es.live * (width / 2 - 12)
        SlantBox { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 18; color: Theme.over(0.14) }
        SlantBox { visible: Math.abs(rail.at - rail.mid) > 6; anchors.verticalCenter: parent.verticalCenter; x: Math.min(rail.at, rail.mid) - 5; width: Math.abs(rail.at - rail.mid) + 10; height: 18; color: Theme.accent }
        SlantBox { anchors.verticalCenter: parent.verticalCenter; x: rail.mid - 6; width: 12; height: 18; color: Theme.over(0.35) }
        SlantBox { anchors.verticalCenter: parent.verticalCenter; x: rail.at - 13; width: 26; height: 28; color: m.pressed || m.containsMouse ? Theme.accentMid : Theme.plateTop }
        MouseArea {
            id: m
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            function put(x) { es.put((x - rail.mid) / (rail.width / 2 - 12)); }
            onPressed: mouse => put(mouse.x)
            onPositionChanged: mouse => { if (pressed) put(mouse.x); }
            onWheel: wheel => es.put(es.live + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))
            onDoubleClicked: es.put(0)
        }
    }
    RowLayout {
        Layout.fillWidth: true
        visible: es.low !== ""
        Text { Layout.fillWidth: true; text: es.low; color: Theme.faint; font.family: Theme.font; font.pixelSize: 14 }
        Text { text: es.high; color: Theme.faint; font.family: Theme.font; font.pixelSize: 14 }
    }
}
