import QtQuick

// A short message at the bottom of the window ("Moved to Trash", ...).
Rectangle {
    id: toast

    function show(msg) {
        label.text = msg;
        opacity = 1;
        hideTimer.restart();
    }

    anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
    anchors.bottom: parent ? parent.bottom : undefined
    anchors.bottomMargin: 90
    z: 50
    width: label.implicitWidth + 36
    height: 40
    radius: Theme.cornerR(20, 5)
    color: Theme.panelStrong
    border.width: 1
    border.color: Theme.edge
    opacity: 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Theme.motionNormal } }

    Text {
        id: label
        anchors.centerIn: parent
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: 13
    }

    Timer {
        id: hideTimer
        interval: 2600
        onTriggered: toast.opacity = 0
    }
}
