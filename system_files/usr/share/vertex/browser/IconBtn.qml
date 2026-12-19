import QtQuick
import QtQuick.Window

// Square toolbar button with a cut-corner hover plate and an optional tooltip.
Item {
    id: b
    property string icon: ""
    property string tip: ""
    property bool active: false
    property bool on: true
    property int iconSize: 18
    property color hoverFill: Theme.hover
    property alias hovered: ma.containsMouse
    default property alias content: holder.data
    signal clicked()
    signal rightClicked()
    signal middleClicked()

    implicitWidth: 36
    implicitHeight: 36

    CutRect {
        anchors.fill: parent
        cut: 8
        fill: !b.on ? "transparent" : ma.pressed ? Theme.pressed : (ma.containsMouse || b.active ? b.hoverFill : "transparent")
    }
    VIcon {
        anchors.centerIn: parent
        name: b.icon
        size: b.iconSize
        visible: b.icon !== ""
        opacity: !b.on ? 0.28 : (ma.containsMouse || b.active ? 1 : 0.85)
        scale: ma.pressed ? 0.92 : 1
        Behavior on scale { NumberAnimation { duration: 90 } }
    }
    Item { id: holder; anchors.fill: parent }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: b.on ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: m => {
            if (!b.on) return;
            if (m.button === Qt.RightButton) b.rightClicked();
            else if (m.button === Qt.MiddleButton) b.middleClicked();
            else b.clicked();
        }
        onContainsMouseChanged: {
            var w = b.Window.window;
            if (!w || !w.showTip || b.tip === "") return;
            if (containsMouse) w.showTip(b, b.tip); else w.hideTip(b);
        }
        onPressed: { var w = b.Window.window; if (w && w.hideTip) w.hideTip(b); }
    }
}
