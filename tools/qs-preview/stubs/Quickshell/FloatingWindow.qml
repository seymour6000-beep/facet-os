import QtQuick
Item {
    id: fw
    property string title: ""
    property color color: "#000"
    property var screen: null
    property size minimumSize
    property size maximumSize
    readonly property Item contentItem: fw
    width: implicitWidth
    height: implicitHeight
    x: (PreviewEnv.screenW - width) / 2
    y: (PreviewEnv.screenH - height) / 2
    parent: PreviewEnv.root
    z: 5
    Rectangle { anchors.fill: parent; color: fw.color; z: -100; border.width: 1; border.color: "#33ffffff" }
}
