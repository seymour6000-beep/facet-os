import QtQuick

// One of Vertex's line icons (/usr/share/facet/icons), white by default.
Image {
    property string name: ""
    property int size: 18
    width: size
    height: size
    source: name ? Theme.icon(name) : ""
    sourceSize: Qt.size(size * 2, size * 2)
    fillMode: Image.PreserveAspectFit
    smooth: true
    asynchronous: false
}
