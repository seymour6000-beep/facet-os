import QtQuick
import "Shapes.js" as Shapes

// One of Alloy's icons (Shapes.js, shared with the shell; build.sh copies it here), in
// the browser's pale ink with your accent as the second tone. A name that has no shape
// of its own uses the file in /usr/share/facet/icons.
Image {
    property string name: ""
    property int size: 18
    property color ink: Theme.text
    width: size
    height: size
    source: !name ? "" : Shapes.has(name) ? Shapes.svg(name, ink.toString(), ink === Theme.text ? Theme.pal.light : ink.toString(), 1) : Theme.icon(name)
    sourceSize: Qt.size(size * 2, size * 2)
    fillMode: Image.PreserveAspectFit
    smooth: true
    asynchronous: false
}
