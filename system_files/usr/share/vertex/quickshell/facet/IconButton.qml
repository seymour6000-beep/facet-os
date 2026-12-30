import QtQuick

// Round-cornered button holding an icon (or any content), with hover/press states.
Rectangle {
    id: btn

    property string icon: ""
    property var icons: []
    property string facet: ""
    property int iconSize: 20
    property color tint: "transparent"
    property color ownInk: "transparent"
    property color hoverColor: Theme.hover
    property color pressedColor: Theme.pressed
    property bool active: false
    property bool dot: false
    property string letter: ""
    default property alias content: holder.data
    property alias under: below.data        // drawn behind the icon
    property real reach: 0                  // how far above and below it still takes a click (2.5.1: the taskbar, to the screen's edge)
    property real iconX: 0                  // the icon, off the middle

    signal clicked()
    signal rightClicked()
    signal middleClicked()      // 4.0: middle-click (a new window of a taskbar app)
    signal wheeled(int delta)
    readonly property bool hovered: mouse.containsMouse
    readonly property bool pressed: mouse.pressed

    implicitWidth: 40
    implicitHeight: 40
    radius: Theme.cornerR(12)        // 4.0: follows Corner style
    color: mouse.pressed ? pressedColor : (mouse.containsMouse || active ? hoverColor : "transparent")
    Behavior on color { ColorAnimation { duration: Theme.anim } }

    Item { id: below; anchors.fill: parent }
    Icon {
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: btn.iconX
        visible: btn.icon !== "" || btn.icons.length > 0 || btn.facet !== ""
        name: btn.icon
        names: btn.icons
        facet: btn.facet
        size: btn.iconSize
        tint: btn.tint
        ownInk: btn.ownInk
        letter: btn.letter
        scale: mouse.pressed ? 0.92 : 1
        Behavior on scale { NumberAnimation { duration: 90 } }
    }

    Item {
        id: holder
        anchors.fill: parent
    }

    Rectangle {
        visible: btn.dot
        width: 5
        height: 5
        radius: 2.5
        color: Theme.accent
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 2
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        anchors.margins: Theme.tablet ? -Math.max(0, Math.min(6, (44 - Math.min(btn.width, btn.height)) / 2)) : 0     // 6.3: easier to hit with a finger
        anchors.topMargin: Math.min(anchors.margins, -btn.reach)
        anchors.bottomMargin: Math.min(anchors.margins, -btn.reach)
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) btn.rightClicked();
            else if (mouse.button === Qt.MiddleButton) btn.middleClicked();
            else btn.clicked();
        }
        onWheel: wheel => btn.wheeled(wheel.angleDelta.y)
    }
}
